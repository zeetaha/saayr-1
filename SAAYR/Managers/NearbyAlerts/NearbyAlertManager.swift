//
//  NearbyAlertManager.swift
//  SAAYR
//
//  Tells a player with the app closed that they're at a place they can check
//  in at. iOS geofencing, not continuous tracking: the OS watches up to 20
//  circles for us and wakes the app when one is entered.
//
//  There are more locations than circles, so only the nearest are watched and
//  the set follows the player. The 20th circle is an anchor around wherever
//  the set was last chosen; leaving it means the nearest have changed. Significant
//  location changes back that up — cheap, cell and Wi-Fi based, and they
//  relaunch a terminated app.
//
//  Its own CLLocationManager, separate from the map's: this one has to exist
//  from launch, including a launch iOS makes in the background just to deliver
//  a region event, when no map exists.
//

import Foundation
import CoreLocation
import UIKit
import UserNotifications
import Combine
import os

final class NearbyAlertManager: NSObject, ObservableObject, CLLocationManagerDelegate {

    static let shared = NearbyAlertManager()

    /// Published for Settings, which shows why alerts can't fire without
    /// "Always".
    @Published private(set) var authorization: CLAuthorizationStatus = .notDetermined

    /// Nonisolated: also written to from the notification centre's completion
    /// handler, which runs off the main thread.
    nonisolated private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SAAYR", category: "NearbyAlerts")

    // Region identifiers. The shared prefix marks which regions are ours to
    // remove, should anything else ever monitor regions.
    private static let regionPrefix = "saayr."
    private static let spotPrefix = "saayr.spot."
    private static let anchorId = "saayr.anchor"
    /// iOS allows 20 per app; the anchor takes one.
    private static let spotRegionLimit = 19
    /// Below roughly this, iOS geofences fire late or not at all.
    private static let minimumRegionRadius: CLLocationDistance = 100

    private static let snapshotRadiusKM = 50
    private static let snapshotMaxAge: TimeInterval = 30 * 60
    private static let snapshotRecentreDistance: CLLocationDistance = 10_000
    /// Movement that's worth re-choosing the nearest regions for.
    private static let rebuildDistance: CLLocationDistance = 250

    private static let snapshotKey = "nearbyAlerts.snapshot"
    private static let ledgerKey = "nearbyAlerts.ledger"
    /// Set while signed in. Persisted, because a background relaunch for a
    /// region event happens with no UI that could say who's signed in.
    private static let activeKey = "nearbyAlerts.active"
    private static let alwaysRequestedKey = "nearbyAlerts.alwaysRequested"

    private struct Snapshot: Codable {
        var spots: [NearbySpot]
        let fetchedAt: Date
        let latitude: Double
        let longitude: Double
    }

    private let manager = CLLocationManager()
    private let defaults = UserDefaults.standard
    private var snapshot: Snapshot?
    /// Where the watched set was last chosen from. Nil forces a re-choose on
    /// the next fix.
    private var lastBuiltAround: CLLocation?
    private var isFetchingSnapshot = false

    private override init() {
        super.init()
        snapshot = defaults.data(forKey: Self.snapshotKey)
            .flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }
        manager.delegate = self
        authorization = manager.authorizationStatus
    }

    /// Alerts can fire only with all three: the player wants them, iOS allows
    /// them, and someone is signed in.
    var isEnabled: Bool {
        NotificationPreferences.nearbyCheckInAlertsEnabled
            && authorization == .authorizedAlways
            && defaults.bool(forKey: Self.activeKey)
            && CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self)
    }

    // MARK: - Lifecycle

    /// Called from `didFinishLaunching`. Creating the manager there is what
    /// lets iOS hand over the region event it relaunched the app for, and
    /// significant-change monitoring has to be restarted by every launch.
    func activate() {
        if isEnabled { manager.startMonitoringSignificantLocationChanges() }
    }

    func signedIn() {
        defaults.set(true, forKey: Self.activeKey)
        reconfigure()
    }

    /// The snapshot and ledger go with the account: the next player to sign in
    /// on this phone has their own cooldowns and their own daily allowance.
    func signedOut() {
        defaults.set(false, forKey: Self.activeKey)
        stopMonitoring()
        snapshot = nil
        defaults.removeObject(forKey: Self.snapshotKey)
        defaults.removeObject(forKey: Self.ledgerKey)
    }

    /// Re-reads every condition and starts or stops to match. Called whenever
    /// one of them may have changed.
    func reconfigure() {
        guard isEnabled else {
            stopMonitoring()
            return
        }
        manager.startMonitoringSignificantLocationChanges()
        lastBuiltAround = nil
        if let location = manager.location { handleMovement(location) }
        manager.requestLocation()
    }

    private func stopMonitoring() {
        manager.stopMonitoringSignificantLocationChanges()
        for region in manager.monitoredRegions where region.identifier.hasPrefix(Self.regionPrefix) {
            manager.stopMonitoring(for: region)
        }
        lastBuiltAround = nil
    }

    // MARK: - Check-ins made in the app

    /// A check-in the player just made, applied to the snapshot straight
    /// away. Otherwise walking back past the same door before the next
    /// refresh would announce a place they're on cooldown at.
    func recordCheckIn(locationId: Int) {
        guard var current = snapshot,
              let index = current.spots.firstIndex(where: { $0.id == locationId }) else { return }
        let now = Date()
        current.spots[index].lastCheckIn = now
        current.spots[index].cooldownEndsAt = now.addingTimeInterval(TimeInterval(current.spots[index].cooldownHours * 3600))
        saveSnapshot(current)
    }

    // MARK: - Permission

    /// After a first successful check-in, while the player has only granted
    /// "While Using" and hasn't been asked before.
    var shouldOfferPrimer: Bool {
        authorization == .authorizedWhenInUse
            && NotificationPreferences.nearbyCheckInAlertsEnabled
            && !defaults.bool(forKey: NotificationPreferences.nearbyAlertsPrimerShownKey)
    }

    func markPrimerShown() {
        defaults.set(true, forKey: NotificationPreferences.nearbyAlertsPrimerShownKey)
    }

    /// iOS shows its "Change to Always Allow" prompt once per install. Once
    /// that's been used, only the Settings app can change the answer.
    func requestAlwaysOrOpenSettings() {
        let canPrompt = authorization == .notDetermined
            || (authorization == .authorizedWhenInUse && !defaults.bool(forKey: Self.alwaysRequestedKey))
        if canPrompt {
            defaults.set(true, forKey: Self.alwaysRequestedKey)
            manager.requestAlwaysAuthorization()
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Choosing the watched regions

    private func handleMovement(_ location: CLLocation) {
        guard isEnabled else { return }
        refreshSnapshotIfNeeded(around: location)
        if let last = lastBuiltAround, location.distance(from: last) < Self.rebuildDistance { return }
        rebuildRegions(around: location)
    }

    /// The nearest spots get a region each; the anchor gets the rest of the
    /// allowance. Regions already watched are left alone, so iOS doesn't lose
    /// track of whether the player is inside them.
    private func rebuildRegions(around location: CLLocation) {
        lastBuiltAround = location

        let nearest = (snapshot?.spots ?? [])
            .sorted { $0.location.distance(from: location) < $1.location.distance(from: location) }
            .prefix(Self.spotRegionLimit)
        // Reported as -1 where monitoring isn't supported, which would make
        // every radius below negative.
        let maxRadius = manager.maximumRegionMonitoringDistance > 0 ? manager.maximumRegionMonitoringDistance : 20_000

        var wanted: [String: CLCircularRegion] = [:]
        for spot in nearest {
            let radius = min(max(spot.radiusMeters, Self.minimumRegionRadius), maxRadius)
            let region = CLCircularRegion(center: spot.location.coordinate, radius: radius, identifier: Self.spotPrefix + String(spot.id))
            region.notifyOnEntry = true
            region.notifyOnExit = false
            wanted[region.identifier] = region
        }

        // Reaches the farthest watched spot, so leaving it means a spot that
        // isn't watched may now be nearer than one that is.
        let reach = nearest.last.map { $0.location.distance(from: location) } ?? 5_000
        let anchor = CLCircularRegion(center: location.coordinate, radius: min(max(reach, 500), 20_000, maxRadius), identifier: Self.anchorId)
        anchor.notifyOnEntry = false
        anchor.notifyOnExit = true

        for region in manager.monitoredRegions where region.identifier.hasPrefix(Self.regionPrefix) {
            if region.identifier != Self.anchorId, wanted[region.identifier] != nil {
                wanted.removeValue(forKey: region.identifier)
            } else {
                manager.stopMonitoring(for: region)
            }
        }
        wanted.values.forEach { manager.startMonitoring(for: $0) }
        manager.startMonitoring(for: anchor)

        Self.log.log("📍 watching \(nearest.count, privacy: .public) spots, anchor \(Int(anchor.radius), privacy: .public) m")
    }

    // MARK: - Snapshot

    /// Pulls the spots around the player when the snapshot is old or was taken
    /// somewhere else. Only when the token can be read: a locked phone can't
    /// sign the request, and the existing snapshot is good enough until it's
    /// unlocked.
    private func refreshSnapshotIfNeeded(around location: CLLocation) {
        if let current = snapshot {
            let age = Date().timeIntervalSince(current.fetchedAt)
            let centre = CLLocation(latitude: current.latitude, longitude: current.longitude)
            guard age > Self.snapshotMaxAge || location.distance(from: centre) > Self.snapshotRecentreDistance else { return }
        }
        guard !isFetchingSnapshot,
              UIApplication.shared.isProtectedDataAvailable,
              TokenManager.shared.accessToken != nil else { return }

        isFetchingSnapshot = true
        var task: UIBackgroundTaskIdentifier = .invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "NearbyAlertsSnapshot") {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }

        var fetched: [NearbyLocationResponse]?
        var zones: [Zone] = []
        let group = DispatchGroup()

        group.enter()
        LocationAPI.shared.fetchNearbyForAlerts(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            radiusKM: Self.snapshotRadiusKM
        ) { locations in
            fetched = locations
            group.leave()
        }

        // Same rule as the map's pins: a place in a locked zone isn't one the
        // player can go to, so it isn't one to tell them about.
        group.enter()
        ServiceModel.shared.fetchZones { result in
            if case .success(let response) = result { zones = response.zones }
            group.leave()
        }

        group.notify(queue: .main) { [weak self] in
            defer {
                if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
            }
            guard let self else { return }
            self.isFetchingSnapshot = false
            guard let fetched, self.isEnabled else { return }

            let now = Date()
            let spots = ZoneVisibility.inUnlockedZones(fetched, zones: zones)
                .compactMap { NearbySpot($0, fetchedAt: now) }
            self.saveSnapshot(Snapshot(
                spots: spots,
                fetchedAt: now,
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            ))
            Self.log.log("📍 snapshot: \(spots.count, privacy: .public) spots")
            self.rebuildRegions(around: location)
        }
    }

    private func saveSnapshot(_ value: Snapshot) {
        snapshot = value
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: Self.snapshotKey)
        }
    }

    // MARK: - Entering a spot

    private func handleEntry(spotId: Int, region: CLCircularRegion) {
        guard isEnabled, let spots = snapshot?.spots else { return }
        // "While the app is closed": with it on screen, the map already shows
        // all of this.
        guard UIApplication.shared.applicationState != .active else { return }

        // The fix iOS woke us with is only a few seconds old; failing that,
        // the region's own centre is close enough to group around.
        let point: CLLocation
        if let fix = manager.location,
           fix.timestamp.timeIntervalSinceNow > -120,
           fix.horizontalAccuracy >= 0, fix.horizontalAccuracy <= 300 {
            point = fix
        } else {
            point = CLLocation(latitude: region.center.latitude, longitude: region.center.longitude)
        }

        var ledger = defaults.data(forKey: Self.ledgerKey)
            .flatMap { try? JSONDecoder().decode(NearbyAlertLedger.self, from: $0) } ?? NearbyAlertLedger()
        guard let alert = NearbyAlertPolicy.alert(entering: spotId, around: point, spots: spots, ledger: ledger) else {
            Self.log.log("📍 entered spot \(spotId, privacy: .public): no alert")
            return
        }

        ledger.record(alert.spots.map(\.id), now: Date(), calendar: .current)
        if let data = try? JSONEncoder().encode(ledger) {
            defaults.set(data, forKey: Self.ledgerKey)
        }
        post(alert)
    }

    private func post(_ alert: NearbyAlertPolicy.Alert) {
        // Read straight from storage: there's no LanguageManager when iOS
        // launches the app in the background for this.
        let isEnglish = (defaults.string(forKey: "selectedLanguage") ?? Language.english.rawValue) != Language.arabic.rawValue

        let content = UNMutableNotificationContent()
        content.userInfo = ["type": NearbyAlertPush.type]
        switch alert {
        case .single(let spot):
            content.body = isEnglish
                ? "You're at \(spot.name) — check in for +\(spot.xp) XP"
                : "أنت في \(spot.name) — سجّل حضورك واحصل على +\(spot.xp) XP"
            content.userInfo["location_id"] = spot.id
        case .grouped(let spots):
            let total = spots.reduce(0) { $0 + $1.xp }
            let places: String
            switch spots.count {
            case 2: places = "مكانان"
            case 3...10: places = "\(spots.count) أماكن"
            default: places = "\(spots.count) مكانًا"
            }
            content.body = isEnglish
                ? "\(spots.count) places around you — up to \(total) XP"
                : "\(places) حولك — حتى \(total) XP"
        }
        // Downloaded by NotificationSoundStore; iOS plays its default if the
        // file isn't there yet.
        content.sound = UNNotificationSound(named: UNNotificationSoundName(NotificationSoundStore.fileName(for: "checkin")))
        content.threadIdentifier = NearbyAlertPush.type

        let request = UNNotificationRequest(identifier: "\(NearbyAlertPush.type).\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                Self.log.error("📍 alert not delivered: \(error.localizedDescription, privacy: .public)")
            }
        }
        Self.log.log("📍 alert sent for \(alert.spots.map(\.id), privacy: .public)")
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorization = manager.authorizationStatus
        reconfigure()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        handleMovement(location)
    }

    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard region.identifier.hasPrefix(Self.spotPrefix),
              let circle = region as? CLCircularRegion,
              let id = Int(region.identifier.dropFirst(Self.spotPrefix.count)) else { return }
        handleEntry(spotId: id, region: circle)
    }

    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        guard region.identifier == Self.anchorId else { return }
        lastBuiltAround = nil
        manager.requestLocation()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Self.log.error("📍 location failed: \(error.localizedDescription, privacy: .public)")
    }

    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        Self.log.error("📍 monitoring failed for \(region?.identifier ?? "?", privacy: .public): \(error.localizedDescription, privacy: .public)")
    }
}
