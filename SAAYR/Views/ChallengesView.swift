import SwiftUI

// MARK: - Models

struct ChallengesResponse: Decodable {
    let daily: ChallengeGroup
    let weekly: ChallengeGroup
    /// Challenges created once in the portal that never reset: `expires` is
    /// always null, and a completed one stays completed. Optional so the
    /// screen still decodes against a backend that hasn't shipped the field.
    var onetime: ChallengeGroup? = nil
    /// Present only while a boss is scheduled, live, or ended within the last
    /// 24 hours. Optional so the screen still decodes on a backend that hasn't
    /// shipped the field, and on the long stretches with no boss at all.
    /// Defaulted so the preview fixtures don't all have to name it.
    var boss: BossChallengeSummary? = nil
}

struct ChallengeGroup: Decodable {
    let completed: Int
    let total: Int
    let expires : String?
    let expires_at: String?      // ISO timestamp when the API provides one
    let challenges: [APIChallenge]

    /// Deadline to count down to: the ISO timestamp if present, otherwise derived
    /// from the pre-formatted `expires` string ("Reset in 8h", "20h remaining", …).
    /// Resolve this once when the response arrives — a duration-derived deadline is
    /// anchored to "now", so recomputing it would keep pushing the countdown forward.
    func resolveExpiryDate() -> Date? {
        CountdownFormat.deadline(fromISO: expires_at, orDurationText: expires)
    }
}

struct APIChallenge: Decodable, Identifiable {
    var id: Int { mission_id }
    let mission_id: Int
    let title: String
    let description: String
    let xp_reward: Int
    let target_count: Int
    let current_count: Int
    let status: String          // "not_started" | "in_progress" | "completed"
    let progress_percentage: Double
    let completed_at: String?

    var isCompleted: Bool { status == "completed" }
    var progressFraction: Double {
        min(1.0, Double(current_count) / Double(max(target_count, 1)))
    }
}

// MARK: - ChallengesView

struct ChallengesView: View {
    @EnvironmentObject var languageManager: LanguageManager
    @EnvironmentObject var userManager: UserManager

    var previewData: ChallengesResponse? = nil   // inject mock data in previews

    @State private var response: ChallengesResponse? = nil
    @State private var isLoading = true
    @State private var errorMessage: String? = nil
    @State private var oneTimeExpanded = false
    @State private var dailyExpanded = false
    @State private var weeklyExpanded = false
    @State private var dailyDeadline: Date? = nil
    @State private var weeklyDeadline: Date? = nil
    @State private var bossDestination: BossDestination? = nil
    /// For `challenge_shown`: where the list sits on screen, and whether it's
    /// really being looked at (this tab, app active, no boss screen on top).
    @EnvironmentObject var router: AppRouter
    @Environment(\.scenePhase) private var scenePhase
    @State private var listFrame: CGRect = .zero

    private let oneTimeColor = Color(hex: "#059669")
    private let dailyColor   = Color(hex: "#7C3AED")
    private let weeklyColor  = Color(hex: "#F97316")

    var body: some View {
        ZStack {
            Color(hex: "#F3F0FF").ignoresSafeArea()

            if isLoading {
                ProgressView()
                    .scaleEffect(1.4)
            } else if let err = errorMessage {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 36))
                        .foregroundColor(.orange)
                    Text(err)
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                    Button("Retry") { loadChallenges() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(dailyColor)
                }
                .padding(32)
            } else {
                ScrollView {
                    VStack(spacing: 24) {
                        headerSection
                        if let data = response {
                            summaryCards(data: data)

                            // Sits above the daily and weekly lists: the boss
                            // is time-boxed and the others aren't, so it's the
                            // one that can be missed.
                            if let boss = data.boss, boss.state != .idle, boss.state != .unknown {
                                BossChallengeCard(
                                    boss: boss,
                                    isEnglish: languageManager.currentLanguage == .english,
                                    onPrimaryAction: {
                                        bossDestination = BossDestination.from(challenge: boss)
                                    }
                                )
                                .padding(.horizontal)
                            }

                            // One-time challenges lead while any are still
                            // open, and drop to the bottom once all are done.
                            let oneTime = Self.activeOneTime(in: data)
                            if let oneTime, oneTime.hasUnfinished {
                                oneTimeSection(oneTime.group)
                            }

                            challengeSection(
                                title: "Daily Challenges",
                                group: data.daily,
                                accentColor: dailyColor,
                                deadline: dailyDeadline,
                                isExpanded: $dailyExpanded
                            )
                            challengeSection(
                                title: "Weekly Challenges",
                                group: data.weekly,
                                accentColor: weeklyColor,
                                deadline: weeklyDeadline,
                                isExpanded: $weeklyExpanded
                            )

                            if let oneTime, !oneTime.hasUnfinished {
                                oneTimeSection(oneTime.group)
                            }
                        }
                        Spacer(minLength: 100)
                    }
                    .padding(.bottom, 20)
                }
                .background(
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { listFrame = proxy.frame(in: .global) }
                            .onChange(of: proxy.frame(in: .global)) { listFrame = $0 }
                    }
                )
                .environment(\.challengeViewport, challengeViewport)
            }
        }
        .bossFlow(
            destination: $bossDestination,
            isEnglish: languageManager.currentLanguage == .english
        )
        .onAppear { loadChallenges() }
        // Coming back from the battle or the waitlist can have moved the boss
        // to its next state, so the card is refetched rather than left stale.
        .onChange(of: bossDestination) { destination in
            if destination == nil { loadChallenges() }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Challenges")
                .font(.system(size: 32, weight: .bold))
                .foregroundColor(.black)
            Text("Complete challenges to earn bonus XP")
                .font(.system(size: 15))
                .foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 24)
    }

    // MARK: - Summary Cards

    /// One-time (only when there are any), Daily, Weekly. Three across is too
    /// narrow for "Daily Challenges", so the labels shorten when the one-time
    /// card is there.
    private func summaryCards(data: ChallengesResponse) -> some View {
        let oneTime = Self.activeOneTime(in: data)
        let compact = oneTime != nil
        return HStack(spacing: compact ? 10 : 14) {
            if let oneTime {
                summaryCard(
                    icon: "flag.checkered",
                    label: "One-time",
                    completed: oneTime.group.completed,
                    total: oneTime.group.total,
                    color: oneTimeColor,
                    compact: true
                )
            }
            summaryCard(
                icon: "clock",
                label: compact ? "Daily" : "Daily Challenges",
                completed: data.daily.completed,
                total: data.daily.total,
                color: dailyColor,
                compact: compact
            )
            summaryCard(
                icon: "trophy",
                label: compact ? "Weekly" : "Weekly Challenges",
                completed: data.weekly.completed,
                total: data.weekly.total,
                color: weeklyColor,
                compact: compact
            )
        }
        .padding(.horizontal, 20)
    }

    private func summaryCard(icon: String, label: String,
                             completed: Int, total: Int,
                             color: Color, compact: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            HStack(spacing: compact ? 4 : 6) {
                Image(systemName: icon)
                    .font(.system(size: compact ? 12 : 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                Text(label)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Text("\(completed)/\(total)")
                .font(.system(size: compact ? 26 : 30, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text("Complete")
                .font(.system(size: 13))
                .foregroundColor(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? 14 : 18)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(LinearGradient(
                    colors: [color, color.opacity(0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
        )
        .shadow(color: color.opacity(0.35), radius: 8, x: 0, y: 4)
    }

    // MARK: - One-time

    /// The one-time group, or nil when there's nothing to show — then the
    /// section and its summary card are hidden rather than left empty.
    /// Open challenges are listed first, so the one card shown before
    /// "View N More" is one the player can still do.
    private static func activeOneTime(in data: ChallengesResponse) -> (group: ChallengeGroup, hasUnfinished: Bool)? {
        guard let group = data.onetime, !group.challenges.isEmpty else { return nil }
        let open = group.challenges.filter { !$0.isCompleted }
        let done = group.challenges.filter { $0.isCompleted }
        let ordered = ChallengeGroup(
            completed: group.completed,
            total: group.total,
            expires: nil,
            expires_at: nil,
            challenges: open + done
        )
        return (ordered, !open.isEmpty)
    }

    private func oneTimeSection(_ group: ChallengeGroup) -> some View {
        challengeSection(
            title: "One-time Challenges",
            group: group,
            accentColor: oneTimeColor,
            deadline: nil,
            isExpanded: $oneTimeExpanded,
            neverResets: true
        )
    }

    // MARK: - Challenge Section

    /// The list's visible area while it's really on screen, else nil.
    private var challengeViewport: CGRect? {
        guard router.selectedTab == AppRouter.Tab.challenges.rawValue,
              scenePhase == .active,
              bossDestination == nil,
              listFrame.height > 0 else { return nil }
        return listFrame
    }

    @ViewBuilder
    private func challengeSection(title: String,
                                  group: ChallengeGroup, accentColor: Color,
                                  deadline: Date?,
                                  isExpanded: Binding<Bool>,
                                  neverResets: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            // Section header
            HStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(accentColor)
                    .frame(width: 4, height: 22)
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.black)
                Spacer()
                if neverResets {
                    // One-time challenges have no reset to count down to.
                    Text("No time limit")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(accentColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20)
                                .stroke(accentColor.opacity(0.4), lineWidth: 1)
                        )
                } else if let deadline = deadline {
                    CountdownText(
                        deadline: deadline,
                        isEnglish: languageManager.currentLanguage == .english,
                        color: accentColor,
                        urgentColor: Color(hex: "#DC2626")
                    )
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(
                                (CountdownFormat.isUrgent(deadline: deadline)
                                    ? Color(hex: "#DC2626") : accentColor).opacity(0.4),
                                lineWidth: 1
                            )
                    )
                } else if let expires = group.expires {
                    Text(expires)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(accentColor)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .overlay(
                            RoundedRectangle(cornerRadius: 20)
                                .stroke(accentColor.opacity(0.4), lineWidth: 1)
                        )
                }
            }
            .padding(.horizontal, 20)

            if group.challenges.isEmpty {
                Text("No challenges available")
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
                    .padding(.horizontal, 20)
            } else {
                let visible = isExpanded.wrappedValue
                    ? group.challenges
                    : Array(group.challenges.prefix(1))
                let hiddenCount = group.challenges.count - 1

                VStack(spacing: 12) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, challenge in
                        ChallengeCard(challenge: challenge,
                                      accentColor: accentColor,
                                      iconIndex: index)
                        .challengeSighting(missionId: challenge.mission_id,
                                           position: index,
                                           isCompleted: challenge.isCompleted)
                    }
                }
                .padding(.horizontal, 20)

                if hiddenCount > 0 {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            isExpanded.wrappedValue.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(isExpanded.wrappedValue
                                 ? "View Less"
                                 : "View \(hiddenCount) More")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(accentColor)
                            Image(systemName: isExpanded.wrappedValue
                                  ? "chevron.up" : "chevron.down")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(accentColor)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(accentColor.opacity(0.08))
                        .cornerRadius(14)
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }

    // MARK: - API

    private func loadChallenges() {
        if let mock = previewData {
            response = mock
            anchorDeadlines(from: mock)
            isLoading = false
            return
        }
        isLoading = true
        errorMessage = nil
        ServiceModel.shared.fetchChallenges { result in
            DispatchQueue.main.async {
                isLoading = false
                switch result {
                case .success(let data):
                    response = data
                    anchorDeadlines(from: data)
                case .failure:
                    errorMessage = "Failed to load challenges.\nPlease try again."
                }
            }
        }
    }

    // Resolve the reset deadlines once per response so the countdowns don't drift.
    private func anchorDeadlines(from data: ChallengesResponse) {
        dailyDeadline = data.daily.resolveExpiryDate()
        weeklyDeadline = data.weekly.resolveExpiryDate()
    }

}

// MARK: - ChallengeCard

private struct ChallengeCard: View {
    let challenge: APIChallenge
    let accentColor: Color
    let iconIndex: Int

    private var iconName: String {
        let icons = ["scope", "flame.fill", "star.fill", "bolt.fill",
                     "checkmark.seal.fill", "map.fill", "heart.fill"]
        return icons[iconIndex % icons.count]
    }

    private var isCompleted: Bool { challenge.isCompleted }

    private var statusText: String {
        switch challenge.status {
        case "completed":   return "Completed"
        case "in_progress": return "In Progress"
        default:            return "Not Started"
        }
    }

    private var statusColor: Color {
        switch challenge.status {
        case "completed":   return Color(hex: "#16A34A")
        case "in_progress": return Color(hex: "#2563EB")
        default:            return Color(hex: "#9CA3AF")
        }
    }

    // Completed cards use a flat gray icon; active cards use the section accent
    private var iconColor: Color {
        isCompleted ? Color(hex: "#9CA3AF") : accentColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                // Icon — checkmark when completed, normal icon otherwise
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(isCompleted
                              ? AnyShapeStyle(Color(hex: "#E5E7EB"))
                              : AnyShapeStyle(LinearGradient(
                                  colors: [accentColor, accentColor.opacity(0.7)],
                                  startPoint: .topLeading,
                                  endPoint: .bottomTrailing
                              ))
                        )
                        .frame(width: 52, height: 52)
                    Image(systemName: isCompleted ? "checkmark.seal.fill" : iconName)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundColor(isCompleted ? Color(hex: "#6B7280") : .white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(challenge.title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(isCompleted ? Color(hex: "#6B7280") : .black)
                    Text(challenge.description)
                        .font(.system(size: 13))
                        .foregroundColor(isCompleted ? Color(hex: "#9CA3AF") : .gray)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            // Progress
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(statusText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(statusColor)
                    Spacer()
                    Text("\(challenge.current_count)/\(challenge.target_count)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(isCompleted ? Color(hex: "#6B7280") : .black)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.gray.opacity(0.15))
                            .frame(height: 8)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(isCompleted
                                  ? AnyShapeStyle(Color(hex: "#16A34A"))
                                  : AnyShapeStyle(LinearGradient(
                                      colors: [accentColor, accentColor.opacity(0.7)],
                                      startPoint: .leading,
                                      endPoint: .trailing
                                  ))
                            )
                            .frame(width: geo.size.width * challenge.progressFraction, height: 8)
                    }
                }
                .frame(height: 8)
            }

            // XP reward
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isCompleted ? Color(hex: "#9CA3AF") : Color(hex: "#D97706"))
                Text("+\(challenge.xp_reward) XP")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(isCompleted ? Color(hex: "#9CA3AF") : Color(hex: "#D97706"))
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(isCompleted ? Color(hex: "#F9FAFB") : Color.white)
                .shadow(color: Color.black.opacity(isCompleted ? 0.02 : 0.06), radius: 8, x: 0, y: 3)
        )
    }
}

#Preview {
    let mockDaily = ChallengeGroup(completed: 1, total: 3, expires: "Reset in 8h", expires_at: nil, challenges: [
        APIChallenge(mission_id: 1, title: "Check in 3 locations",
                     description: "Visit and check in at 3 different spots",
                     xp_reward: 100, target_count: 3, current_count: 2,
                     status: "in_progress", progress_percentage: 66, completed_at: nil),
        APIChallenge(mission_id: 2, title: "Spend at a partner store",
                     description: "Make any purchase at a SAAYR partner",
                     xp_reward: 150, target_count: 1, current_count: 1,
                     status: "completed", progress_percentage: 100, completed_at: "2025-01-01"),
        APIChallenge(mission_id: 3, title: "Morning check-in",
                     description: "Check in before 10 AM today",
                     xp_reward: 75, target_count: 1, current_count: 0,
                     status: "not_started", progress_percentage: 0, completed_at: nil),
    ])
    let mockWeekly = ChallengeGroup(completed: 0, total: 3, expires: "Reset in 3d ", expires_at: nil, challenges: [
        APIChallenge(mission_id: 4, title: "Reach Level 5",
                     description: "Level up your pet to level 5",
                     xp_reward: 500, target_count: 5, current_count: 2,
                     status: "in_progress", progress_percentage: 40, completed_at: nil),
        APIChallenge(mission_id: 5, title: "Win a PVP battle",
                     description: "Beat another player in a PVP match",
                     xp_reward: 300, target_count: 1, current_count: 0,
                     status: "not_started", progress_percentage: 0, completed_at: nil),
        APIChallenge(mission_id: 6, title: "Spend 500 SAR",
                     description: "Spend 500 SAR total at partner locations",
                     xp_reward: 800, target_count: 500, current_count: 210,
                     status: "in_progress", progress_percentage: 42, completed_at: nil),
    ])
    let mockOneTime = ChallengeGroup(completed: 1, total: 3, expires: nil, expires_at: nil, challenges: [
        APIChallenge(mission_id: 7, title: "Visit Diriyah",
                     description: "Check in at At-Turaif at least once",
                     xp_reward: 400, target_count: 1, current_count: 1,
                     status: "completed", progress_percentage: 100, completed_at: "2025-01-01"),
        APIChallenge(mission_id: 8, title: "Explore 5 districts",
                     description: "Check in across 5 different Riyadh districts",
                     xp_reward: 600, target_count: 5, current_count: 2,
                     status: "in_progress", progress_percentage: 40, completed_at: nil),
        APIChallenge(mission_id: 9, title: "First PVP win",
                     description: "Win your first PVP battle",
                     xp_reward: 250, target_count: 1, current_count: 0,
                     status: "not_started", progress_percentage: 0, completed_at: nil),
    ])
    ChallengesView(previewData: ChallengesResponse(daily: mockDaily, weekly: mockWeekly, onetime: mockOneTime))
        .environmentObject(LanguageManager())
        .environmentObject(UserManager())
        .environmentObject(AppRouter())
}
