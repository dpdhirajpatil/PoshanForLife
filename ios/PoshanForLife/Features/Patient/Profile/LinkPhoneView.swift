import SwiftUI

/// Profile's "Link phone number" sheet (IOS-23): the same two-step form as the
/// login screen's Phone tab, in ADD_PHONE mode. The signed-in user's token is
/// sent; no new session comes back. Ends on a success state, and the presenter
/// re-reads the profile when the sheet closes.
struct LinkPhoneView: View {

    @StateObject private var viewModel: PhoneAuthViewModel
    @State private var linkedNumber: String?
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    init(authRepository: AuthRepository) {
        // The closure can't capture `self` (a struct being initialised), so the
        // success state is set from `onChange` of this box instead.
        let box = LinkResultBox()
        _resultBox = StateObject(wrappedValue: box)
        _viewModel = StateObject(wrappedValue: PhoneAuthViewModel(
            authRepository: authRepository,
            mode: .linkPhone(onLinked: { box.linked = true })
        ))
    }

    @StateObject private var resultBox: LinkResultBox

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let linkedNumber {
                    success(linkedNumber)
                } else {
                    Text("Add a number you can sign in with. We'll text it a 6-digit code to confirm it's yours.")
                        .font(.bodyFont(size: 15))
                        .foregroundStyle(theme.onBackground.opacity(0.8))
                    PhoneAuthForm(viewModel: viewModel)
                }
            }
            .padding(20)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Link phone number")
        .navigationBarTitleDisplayMode(.inline)
        .interactiveDismissDisabled(viewModel.isLoading)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                if linkedNumber == nil {
                    Button("Cancel") { dismiss() }
                        .disabled(viewModel.isLoading)
                }
            }
        }
        .onChange(of: resultBox.linked) { linked in
            if linked { linkedNumber = viewModel.e164 }
        }
    }

    private func success(_ number: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(theme.primary)
                .accessibilityHidden(true)
            Text("Phone number linked")
                .themedHeading(size: 22)
                .accessibilityIdentifier("link-phone-success")
            Text("You can now sign in with \(number) as well as your current sign-in.")
                .font(.bodyFont(size: 15))
                .foregroundStyle(theme.onBackground.opacity(0.8))
                .multilineTextAlignment(.center)
            AuthPrimaryButton(title: "Done", isLoading: false, isEnabled: true) { dismiss() }
                .padding(.top, 8)
                .accessibilityIdentifier("link-phone-done")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }
}

@MainActor
private final class LinkResultBox: ObservableObject {
    @Published var linked = false
}
