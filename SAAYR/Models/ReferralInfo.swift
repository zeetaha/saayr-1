//
//  ReferralInfo.swift
//  SAAYR
//
//  `GET /user/referral-info`: the player's own invite code and how their
//  invites are doing. The reward amount and cap are read from here, never
//  written into copy, because the backend can change them.
//

import Foundation

struct ReferralInfoResponse: Decodable {
    let referral_code: String
    /// Friends who signed up with this code.
    let total_referrals: Int?
    /// Signed up, no check-in yet.
    let pending_referrals: Int?
    /// Friends whose first check-in paid XP (at most `reward_cap`).
    let rewarded_referrals: Int?
    let reward_cap: Int?
    /// How many more friends can still earn XP. 0: invites still link, pay nothing.
    let rewards_remaining: Int?
    let xp_per_referral: Int?
    let xp_earned_from_referrals: Int?
    /// This player already entered someone else's code.
    let has_used_code: Bool?
}
