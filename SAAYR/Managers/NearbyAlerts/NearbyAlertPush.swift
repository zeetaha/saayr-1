//
//  NearbyAlertPush.swift
//  SAAYR
//
//  What a tap on a nearby check-in alert does: open the map, on the place it
//  named if it named one. Held here from the tap until the map takes it,
//  because a tap that cold-launches the app arrives before there's a tab bar
//  to switch.
//

import Foundation
import Combine

final class NearbyAlertPush: ObservableObject {

    static let shared = NearbyAlertPush()

    /// The `type` in the alert's userInfo. Local, not server-sent, but read the
    /// same way the server's pushes are.
    static let type = "nearby_checkin"

    enum Request: Equatable {
        /// One place: the map opens on its card.
        case location(Int)
        /// Several: the map opens where the player is.
        case area
    }

    @Published private(set) var pending: Request?
    /// When `pending` was set. A place the map never finds — fallen out of
    /// range, or its zone relocked — mustn't pop its card open hours later.
    private var pendingSince: Date?

    /// Acts on a tapped notification if it's one of ours.
    @discardableResult
    static func handle(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard (userInfo["type"] as? String) == type else { return false }
        let id = (userInfo["location_id"] as? Int) ?? (userInfo["location_id"] as? NSNumber)?.intValue
        shared.pending = id.map(Request.location) ?? .area
        shared.pendingSince = Date()
        return true
    }

    /// The request, if one is waiting and still recent enough to act on.
    var current: Request? {
        guard let pending, let since = pendingSince, Date().timeIntervalSince(since) < 120 else { return nil }
        return pending
    }

    func clear() {
        pending = nil
        pendingSince = nil
    }
}
