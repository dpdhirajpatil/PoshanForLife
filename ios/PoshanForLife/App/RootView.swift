import Combine
import SwiftUI

/// Does two things off one piece of state: picks the navigation structure for
/// the signed-in role, and picks the theme that wraps it.
struct RootView: View {

    @StateObject private var authViewModel: AuthViewModel
    @EnvironmentObject private var container: AppContainer
    @EnvironmentObject private var deepLinkRouter: DeepLinkRouter
    @EnvironmentObject private var themePreferenceStore: ThemePreferenceStore
    @Environment(\.scenePhase) private var scenePhase

    @State private var showingNotificationRationale = false

    init(authRepository: AuthRepository, sessionExpired: AnyPublisher<Void, Never>) {
        _authViewModel = StateObject(
            wrappedValue: AuthViewModel(
                authRepository: authRepository,
                sessionExpired: sessionExpired
            )
        )
    }

    var body: some View {
        content
            .environmentObject(authViewModel)
            // Applies before sign-in too (the login screen) and to every
            // role's theme after — this is a device-level preference, not
            // account data. `nil` for `.system` restores the device setting.
            .preferredColorScheme(themePreferenceStore.mode.colorScheme)
            .task {
                await authViewModel.restoreSession()
            }
            // Keyed on the user id so this fires exactly once per fresh sign-in
            // (including a restored session on cold launch) and not on every
            // unrelated re-render of RootView.
            .task(id: authViewModel.state.user?.id) {
                guard let userId = authViewModel.state.user?.id else { return }
                container.registerPushToken(for: userId)
                showingNotificationRationale = await NotificationPermissionGate.shouldShowRationale()
            }
            .sheet(isPresented: $showingNotificationRationale) {
                NotificationPermissionRationaleView(onDecide: {})
                    .appTheme(StaffTheme.self)
            }
            // IOS-18: a Lead converted to a Patient server-side is only noticed
            // by asking `users/me` again; returning to the foreground is the
            // natural moment. No-op while signing in or signed out, so it never
            // doubles up with `restoreSession()` on a cold launch.
            .onChange(of: scenePhase) { phase in
                guard phase == .active else { return }
                Task { await authViewModel.refreshUserOnResume() }
            }
            .onChange(of: deepLinkRouter.pending) { target in
                guard target != nil else { return }
                // Nothing to navigate to yet — every `relatedEntityType` this
                // backend sends targets a screen that doesn't exist on iOS
                // today (see DeepLinkRouter's doc comment for the full
                // inventory). Consuming it here means a tapped notification
                // at least doesn't leave stale state sitting around for a
                // later, unrelated screen to misinterpret.
                deepLinkRouter.pending = nil
            }
    }

    @ViewBuilder
    private var content: some View {
        switch authViewModel.state {
        case .loading:
            // Staff theme: neutral, and the role isn't known yet anyway.
            LaunchView().appTheme(StaffTheme.self)

        case .loggedOut:
            // Same reasoning — re-themes into the role's own theme the instant
            // login succeeds.
            LoginScreen(viewModel: authViewModel).appTheme(StaffTheme.self)

        case .loggedIn(let user):
            signedIn(user)
        }
    }

    @ViewBuilder
    private func signedIn(_ user: User) -> some View {
        switch user.role {
        case .patient:
            // IOS-22: a Lead just converted while the app was open sees one
            // welcome screen, already in PatientTheme, before the tabs. It
            // softens the re-theme into a "graduation" instead of a surprise.
            Group {
                if authViewModel.pendingConversionWelcomeUserId == user.id {
                    ConversionWelcomeView(firstName: user.name.split(separator: " ").first.map(String.init) ?? "") {
                        withAnimation(.easeInOut(duration: 0.4)) {
                            authViewModel.finishConversionWelcome()
                        }
                    }
                    .transition(.opacity)
                } else {
                    PatientTabView()
                        .transition(.opacity)
                }
            }
            .appTheme(PatientTheme.self)

        case .lead:
            LeadTabView().appTheme(LeadTheme.self)

        case .practitioner:
            // Practitioner in every label; PRACTITIONER on the wire.
            PractitionerTabView().appTheme(StaffTheme.self)

        case .admin:
            // Admin and Practitioner share the one StaffTheme, not two.
            AdminRootView().appTheme(StaffTheme.self)

        case .none:
            // A role this build doesn't know: don't guess at permissions, and
            // don't strand them — signing out is the only safe way forward.
            UnsupportedRoleView().appTheme(StaffTheme.self)
        }
    }
}

private struct LaunchView: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView().tint(theme.primary)
                Text("Loading…")
                    .font(.bodyFont(size: 14))
                    .foregroundStyle(theme.onBackground.opacity(0.7))
            }
        }
    }
}

private struct UnsupportedRoleView: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()
            VStack(spacing: 12) {
                Text("Unsupported account").themedHeading(size: 22)
                Text("This version of the app doesn't recognise your account type. Please update.")
                    .font(.bodyFont(size: 14))
                    .foregroundStyle(theme.onBackground.opacity(0.7))
                    .multilineTextAlignment(.center)
                SignOutButton().padding(.top, 16)
            }
            .padding(24)
        }
    }
}
