import SwiftUI

struct ContentView: View {
    @EnvironmentObject var languageManager: LanguageManager
    @EnvironmentObject var userManager: UserManager
    /// Owned by the router rather than local state, so a screen presented over
    /// the tab bar can switch tabs on dismiss.
    @EnvironmentObject var router: AppRouter
    /// A tapped invite link lands here first — Groups lives behind the profile
    /// tab, so the tab has to move before the cover can open.
    @EnvironmentObject var invites: InviteLinkCoordinator
    /// A tapped nearby check-in alert, waiting for the map tab to be shown.
    @ObservedObject private var nearbyAlerts = NearbyAlertPush.shared
    @State private var showPVPPayment = false
    /// Mirrored into local state rather than read straight off the
    /// coordinator: an alert bound to a derived `Binding` gets dismissed by
    /// SwiftUI on the next re-render, and this screen re-renders constantly.
    @State private var inviteFailure: String?
    @State private var showInviteFailure = false

    var body: some View {
        VStack(spacing: 0) {
            if userManager.activeMatchStatus {
                ActivePVPBanner {
                    showPVPPayment = true
                }
                .background(Color(.systemBackground))
            }

            TabView(selection: $router.selectedTab) {
                HomeView()
                    .tabItem {
                        Label(languageManager.text("nav.home"), systemImage: "house.fill")
                    }
                    .tag(0)

                ChallengesView()
                    .tabItem {
                        Label(languageManager.text("nav.challenges"), systemImage: "target")
                    }
                    .tag(1)

                MapView()
                    .tabItem {
                        Label(languageManager.text("nav.map"), systemImage: "map.fill")
                    }
                    .tag(2)

                RewardsView()
                    .tabItem {
                        Label(languageManager.text("nav.rewards"), systemImage: "gift.fill")
                    }
                    .tag(3)

                ProfileView()
                    .tabItem {
                        Label(languageManager.text("nav.profile"), systemImage: "person.fill")
                    }
                    .tag(4)
            }
            .accentColor(.blue)
            // screen_view for the tabs that are feature screens, each time
            // one is opened (not when a pushed screen pops back to it).
            .onAppear { trackTabOpened(router.selectedTab) }
            .onChange(of: router.selectedTab) { trackTabOpened($0) }
        }
        .fullScreenCover(isPresented: $showPVPPayment) {
            ActiveMatchView(isPresented: $showPVPPayment)
        }
        // Checked on appear as well as on change: a link that cold-launches the
        // app can redeem before this view is in the hierarchy at all.
        .onAppear {
            routeToInvitedGroup()
            routeToNearbyAlert()
        }
        .onChange(of: invites.pendingGroup?.id) { _ in routeToInvitedGroup() }
        .onChange(of: nearbyAlerts.pending) { _ in routeToNearbyAlert() }
        .onChange(of: invites.failure) { message in
            guard let message else { return }
            inviteFailure = message
            showInviteFailure = true
            // Cleared as soon as it's been copied out, so tapping the same
            // link again is allowed to try once more.
            invites.clearFailure()
        }
        .alert(inviteCopy.inviteLinkTitle, isPresented: $showInviteFailure) {
            Button(inviteCopy.inviteLinkOK, role: .cancel) {}
        } message: {
            Text(inviteFailure ?? "")
        }
    }

    private var inviteCopy: GroupsCopy {
        GroupsCopy(isEnglish: languageManager.currentLanguage == .english)
    }

    /// A dead link says so wherever the player is; a live one only needs the
    /// tab moved — Profile picks it up from there.
    private func routeToInvitedGroup() {
        guard invites.pendingGroup != nil else { return }
        router.show(.profile)
    }

    /// Only moves the tab. The map clears the request once it has opened the
    /// card, since only the map knows when the place has loaded.
    private func routeToNearbyAlert() {
        guard nearbyAlerts.current != nil else { return }
        router.show(.map)
    }

    private func safeAreaTop() -> CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.windows.first?.safeAreaInsets.top ?? 0
    }

    /// The tabs that are a feature's main screen (`BehaviorFeature`).
    private func trackTabOpened(_ tab: Int) {
        switch AppRouter.Tab(rawValue: tab) {
        case .map: EventTracker.shared.track(.screenView(.map))
        case .rewards: EventTracker.shared.track(.screenView(.rewards))
        default: break
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(LanguageManager())
        .environmentObject(UserManager())
        .environmentObject(AppRouter())
        .environmentObject(InviteLinkCoordinator())
}
