//
//  NotificationPreferences.swift
//  SAAYR
//
//  Notification choices made in Settings and acted on elsewhere — the toggle
//  lives in one screen, the geofencing that reads it in a manager that runs
//  with no screen at all.
//

import Foundation

enum NotificationPreferences {

    /// Whether to alert the player when they're near a place they can check
    /// in at. On by default: iOS still asks for "Always" location before any
    /// alert can fire, and that question is where the player actually decides.
    static let nearbyCheckInAlertsKey = "notifications.nearbyCheckInAlerts"

    /// Set once the "Always" explainer has been shown, whichever button was
    /// tapped. It's offered once; Settings is where to change your mind.
    static let nearbyAlertsPrimerShownKey = "notifications.nearbyAlertsPrimerShown"

    /// `@AppStorage` reads a missing key as `false`. Same reason as
    /// `MapPreferences.registerDefaults`.
    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [nearbyCheckInAlertsKey: true])
    }

    static var nearbyCheckInAlertsEnabled: Bool {
        UserDefaults.standard.bool(forKey: nearbyCheckInAlertsKey)
    }
}
