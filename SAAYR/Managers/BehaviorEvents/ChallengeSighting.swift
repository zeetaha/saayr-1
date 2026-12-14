//
//  ChallengeSighting.swift
//  SAAYR
//
//  `challenge_shown`: a challenge card counts as seen when at least half of
//  it has been on screen for a second. Loading the list doesn't count, and
//  neither does a card that was scrolled past quickly.
//
//  The Challenges screen publishes the part of the screen its list really
//  shows (`challengeViewport`): nil while another tab is selected, the app
//  isn't active, or a boss screen covers it. The cards sit in a plain stack,
//  so `onAppear` fires for the ones below the fold too; each card instead
//  compares its own frame with that viewport.
//
//  Once per challenge per session is enforced by `EventTracker`.
//

import SwiftUI

private struct ChallengeViewportKey: EnvironmentKey {
    static let defaultValue: CGRect? = nil
}

extension EnvironmentValues {
    /// The Challenges list's visible area in global coordinates, or nil when
    /// the list isn't actually being looked at.
    var challengeViewport: CGRect? {
        get { self[ChallengeViewportKey.self] }
        set { self[ChallengeViewportKey.self] = newValue }
    }
}

struct ChallengeSighting: ViewModifier {
    let missionId: Int
    /// The card's place in its section, from 0.
    let position: Int
    /// Completed challenges are never reported.
    let isCompleted: Bool

    @Environment(\.challengeViewport) private var viewport
    @State private var frame: CGRect = .zero
    @State private var pending: DispatchWorkItem?

    private static let dwell: TimeInterval = 1

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { frame = proxy.frame(in: .global) }
                        .onChange(of: proxy.frame(in: .global)) { frame = $0 }
                }
            )
            .onAppear { if isHalfVisible { arm() } }
            .onChange(of: isHalfVisible) { visible in visible ? arm() : disarm() }
            .onDisappear { disarm() }
    }

    private var isHalfVisible: Bool {
        guard !isCompleted, let viewport, frame.height > 0 else { return false }
        let overlap = frame.intersection(viewport)
        return !overlap.isNull && overlap.height >= frame.height / 2
    }

    private func arm() {
        guard pending == nil else { return }
        let missionId = missionId
        let position = position
        let item = DispatchWorkItem {
            EventTracker.shared.track(.challengeShown(missionId: missionId, position: position))
        }
        pending = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.dwell, execute: item)
    }

    private func disarm() {
        pending?.cancel()
        pending = nil
    }
}

extension View {
    /// Reports the card as `challenge_shown` once it's been at least half on
    /// screen for a second.
    func challengeSighting(missionId: Int, position: Int, isCompleted: Bool) -> some View {
        modifier(ChallengeSighting(missionId: missionId, position: position, isCompleted: isCompleted))
    }
}
