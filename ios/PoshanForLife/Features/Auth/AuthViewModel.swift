import Combine
import Foundation

/// What `RootView` switches on — both which navigation structure to show and
/// which theme wraps it.
enum AuthState: Equatable {
    case loading
    case loggedOut
    case loggedIn(User)

    var user: User? {
        if case .loggedIn(let user) = self { return user }
        return nil
    }
}

@MainActor
final class AuthViewModel: ObservableObject {

    @Published private(set) var state: AuthState = .loading

    // Login form.
    @Published var email = ""
    @Published var password = ""
    @Published private(set) var isSubmitting = false
    /// Non-nil drives the error alert. Cleared on the next edit or attempt.
    @Published var errorMessage: String?

    var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty
            && !isSubmitting
    }

    /// Set while the signup request is in flight, and on failure.
    @Published private(set) var isSigningUp = false
    @Published var signupErrorMessage: String?

    /// IOS-22: the id of a user whose Lead → Patient conversion was just seen
    /// live and who hasn't had the welcome screen yet. RootView shows
    /// `ConversionWelcomeView` instead of the Patient tabs while this matches
    /// the signed-in user.
    @Published private(set) var pendingConversionWelcomeUserId: String?

    private let authRepository: AuthRepository
    private let conversionWelcomeStore: ConversionWelcomeStore
    private var cancellables = Set<AnyCancellable>()

    init(
        authRepository: AuthRepository,
        sessionExpired: AnyPublisher<Void, Never>,
        conversionWelcomeStore: ConversionWelcomeStore = ConversionWelcomeStore()
    ) {
        self.authRepository = authRepository
        self.conversionWelcomeStore = conversionWelcomeStore

        // The client has already cleared the Keychain by the time this fires;
        // all that's left is to move the UI. RootView observes `state`, so no
        // screen needs its own session check.
        sessionExpired
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.state = .loggedOut }
            .store(in: &cancellables)
    }

    /// Called once at launch. A stored token is not proof of a live session —
    /// it may be expired or revoked — so the user is only considered signed in
    /// after the backend confirms it. An expired access token still works here:
    /// APIClient refreshes underneath and this never sees the 401.
    func restoreSession() async {
        state = .loading
        switch await authRepository.loadCurrentUser() {
        case .success(let user):
            state = .loggedIn(user)
        case .failure:
            // Includes being offline. Treating "can't confirm" as signed out is
            // the safe default; a later prompt can soften it with a cached user.
            authRepository.logout()
            state = .loggedOut
        }
    }

    /// Re-reads `users/me` each time the app returns to the foreground. This is
    /// how the app learns a practitioner converted this Lead to a Patient
    /// server-side: the `users.role` column flips in place, so the next
    /// `users/me` reports PATIENT. `RootView` switches on `user.role`, so
    /// publishing the new user re-navigates on its own.
    ///
    /// On a role change the token pair is also re-issued: the backend takes the
    /// role from the access token's claim, so without this every Patient
    /// screen would get 403s until the old token expired.
    ///
    /// Unlike `restoreSession()`, failure never signs anyone out: this runs on
    /// every foreground, and a network blip while resuming shouldn't send a
    /// user with a perfectly good session back to the login screen.
    func refreshUserOnResume() async {
        guard case .loggedIn(let current) = state else { return }
        guard case .success(let fresh) = await authRepository.loadCurrentUser() else { return }
        // The user may have signed out (or switched account) during the request.
        guard case .loggedIn(let stillCurrent) = state, stillCurrent.id == fresh.id else { return }

        if fresh.role != current.role {
            await authRepository.refreshTokens()
        }
        // Only a conversion observed live gets the welcome, as on Android: a
        // cold launch that's already PATIENT never had a Lead moment here.
        if current.role == .lead, fresh.role == .patient,
           !conversionWelcomeStore.hasSeen(userId: fresh.id) {
            pendingConversionWelcomeUserId = fresh.id
        }
        if fresh != stillCurrent {
            state = .loggedIn(fresh)
        }
    }

    func login() async {
        guard canSubmit else { return }
        isSubmitting = true
        errorMessage = nil

        let result = await authRepository.login(
            email: email.trimmingCharacters(in: .whitespaces),
            password: password
        )
        isSubmitting = false

        switch result {
        case .success(let auth):
            password = ""
            completeSignIn(auth.user)
        case .failure(let error):
            errorMessage = Self.loginErrorMessage(for: error)
        }
    }

    /// Self-signup. The backend makes the account a LEAD, so RootView routes it
    /// to LeadTabView; staff converting the lead later turns it into a PATIENT.
    func signup(_ request: SignupRequest) async {
        guard !isSigningUp else { return }
        isSigningUp = true
        signupErrorMessage = nil
        let result = await authRepository.signup(request)
        isSigningUp = false

        switch result {
        case .success(let auth):
            completeSignIn(auth.user)
        case .failure(let error):
            signupErrorMessage = Self.signupErrorMessage(for: error)
        }
    }

    /// The phone form signs in through its own view model; it reports back here
    /// so RootView switches on the one `state`.
    func makePhoneAuthViewModel() -> PhoneAuthViewModel {
        PhoneAuthViewModel(authRepository: authRepository) { [weak self] user in
            self?.completeSignIn(user)
        }
    }

    private func completeSignIn(_ user: User) {
        state = .loggedIn(user)
    }

    /// "Continue" on the welcome: never show it to this user again.
    func finishConversionWelcome() {
        guard let userId = pendingConversionWelcomeUserId else { return }
        conversionWelcomeStore.markSeen(userId: userId)
        pendingConversionWelcomeUserId = nil
    }

    func signOut() {
        pendingConversionWelcomeUserId = nil
        authRepository.logout()
        email = ""
        password = ""
        state = .loggedOut
    }

    private static func signupErrorMessage(for error: APIError) -> String {
        switch error.code {
        case "EMAIL_CONFLICT", "HTTP_409":
            return "An account with this email already exists. Sign in instead."
        case "VALIDATION_ERROR", "HTTP_422", "HTTP_400":
            let fields = (error.details ?? [:])
                .sorted { $0.key < $1.key }
                .map { "\($0.key): \($0.value)" }
            return fields.isEmpty ? error.message : fields.joined(separator: "\n")
        case "RATE_LIMIT_EXCEEDED", "HTTP_429":
            return "Too many attempts. Try again in a few minutes."
        case "NETWORK_ERROR":
            return "Can't reach the server. Check your connection."
        default:
            return "Something went wrong. Please try again."
        }
    }

    /// Never reveals which field was wrong — that turns the login form into an
    /// account-enumeration oracle. The backend already returns a deliberately
    /// generic "Invalid email or password" for both cases; this keeps it that
    /// way rather than helpfully distinguishing them client-side.
    private static func loginErrorMessage(for error: APIError) -> String {
        switch error.code {
        case "AUTH_REQUIRED", "HTTP_401":
            return "Invalid email or password"
        case "VALIDATION_ERROR", "HTTP_422":
            // Format complaints ("must be a well-formed email address") are
            // safe to show: they describe what was typed, not whether an
            // account exists, so they leak nothing while saving a guess.
            let fields = (error.details ?? [:])
                .sorted { $0.key < $1.key }
                .map(\.value)
            return fields.isEmpty ? "Invalid email or password" : fields.joined(separator: "\n")
        case "RATE_LIMIT_EXCEEDED", "HTTP_429":
            return "Too many attempts. Try again in a few minutes."
        case "NETWORK_ERROR":
            return "Can't reach the server. Check your connection."
        case "KEYCHAIN_ERROR":
            return error.message
        default:
            return "Something went wrong. Please try again."
        }
    }
}
