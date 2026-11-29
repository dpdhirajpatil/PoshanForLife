import SwiftUI

// IOS-22: the gamified pieces of the Lead home screen, mirroring Android's
// AN-22 `StreakChip`, `ProgressRing` and `BadgeRow`. They read the Lead-only
// colours through `\.leadTheme`; outside a Lead-themed subtree (previews, or
// a future reuse) they fall back to the base theme rather than crash.

/// Pill in the greeting header: flame + "{n} day streak".
struct StreakChip: View {
    let days: Int
    @Environment(\.appTheme) private var theme
    @Environment(\.leadTheme) private var leadTheme

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "flame.fill")
                .font(.system(size: 13, weight: .semibold))
            Text("\(days) day streak")
                .font(.displayFont(.semibold, size: 13))
                .lineLimit(1)
        }
        .foregroundStyle(leadTheme?.streakChipText ?? theme.onTertiary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(leadTheme?.streakChipBackground ?? theme.tertiary, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(days) day streak")
        .accessibilityIdentifier("streak-chip")
    }
}

/// Hand-rolled ring (Swift Charts' `SectorMark` needs iOS 17; this app
/// targets 16): a muted full-circle track with a brand-green trimmed arc on
/// top, starting at 12 o'clock, labelled with the percentage.
struct StreakProgressRing: View {
    let percentComplete: Int
    var size: CGFloat = 72
    @Environment(\.appTheme) private var theme

    private var fraction: CGFloat { CGFloat(min(max(percentComplete, 0), 100)) / 100 }

    var body: some View {
        ZStack {
            Circle()
                .stroke(theme.onSurface.opacity(0.12), lineWidth: 6)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Color.brandGreen, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.6), value: fraction)
            Text("\(min(max(percentComplete, 0), 100))%")
                .font(.displayFont(.bold, size: size * 0.24))
                .foregroundStyle(theme.onSurface)
                .monospacedDigit()
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Weekly streak progress")
        .accessibilityValue("\(min(max(percentComplete, 0), 100)) percent")
        .accessibilityIdentifier("streak-progress-ring")
    }
}

/// Horizontal row of badge chips. Earned badges rotate through the Plum and
/// Indigo tints; locked ones are dimmed under a lock.
struct BadgeRow: View {
    let badges: [PatientBadgeStatus]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(badges.enumerated()), id: \.element.id) { index, badge in
                    BadgeChip(badge: badge, index: index)
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityIdentifier("lead-badge-row")
    }
}

private struct BadgeChip: View {
    let badge: PatientBadgeStatus
    let index: Int
    @Environment(\.appTheme) private var theme
    @Environment(\.leadTheme) private var leadTheme

    private var earnedBackground: Color {
        leadTheme?.badgeEarnedBackground(index) ?? theme.secondary
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(badge.earned ? earnedBackground : theme.onSurface.opacity(0.1))
                    .frame(width: 56, height: 56)
                Image(systemName: badge.symbolName)
                    .font(.system(size: 24))
                    .foregroundStyle(theme.onSurface)
            }
            .opacity(badge.earned ? 1 : 0.4)
            .overlay {
                if !badge.earned {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.onSurface.opacity(0.8))
                }
            }

            Text(badge.name)
                .font(.bodyFont(size: 11))
                .foregroundStyle(theme.onSurface.opacity(badge.earned ? 1 : 0.6))
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .frame(width: 76)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(badge.name), \(badge.earned ? "earned" : "locked")")
        .accessibilityIdentifier("lead-badge")
    }
}
