//
//  InviteRewardPush.swift
//  SAAYR
//
//  The `invite_reward` push: a friend this player invited did their first
//  check-in and the server has already added the XP. The title and body come
//  from the server (admins can edit them), so the app shows the push as it
//  arrives and only makes sure the XP on screen catches up.
//
//  Payload (all strings): {"type":"invite_reward","friend_user_id":"123","xp":"5"}
//

import Foundation

extension Notification.Name {
    /// The player's XP changed outside a screen's own actions, so whatever
    /// shows it should re-read.
    static let xpBalanceChanged = Notification.Name("xpBalanceChanged")
}

enum InviteRewardPush {
    static let type = "invite_reward"

    /// Acts on a notification payload if it's an invite reward. Returns
    /// whether it was one.
    @discardableResult
    static func handle(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard (userInfo["type"] as? String) == type else { return false }
        NotificationCenter.default.post(name: .xpBalanceChanged, object: nil)
        return true
    }
}
