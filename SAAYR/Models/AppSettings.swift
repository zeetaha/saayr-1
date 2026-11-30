//
//  AppSettings.swift
//  SAAYR
//
//  The launch gate. `/settings` decides whether the app is open yet; until it
//  is, players get the Waitlist flow instead of Sign Up / Log in, and a
//  signed-in player sees Spot Reserved instead of the app. See `AppGate`.
//

import Foundation

struct AppSettingsResponse: Decodable, Sendable {

    /// Whether the app is open for use.
    ///
    /// Defaults to `true` when the field is missing or unreadable, which is
    /// the opposite of how the rest of this codebase defaults — and
    /// deliberate. Every uncertain path has to end with the app usable: a
    /// malformed response is a server problem, and locking everyone out of a
    /// shipped app is a far worse failure than briefly letting them in early.
    let app_unlocked: Bool

    /// When the gate lifts. Display only — `app_unlocked` is what decides.
    /// Nil when the server hasn't set one, in which case the screen can only
    /// say it's waiting.
    let unlockDate: Date?

    private enum CodingKeys: String, CodingKey {
        case app_unlocked, settings
    }

    private enum SettingsKeys: String, CodingKey {
        case app_unlock_date
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        app_unlocked = (try? c.decodeIfPresent(Bool.self, forKey: .app_unlocked)) ?? true

        // Only the one key is read. The rest of `settings` is server-side
        // configuration this app has no use for, and naming it here would
        // mean a new setting could break decoding.
        let nested = try? c.nestedContainer(keyedBy: SettingsKeys.self, forKey: .settings)
        let raw = try? nested?.decodeIfPresent(String.self, forKey: .app_unlock_date)
        // Sent with an explicit `Z`, so the shared parser lands the right
        // instant directly — no timezone correction, unlike boss timestamps.
        unlockDate = UserManager.parseISODate(raw ?? nil)
    }
}
