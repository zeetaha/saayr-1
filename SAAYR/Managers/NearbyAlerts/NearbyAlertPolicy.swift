//
//  NearbyAlertPolicy.swift
//  SAAYR
//
//  Who gets told about what, and how often. Kept free of CoreLocation
//  callbacks and notification plumbing so the rules can be read — and one day
//  tested — on their own.
//
//  Everything here runs off a snapshot taken while the app could reach the
//  server, never off a request made when a geofence fires. The auth token is
//  stored `WhenUnlocked`, and a geofence usually fires with the phone locked in
//  a pocket — a request then has no token to send.
//

import Foundation
import CoreLocation

/// One check-in location as the alerts see it. Persisted, so it carries only
/// what the decision needs.
struct NearbySpot: Codable, Equatable {
    let id: Int
    let name: String
    let latitude: Double
    let longitude: Double
    let radiusMeters: Double
    let xp: Int
    let cooldownHours: Int
    /// Absolute rather than "minutes remaining": the snapshot can be hours old
    /// by the time it's read, and a countdown would be wrong by exactly that.
    var cooldownEndsAt: Date?
    var lastCheckIn: Date?

    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
}

extension NearbySpot {
    /// Only places a player checks in at over and over. Landmarks are
    /// discovered, not checked in at; a hidden gem would be spoiled by a push
    /// naming it; a boss target belongs to the fight, which has its own pushes.
    init?(_ response: NearbyLocationResponse, fetchedAt: Date) {
        guard response.is_active != false,
              !response.isLandmark,
              !response.isHiddenGem,
              !response.isBossTarget else { return nil }

        id = response.id
        name = response.name
        latitude = response.latitude
        longitude = response.longitude
        radiusMeters = Double(response.radius_meters)
        xp = response.xp_reward
        cooldownHours = response.cooldown_hours
        if let minutes = response.cooldown_remaining_minutes, minutes > 0 {
            cooldownEndsAt = fetchedAt.addingTimeInterval(TimeInterval(minutes * 60))
        }
        lastCheckIn = response.last_checkin.flatMap(NearbySpot.parseServerDate)
    }

    /// The server's timestamps arrive with and without fractional seconds,
    /// and sometimes without a zone — read as UTC, which is what it stores.
    static func parseServerDate(_ string: String) -> Date? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: string) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: string) { return date }

        let plain = DateFormatter()
        plain.locale = Locale(identifier: "en_US_POSIX")
        plain.timeZone = TimeZone(identifier: "UTC")
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss"] {
            plain.dateFormat = format
            if let date = plain.date(from: string) { return date }
        }
        return nil
    }
}

/// What has already been sent. Stored on the device, because the decision is
/// made on the device.
struct NearbyAlertLedger: Codable {
    /// Every alert in the last day, for the hourly and daily caps.
    private(set) var sentAt: [Date] = []
    /// Locations already named in an alert, by the day they were named.
    private(set) var notified: [String: [Int]] = [:]

    func wasNotifiedToday(_ id: Int, now: Date, calendar: Calendar) -> Bool {
        notified[Self.dayKey(now, calendar), default: []].contains(id)
    }

    func canSend(now: Date, calendar: Calendar) -> Bool {
        let today = sentAt.filter { calendar.isDate($0, inSameDayAs: now) }
        guard today.count < NearbyAlertPolicy.dailyLimit else { return false }
        guard let last = sentAt.max() else { return true }
        return now.timeIntervalSince(last) >= NearbyAlertPolicy.minimumGap
    }

    /// A grouped alert marks every place it counted, so none of them is
    /// announced again on its own later the same day.
    mutating func record(_ ids: [Int], now: Date, calendar: Calendar) {
        let key = Self.dayKey(now, calendar)
        sentAt = sentAt.filter { now.timeIntervalSince($0) < 86_400 } + [now]
        notified = [key: notified[key, default: []] + ids]
    }

    private static func dayKey(_ date: Date, _ calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }
}

enum NearbyAlertPolicy {

    /// How close another place must be to count as "around you".
    static let groupRadius: CLLocationDistance = 500
    static let minimumGap: TimeInterval = 60 * 60
    static let dailyLimit = 3

    enum Alert: Equatable {
        case single(NearbySpot)
        case grouped([NearbySpot])

        var spots: [NearbySpot] {
            switch self {
            case .single(let spot): return [spot]
            case .grouped(let spots): return spots
            }
        }
    }

    static func isEligible(_ spot: NearbySpot, ledger: NearbyAlertLedger, now: Date, calendar: Calendar) -> Bool {
        if let ends = spot.cooldownEndsAt, ends > now { return false }
        if let last = spot.lastCheckIn, calendar.isDate(last, inSameDayAs: now) { return false }
        return !ledger.wasNotifiedToday(spot.id, now: now, calendar: calendar)
    }

    /// The alert, if any, for walking into `enteredId`'s geofence.
    ///
    /// The place that fired has to be one the player can check in at right
    /// now. If it isn't, nothing is sent even when others are close by: each of
    /// those has its own geofence, and saying "you're at" a place 400 m away
    /// would be untrue.
    static func alert(
        entering enteredId: Int,
        around point: CLLocation,
        spots: [NearbySpot],
        ledger: NearbyAlertLedger,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Alert? {
        guard ledger.canSend(now: now, calendar: calendar),
              let entered = spots.first(where: { $0.id == enteredId }),
              isEligible(entered, ledger: ledger, now: now, calendar: calendar)
        else { return nil }

        let others = spots.filter {
            $0.id != enteredId
                && $0.location.distance(from: point) <= groupRadius
                && isEligible($0, ledger: ledger, now: now, calendar: calendar)
        }
        return others.isEmpty ? .single(entered) : .grouped([entered] + others)
    }
}
