import SwiftUI

/// Home for a self-signup account (LEAD): a greeting, a daily check-in streak,
/// streak badges, the path to becoming a patient (request a consultation),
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
                Text(firstName.isEmpty ? "Welcome" : "Hi, \(firstName)")
                    .themedHeading(size: 28)
                    .accessibilityIdentifier("leadGreeting")

                streakCard
                if !viewModel.badges.isEmpty { badgesRow }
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

    private var streakCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle().stroke(theme.onSurface.opacity(0.12), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: CGFloat(viewModel.streak?.percentComplete ?? 0) / 100)
                        .stroke(theme.primary, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(viewModel.streak?.currentStreak ?? 0)")
                        .font(.displayFont(.bold, size: 22))
                        .foregroundStyle(theme.onSurface)
                }
                .frame(width: 64, height: 64)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Day streak")
                        .font(.displayFont(.semibold, size: 17))
                        .foregroundStyle(theme.onSurface)
                    Text("Best: \(viewModel.streak?.longestStreak ?? 0) days")
                        .font(.bodyFont(size: 14))
                        .foregroundStyle(theme.onSurface.opacity(0.7))
                }
                Spacer()
            }

            Text("Log your health data daily to build your streak.")
                .font(.bodyFont(size: 14))
                .foregroundStyle(theme.onSurface.opacity(0.8))

            AuthPrimaryButton(
                title: viewModel.checkedInToday ? "Checked in today" : "Check in today",
                isLoading: viewModel.isCheckingIn,
                isEnabled: !viewModel.checkedInToday && !viewModel.isCheckingIn && !viewModel.isLoading
            ) {
                Task { await viewModel.checkIn() }
            }
        }
        .padding(16)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var badgesRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Badges")
                .font(.displayFont(.semibold, size: 17))
                .foregroundStyle(theme.onBackground)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.badges) { badge in
                        VStack(spacing: 6) {
                            Image(systemName: badge.earned ? "rosette" : "lock.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(badge.earned ? theme.primary : theme.onSurface.opacity(0.35))
                            Text(badge.name)
                                .font(.bodyFont(size: 12))
                                .multilineTextAlignment(.center)
                                .foregroundStyle(theme.onSurface.opacity(badge.earned ? 1 : 0.6))
                        }
                        .frame(width: 88, height: 88)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(badge.name), \(badge.earned ? "earned" : "not yet earned")")
                    }
                }
            }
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
