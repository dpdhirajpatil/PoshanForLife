import SwiftUI

/// Per-user "has seen the Lead → Patient welcome" flag (IOS-22), in
/// UserDefaults under a key that includes the user id. Deliberately not
/// cleared on sign-out, so the same now-Patient user never sees it again on
/// a later sign-in. Same shape as Android's `ConversionWelcomeDataStore`.
struct ConversionWelcomeStore {
    var defaults: UserDefaults = .standard

    private func key(_ userId: String) -> String { "hasSeenConversionWelcome.\(userId)" }

    func hasSeen(userId: String) -> Bool { defaults.bool(forKey: key(userId)) }
    func markSeen(userId: String) { defaults.set(true, forKey: key(userId)) }
}

/// The one-time reveal when a Lead is converted to a Patient. It's already
/// drawn in PatientTheme (RootView applies it), so this screen is the first
/// moment of the new look rather than a neutral step before it. One screen,
/// one button: no onboarding tour. Mirrors Android's `ConversionWelcomeScreen`.
struct ConversionWelcomeView: View {
    let firstName: String
    let onContinue: () -> Void

    @Environment(\.appTheme) private var theme
    @State private var appeared = false

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 0)

                ZStack {
                    Circle()
                        .fill(theme.primary)
                        .frame(width: 104, height: 104)
                    Image(systemName: "party.popper.fill")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(theme.onPrimary)
                }
                .scaleEffect(appeared ? 1 : 0.6)
                .opacity(appeared ? 1 : 0)
                .accessibilityHidden(true)

                Text(firstName.isEmpty ? "You're officially a patient!" : "\(firstName), you're officially a patient!")
                    .themedHeading(size: 26)
                    .multilineTextAlignment(.center)
                    .padding(.top, 28)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("conversion-welcome-title")

                Text("Your practitioner can now assign you programmes, and your InBody reports and full body composition tracking live in the Reports and Track tabs.")
                    .font(.bodyFont(size: 16))
                    .foregroundStyle(theme.onBackground.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)

                Spacer(minLength: 0)

                Button(action: onContinue) {
                    Text("Continue")
                        .font(.displayFont(.semibold, size: 17))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .foregroundStyle(theme.onPrimary)
                .background(theme.primary, in: RoundedCornerShape())
                .accessibilityIdentifier("conversion-welcome-continue")
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 16)
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8)) { appeared = true }
        }
    }
}
