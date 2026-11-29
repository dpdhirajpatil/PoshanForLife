import SwiftUI

/// Home for a self-signup account (LEAD): a greeting with a streak chip, a
/// daily check-in card with a 7-day progress ring, streak badges (IOS-22), the path to becoming a patient (request a consultation),
/// today's health summary (reusing the Track tab's `TrackViewModel` and
/// `CircularProgressRing`), and a daily health tip. Mirrors Android's
/// LeadHomeScreen.
struct LeadHomeView: View {

    @StateObject private var viewModel: LeadHomeViewModel
    @StateObject private var trackViewModel: TrackViewModel
    private let repository: LeadSelfRepository
    @EnvironmentObject private var authViewModel: AuthViewModel
    @Environment(\.appTheme) private var theme

    /// Takes raw dependencies rather than `AppContainer`, for the same reason
    /// `TrackView` does: `@StateObject` can't read an `@EnvironmentObject`
    /// this early. `LeadTabView` passes them straight through.
    init(
        repository: LeadSelfRepository,
        healthTracking: HealthTrackingRepository,
        goalsStore: GoalsStore,
        reminders: ReminderScheduler,
        healthKit: HealthKitManager
    ) {
        self.repository = repository
        _viewModel = StateObject(wrappedValue: LeadHomeViewModel(repository: repository))
        _trackViewModel = StateObject(wrappedValue: TrackViewModel(
            repository: healthTracking,
            goalsStore: goalsStore,
            reminders: reminders,
            healthKit: healthKit
        ))
    }

    private var firstName: String {
        authViewModel.state.user?.name.split(separator: " ").first.map(String.init) ?? ""
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                streakCard
                if !viewModel.badges.isEmpty { badgesSection }
                consultationCard
                TodaysSummaryCard(trackViewModel: trackViewModel)
                HealthTipCard()
            }
            .padding(20)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Home")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            async let lead: Void = viewModel.load()
            async let track: Void = trackViewModel.load()
            _ = await (lead, track)
        }
        .refreshable {
            async let lead: Void = viewModel.load()
            async let track: Void = trackViewModel.load()
            _ = await (lead, track)
        }
    }

    /// Greeting with the streak chip top-right (IOS-22).
    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(firstName.isEmpty ? "Welcome" : "Hi, \(firstName)")
                .themedHeading(size: 28)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("leadGreeting")
            Spacer(minLength: 8)
            if let streak = viewModel.streak {
                StreakChip(days: streak.currentStreak)
            }
        }
    }

    private var streakCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                StreakProgressRing(percentComplete: viewModel.streak?.percentComplete ?? 0)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Your 7-day goal")
                        .font(.displayFont(.semibold, size: 17))
                        .foregroundStyle(theme.onSurface)
                    Text(streakSubtitle)
                        .font(.bodyFont(size: 14))
                        .foregroundStyle(theme.onSurface.opacity(0.7))
                        .accessibilityIdentifier("streak-subtitle")
                }
                Spacer(minLength: 0)
            }

            Text("Check in once a day to build your streak.")
                .font(.bodyFont(size: 14))
                .foregroundStyle(theme.onSurface.opacity(0.8))

            CheckInButton(
                checkedIn: viewModel.checkedInToday,
                isLoading: viewModel.isCheckingIn,
                isEnabled: !viewModel.checkedInToday && !viewModel.isCheckingIn && !viewModel.isLoading
            ) {
                Task { await viewModel.checkIn() }
            }

            if let message = viewModel.checkInError {
                Text(message)
                    .font(.bodyFont(size: 13))
                    .foregroundStyle(theme.error)
            }
        }
        .padding(16)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var streakSubtitle: String {
        let current = viewModel.streak?.currentStreak ?? 0
        let best = viewModel.streak?.longestStreak ?? 0
        let days = current == 1 ? "1 day" : "\(current) days"
        return best > current ? "\(days) in a row · best \(best)" : "\(days) in a row"
    }

    private var badgesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Badges")
                .font(.displayFont(.semibold, size: 17))
                .foregroundStyle(theme.onBackground)
            BadgeRow(badges: viewModel.badges)
        }
    }

    private var consultationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Unlock full body composition tracking")
                .font(.displayFont(.semibold, size: 17))
                .foregroundStyle(theme.onSurface)
            Text("Request a consultation to get InBody reports and a practitioner-guided programme.")
                .font(.bodyFont(size: 14))
                .foregroundStyle(theme.onSurface.opacity(0.8))
            NavigationLink {
                RequestConsultationView(repository: repository)
            } label: {
                Text("Request consultation")
                    .font(.displayFont(.semibold, size: 16))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(theme.primary, in: RoundedCornerShape())
                    .foregroundStyle(theme.onPrimary)
            }
            .accessibilityIdentifier("requestConsultation")
        }
        .padding(16)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Check-in button

/// Brand-green fill whatever the appearance, per the IOS-22 spec; navy text
/// on lime reads in both light and dark. Disabled once today is done.
private struct CheckInButton: View {
    let checkedIn: Bool
    let isLoading: Bool
    let isEnabled: Bool
    let action: () -> Void
    @Environment(\.appTheme) private var theme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView().tint(Color.brandNavyDarkest)
                } else {
                    Image(systemName: checkedIn ? "checkmark.circle.fill" : "flame.fill")
                    Text(checkedIn ? "Checked in today" : "Check in today")
                        .font(.displayFont(.semibold, size: 16))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 50)
        }
        .foregroundStyle(Color.brandNavyDarkest)
        .background(Color.brandGreen.opacity(isEnabled || isLoading ? 1 : 0.45), in: RoundedCornerShape())
        .disabled(!isEnabled)
        // Without this the SF Symbol's own label is read first ("Fire, …").
        .accessibilityLabel(checkedIn ? "Checked in today" : "Check in today")
        .accessibilityIdentifier("check-in")
    }
}

// MARK: - Today's summary (reuses the Track tab's data and ring component)

private struct TodaysSummaryCard: View {
    @ObservedObject var trackViewModel: TrackViewModel
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Today")
                .font(.displayFont(.semibold, size: 18))
                .foregroundStyle(theme.onSurface)

            HStack(spacing: 20) {
                CircularProgressRing(progress: trackViewModel.waterProgress, size: 64, lineWidth: 7) {
                    VStack(spacing: 0) {
                        Text("\(trackViewModel.waterMlToday)")
                            .font(.displayFont(.heavy, size: 14))
                            .foregroundStyle(theme.onSurface)
                        Text("ml")
                            .font(.bodyFont(size: 9))
                            .foregroundStyle(theme.onSurface.opacity(0.7))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Water")
                        .font(.bodyFont(size: 12))
                        .foregroundStyle(theme.onSurface.opacity(0.6))
                    Text("Goal \(trackViewModel.goals.waterMlPerDay) ml")
                        .font(.bodyFont(size: 11))
                        .foregroundStyle(theme.onSurface.opacity(0.5))
                }

                if let steps = trackViewModel.stepsToday {
                    Spacer(minLength: 0)
                    CircularProgressRing(progress: trackViewModel.stepsProgress, size: 64, lineWidth: 7) {
                        Text("\(steps)")
                            .font(.displayFont(.heavy, size: 13))
                            .foregroundStyle(theme.onSurface)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Steps")
                            .font(.bodyFont(size: 12))
                            .foregroundStyle(theme.onSurface.opacity(0.6))
                        Text("Goal \(trackViewModel.goals.stepsPerDay)")
                            .font(.bodyFont(size: 11))
                            .foregroundStyle(theme.onSurface.opacity(0.5))
                    }
                }
            }

            if let sleepHours = trackViewModel.sleepHoursToday {
                Text(String(format: "Slept %.1f h last night · goal %.1f h", sleepHours, trackViewModel.goals.sleepHoursPerNight))
                    .font(.bodyFont(size: 12))
                    .foregroundStyle(theme.onSurface.opacity(0.6))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - Health tip

private struct HealthTipCard: View {
    @Environment(\.appTheme) private var theme

    /// Rotates daily (deterministic by day-of-year) rather than on a timer —
    /// a tip that changes mid-read would be a distraction, not a feature.
    private static let tips: [String] = [
        "Drink a glass of water before every meal to help manage portions.",
        "Aim for 7–8 hours of sleep — recovery is part of nutrition too.",
        "A 10-minute walk after eating can help steady your blood sugar.",
        "Protein at breakfast keeps hunger in check through the morning.",
        "Small, consistent changes beat drastic short-term diets.",
        "Fibre-rich foods keep you fuller for longer on fewer calories.",
        "Consistent meal timing helps regulate hunger hormones.",
    ]

    private var todaysTip: String {
        let dayOfYear = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        return Self.tips[dayOfYear % Self.tips.count]
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lightbulb.fill")
                .font(.system(size: 20))
                .foregroundStyle(theme.tertiary)
            VStack(alignment: .leading, spacing: 3) {
                Text("Health tip")
                    .font(.displayFont(.semibold, size: 13))
                    .foregroundStyle(theme.onSurface)
                Text(todaysTip)
                    .font(.bodyFont(size: 13))
                    .foregroundStyle(theme.onSurface.opacity(0.75))
            }
        }
        .padding(14)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
