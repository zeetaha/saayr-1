//
//  AppGate.swift
//  SAAYR
//
//  The pre-launch gate, from `GET /settings`. While the server says the app
//  isn't unlocked yet, the app runs its pre-launch shape (the Figma
//  "Release phases" note):
//
//    signed out  → Join / Log in lead into the Waitlist flow
//    signed in   → Spot Reserved, not the app
//
//  and once it unlocks, the Sign Up / Log in flow and the app itself.
//
//  Rules:
//  1. The server decides, in every build. Staging follows the staging
//     server's flag, so the backend flips `app_unlocked` to test either flow.
//  2. Fail open, but remember. The last answer is kept, so a network blip
//     doesn't drop a waitlisted player into the app or a launched player
//     onto the waitlist. With no answer ever received, the app is open.
//  3. Asked again on every return to the foreground, so the app opens on
//     launch day without a reinstall.
//

import Combine
import Foundation

@MainActor
final class AppGate: ObservableObject {

    /// True while the server says the app hasn't launched yet.
    @Published private(set) var isLocked: Bool
    /// When the gate lifts, if the server set one. Display only.
    @Published private(set) var unlockDate: Date?
    /// Whether this launch has heard from the server (or given up waiting).
    @Published private(set) var hasAnswer = false

    private var isChecking = false
    private static let lockedKey = "appGate.isLocked"

    init() {
        isLocked = UserDefaults.standard.bool(forKey: Self.lockedKey)
    }

    func check() {
        guard !isChecking else { return }
        isChecking = true

        ServiceModel.shared.getRequest(endpoint: WebService.settings) { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                self.isChecking = false
                self.hasAnswer = true

                guard
                    case .success(let data) = result,
                    let response = try? JSONDecoder().decode(AppSettingsResponse.self, from: data)
                else {
                    // Keep whatever we last knew. See rule 2.
                    print("⚠️ App gate: settings unavailable, keeping the last known state")
                    return
                }

                self.unlockDate = response.unlockDate
                self.isLocked = !response.app_unlocked
                UserDefaults.standard.set(self.isLocked, forKey: Self.lockedKey)
            }
        }
    }

    /// Stops the launch from waiting on a slow server; the last known state
    /// stands.
    func giveUpWaiting() {
        hasAnswer = true
    }
}
