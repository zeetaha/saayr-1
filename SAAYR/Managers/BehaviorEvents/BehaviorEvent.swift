//
//  BehaviorEvent.swift
//  SAAYR
//
//  The behaviour events the app reports to `POST /events` for personalised
//  challenges ("Behavior Events: Mobile Integration"). Only these four. The
//  server already learns about check-ins, challenges completing, PvP, bosses,
//  groups, rewards and so on from the API calls the app makes, and it rejects
//  those if they're sent as events.
//
//  Every value that reaches `properties` comes from an enum here, so nothing
//  the player typed (names, numbers, search text) can ever be sent.
//
//  `challenge_accepted` is deliberately missing: challenges start on their
//  own today, so there's nothing to accept.
//

import Foundation

/// `feature_key`, exactly as the server expects it.
enum BehaviorFeature: String {
    case map
    case leaderboard
    case rewards
    case pvp
    case boss
    case group
    case groupFeed = "group_feed"
    case petEvolve = "pet_evolve"
    case steps
    case landmark
    case hiddenItem = "hidden_item"
    case zoneUnlock = "zone_unlock"
}

/// `action` for `feature_used`. The server counts these three features only.
enum BehaviorAction: String {
    case openLocation = "open_location"
    case filter
    case switchTab = "switch_tab"
    case openPlayer = "open_player"
    case openReward = "open_reward"
}

/// The optional `screen` of a `screen_view`, where one feature has more
/// than one screen.
enum BehaviorScreen: String {
    case groupList = "group_list"
    case groupPage = "group_page"
    case bossWaitlist = "boss_waitlist"
    case bossBattle = "boss_battle"
    case bossRewards = "boss_rewards"
    case pvpPayment = "pvp_payment"
    case pvpMatch = "pvp_match"
}

enum BehaviorEvent {
    case sessionOpen
    /// A challenge card was at least half on screen for a second.
    case challengeShown(missionId: Int, position: Int)
    /// The main screen of a feature opened.
    case screenView(BehaviorFeature, screen: BehaviorScreen? = nil)
    /// The player did something on the map, leaderboard or rewards screen.
    case featureUsed(BehaviorFeature, BehaviorAction)

    var type: String {
        switch self {
        case .sessionOpen: return "session_open"
        case .challengeShown: return "challenge_shown"
        case .screenView: return "screen_view"
        case .featureUsed: return "feature_used"
        }
    }

    var missionId: Int? {
        if case .challengeShown(let id, _) = self { return id }
        return nil
    }

    /// Exactly the properties the spec lists for each type; anything extra
    /// gets the event rejected.
    var properties: [String: EventValue]? {
        switch self {
        case .sessionOpen:
            return nil
        case .challengeShown(_, let position):
            return ["position": .int(position)]
        case .screenView(let feature, let screen):
            var properties: [String: EventValue] = ["feature_key": .string(feature.rawValue)]
            if let screen { properties["screen"] = .string(screen.rawValue) }
            return properties
        case .featureUsed(let feature, let action):
            return ["feature_key": .string(feature.rawValue), "action": .string(action.rawValue)]
        }
    }
}

enum EventValue: Codable, Equatable {
    case string(String)
    case int(Int)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int.self) {
            self = .int(number)
        } else {
            self = .string(try container.decode(String.self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let text): try container.encode(text)
        case .int(let number): try container.encode(number)
        }
    }

    var json: Any {
        switch self {
        case .string(let text): return text
        case .int(let number): return number
        }
    }
}

/// One event waiting in the on-device queue.
struct QueuedEvent: Codable, Equatable {
    /// Made once, kept across retries: the server stores an id only once.
    let eventId: String
    let type: String
    /// UTC, ending in Z: when it happened, not when it was sent.
    let occurredAt: String
    let sessionId: String
    let missionId: Int?
    let properties: [String: EventValue]?
    /// The account that was signed in when it happened. Not sent: the server
    /// credits whoever's token carries the batch, so anyone else's events are
    /// thrown away before sending.
    let ownerId: Int
    let createdAt: Date

    /// The request's JSON for this event. Absent fields are left out, not
    /// sent as null.
    var payload: [String: Any] {
        var json: [String: Any] = [
            "event_id": eventId,
            "event_type": type,
            "occurred_at": occurredAt,
            "session_id": sessionId,
        ]
        if let missionId { json["mission_id"] = missionId }
        if let properties, !properties.isEmpty {
            json["properties"] = properties.mapValues(\.json)
        }
        return json
    }
}
