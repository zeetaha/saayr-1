//
//  EventTracker.swift
//  SAAYR
//
//  Keeps behaviour events (see `BehaviorEvent`) in a queue on the device and
//  sends them to `POST /events`. The player never waits for it and never
//  sees an error from it.
//
//  Sessions: a new `session_id` (and a `session_open`) when the app becomes
//  active with someone signed in and there's no session yet, when someone
//  signs in, and when the app comes back after 30 minutes or more in the
//  background. A launch in the background (silent push, geofence) never
//  becomes active, so it never starts one.
//
//  Sending: at 20 queued events, every 60 seconds while the app is active,
//  and when it goes to the background; at most 100 per request. A batch is
//  sent with a token read at that moment, outside the shared Alamofire
//  session, so it can't go out (or be retried) under another account.
//
//  On logout the outgoing player's events are sent with their own token and
//  the queue is emptied, because the server credits events to whoever's
//  token carries them.
//
//  Call the public methods on the main thread.
//

import Foundation
import UIKit

final class EventTracker {
    static let shared = EventTracker()

    private static let sendAtCount = 20
    private static let sendEvery: TimeInterval = 60
    private static let batchLimit = 100
    private static let sessionGap: TimeInterval = 30 * 60
    /// The server rejects anything older.
    private static let maxAge: TimeInterval = 7 * 24 * 60 * 60
    /// Offline for a long time, the oldest go first.
    private static let queueLimit = 1000
    private static let firstRetry: TimeInterval = 30
    private static let longestRetry: TimeInterval = 15 * 60

    private let work = DispatchQueue(label: "com.saayr.behavior-events")
    private let http: URLSession
    private let fileURL: URL?

    // Only touched on `work`.
    private var events: [QueuedEvent] = []
    private var sessionId: String?
    private var sessionOwner: Int?
    private var backgroundedAt: Date?
    /// Sent once per session.
    private var shownMissions: Set<Int> = []
    private var usedFeatures: Set<String> = []
    private var isSending = false
    private var failures = 0
    private var retryAfter: Date?
    private var timer: DispatchSourceTimer?

    private static let timestamp: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]   // "2026-12-11T17:04:10Z"
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    private static let appVersion: String = {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        return String(version.prefix(20))
    }()

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        http = URLSession(configuration: config)

        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("BehaviorEvents", isDirectory: true)
        if let folder {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        fileURL = folder?.appendingPathComponent("queue.json")
        work.async { self.load() }
    }

    // MARK: - App and account changes

    /// The scene became active (never called for a background launch).
    func appBecameActive() {
        let user = Self.currentUserId
        work.async {
            self.startTimer()
            let away = self.backgroundedAt.map { Date().timeIntervalSince($0) } ?? 0
            self.backgroundedAt = nil
            guard let user else { return }
            if self.sessionId == nil || self.sessionOwner != user || away >= Self.sessionGap {
                self.startSession(for: user)
            }
        }
    }

    /// The scene went to the background: note when, and send what's queued.
    func appEnteredBackground() {
        work.async {
            self.backgroundedAt = Date()
            self.stopTimer()
        }
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        task = app.beginBackgroundTask(withName: "BehaviorEvents") {
            app.endBackgroundTask(task)
            task = .invalid
        }
        work.async {
            self.sendNext(ignoringBackoff: true) {
                DispatchQueue.main.async {
                    guard task != .invalid else { return }
                    app.endBackgroundTask(task)
                    task = .invalid
                }
            }
        }
    }

    /// Someone signed in. Logout cleared the last session, so this starts a
    /// new one unless a screen already did a moment ago.
    func userSignedIn() {
        guard let user = Self.currentUserId else { return }
        work.async {
            if self.sessionId == nil || self.sessionOwner != user {
                self.startSession(for: user)
            }
        }
    }

    /// Called by logout before the token is cleared. Sends the player's
    /// queued events with their own token (once; dropped if that fails), then
    /// forgets everything. `sendPending` is false when the account was
    /// blocked or the session expired: the token no longer works.
    func userSigningOut(sendPending: Bool) {
        let token = TokenManager.shared.accessToken
        let user = Self.currentUserId
        work.sync {
            let theirs = user.map { user in self.events.filter { $0.ownerId == user } } ?? []
            self.forgetEverything()
            guard sendPending, let token, !theirs.isEmpty else { return }
            for start in stride(from: 0, to: theirs.count, by: Self.batchLimit) {
                let batch = Array(theirs[start..<min(start + Self.batchLimit, theirs.count)])
                self.post(batch, token: token) { status, body in
                    Self.debugLog("logout batch of \(batch.count) → \(status.map(String.init) ?? "no response")", body: body)
                }
            }
        }
    }

    // MARK: - Tracking

    /// Queues an event for the signed-in player. Nothing happens when nobody
    /// is signed in.
    func track(_ event: BehaviorEvent) {
        guard let user = Self.currentUserId, TokenManager.shared.accessToken != nil else { return }
        let isActive = UIApplication.shared.applicationState == .active
        let now = Date()
        work.async {
            if self.sessionId == nil || self.sessionOwner != user {
                guard isActive else { return }
                self.startSession(for: user)
            }
            switch event {
            case .challengeShown(let missionId, _):
                guard self.shownMissions.insert(missionId).inserted else { return }
            case .featureUsed(let feature, let action):
                guard self.usedFeatures.insert("\(feature.rawValue).\(action.rawValue)").inserted else { return }
            case .sessionOpen, .screenView:
                break
            }
            self.enqueue(event, owner: user, at: now)
        }
    }

    // MARK: - Queue (on `work`)

    private func startSession(for user: Int) {
        sessionId = UUID().uuidString
        sessionOwner = user
        shownMissions = []
        usedFeatures = []
        enqueue(.sessionOpen, owner: user, at: Date())
    }

    private func enqueue(_ event: BehaviorEvent, owner: Int, at date: Date) {
        guard let sessionId else { return }
        let queued = QueuedEvent(
            eventId: UUID().uuidString,
            type: event.type,
            occurredAt: Self.timestamp.string(from: date),
            sessionId: sessionId,
            missionId: event.missionId,
            properties: event.properties,
            ownerId: owner,
            createdAt: date
        )
        events.append(queued)
        if events.count > Self.queueLimit {
            events.removeFirst(events.count - Self.queueLimit)
        }
        save()
        Self.debugLog("queued \(queued.type) \(queued.payload["properties"].map { "\($0)" } ?? "") mission=\(queued.missionId.map(String.init) ?? "-") (\(events.count) waiting)")
        if events.count >= Self.sendAtCount { sendNext() }
    }

    private func forgetEverything() {
        events = []
        sessionId = nil
        sessionOwner = nil
        shownMissions = []
        usedFeatures = []
        failures = 0
        retryAfter = nil
        save()
    }

    /// Drops what the server would reject or credit to the wrong player.
    private func prune(for user: Int?) {
        let cutoff = Date().addingTimeInterval(-Self.maxAge)
        let before = events.count
        events.removeAll { $0.createdAt < cutoff || (user != nil && $0.ownerId != user) }
        if events.count != before { save() }
    }

    // MARK: - Sending (on `work`)

    private func sendNext(ignoringBackoff: Bool = false, completion: (() -> Void)? = nil) {
        if isSending { completion?(); return }
        if !ignoringBackoff, let retryAfter, retryAfter > Date() { completion?(); return }
        let user = Self.currentUserId
        prune(for: user)
        guard let user else { completion?(); return }
        let batch = Array(events.filter { $0.ownerId == user }.prefix(Self.batchLimit))
        guard !batch.isEmpty else { completion?(); return }

        isSending = true
        // Refresh first if the token is about to expire, as every other
        // request does, then send with whatever token is current, provided
        // it still belongs to the same player.
        TokenManager.shared.refreshIfNeeded { _ in
            self.work.async {
                guard let token = TokenManager.shared.accessToken, Self.currentUserId == user else {
                    self.isSending = false
                    completion?()
                    return
                }
                self.post(batch, token: token) { status, body in
                    self.work.async {
                        self.isSending = false
                        let sent = self.handle(status: status, body: body, batch: batch)
                        if sent && self.events.contains(where: { $0.ownerId == user }) {
                            // Bigger queues go in more than one request.
                            self.sendNext(ignoringBackoff: ignoringBackoff, completion: completion)
                        } else {
                            completion?()
                        }
                    }
                }
            }
        }
    }

    /// Applies the response table. Returns whether the batch went through.
    private func handle(status: Int?, body: Data?, batch: [QueuedEvent]) -> Bool {
        let ids = Set(batch.map(\.eventId))
        switch status {
        case .some(200..<300):
            // Accepted, including any listed as rejected: retrying won't help.
            events.removeAll { ids.contains($0.eventId) }
            failures = 0
            retryAfter = nil
            Self.debugLog("sent \(batch.count) → \(status!)", body: body)
            save()
            return true
        case .some(401):
            // Refresh as usual; the next attempt sends again.
            TokenManager.shared.refreshIfNeeded { _ in }
            backOff()
            Self.debugLog("401, will retry", body: body)
        case .some(403):
            // Blocked or inactive: drop everything and let the usual
            // blocked-account flow sign the player out.
            events = []
            save()
            Self.debugLog("403, queue cleared", body: body)
            if let body,
               let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
               let detail = json["detail"] as? String,
               detail.lowercased().contains("blocked") {
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .userAccountBlocked, object: detail)
                }
            }
        case .some(400..<500):
            // 422: the format is wrong and nothing was saved. Any other 4xx
            // (a server without this endpoint answers 404) won't get better
            // by retrying either.
            events.removeAll { ids.contains($0.eventId) }
            save()
            Self.debugLog("\(status!), batch dropped", body: body)
        default:
            // 5xx, timeout or offline: keep them and wait longer each time.
            backOff()
            Self.debugLog("\(status.map(String.init) ?? "no response"), will retry")
        }
        return false
    }

    private func backOff() {
        failures += 1
        let delay = min(Self.firstRetry * pow(2, Double(failures - 1)), Self.longestRetry)
        retryAfter = Date().addingTimeInterval(delay)
    }

    private func post(_ batch: [QueuedEvent], token: String, completion: @escaping (Int?, Data?) -> Void) {
        guard let url = URL(string: WebService.events) else { completion(nil, nil); return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "platform": "ios",
            "app_version": Self.appVersion,
            "events": batch.map(\.payload),
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        http.dataTask(with: request) { data, response, _ in
            completion((response as? HTTPURLResponse)?.statusCode, data)
        }.resume()
    }

    // MARK: - Timer (on `work`)

    private func startTimer() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: work)
        timer.schedule(deadline: .now() + Self.sendEvery, repeating: Self.sendEvery)
        timer.setEventHandler { [weak self] in self?.sendNext() }
        timer.resume()
        self.timer = timer
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    // MARK: - Storage (on `work`)

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let saved = try? JSONDecoder().decode([QueuedEvent].self, from: data) else { return }
        events = saved
        prune(for: nil)
    }

    private func save() {
        guard let fileURL, let data = try? JSONEncoder().encode(events) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: - Helpers

    private static var currentUserId: Int? { UserModel.shared.user?.id }

    private static func debugLog(_ message: String, body: Data? = nil) {
        #if DEBUG
        var line = "📊 Events: \(message)"
        if let body, let text = String(data: body, encoding: .utf8) { line += " \(text)" }
        NSLog("%@", line)
        #endif
    }
}
