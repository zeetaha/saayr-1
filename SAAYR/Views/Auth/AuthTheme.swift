//
//  AuthTheme.swift
//  SAAYR
//
//  Tokens for the splash, sign-up and log-in screens, read off the "Ready For
//  Dev" page of the Saayr Figma file. Every colour carries its dark-mode value
//  from the dark frames, so these screens follow the system appearance as soon
//  as the app stops forcing light mode.
//

import SwiftUI
import UIKit

enum AuthTheme {

    // MARK: Colours

    static let screen         = Color(light: "#FFFFFF", dark: "#012120")
    static let splash         = Color(hex: "#005854")
    /// "Welcome to Saayr!" / "Welcome back!"
    static let brand          = Color(light: "#005854", dark: "#00FFB6")
    /// Headings, the back chevron.
    static let heading        = Color(light: "#1F4C49", dark: "#E1F0F0")
    /// Field labels and the "We've sent a code" line.
    static let label          = Color(light: "#547E7A", dark: "#D5EAE4")
    static let placeholder    = Color(light: "#7A9594", dark: "#527472")
    static let input          = Color(light: "#005854", dark: "#D0DFDF")
    static let fieldFill      = Color(light: "#FFFFFF", dark: "#012120")
    static let fieldBorder    = Color(light: "#C5D0D0", dark: "#0D3A37")
    /// Border of a field that is focused or holds a value.
    static let fieldActive    = Color(light: "#72A49C", dark: "#00FFB6")
    static let error          = Color(hex: "#EF4444")
    static let link           = Color(hex: "#00968D")
    static let buttonFill     = Color(light: "#005854", dark: "#00FFB6")
    static let buttonLabel    = Color(light: "#00FFB6", dark: "#005854")
    static let buttonFillOff  = Color(light: "#C3DBD7", dark: "#0A5A4C")
    static let buttonLabelOff = Color(light: "#A4C1BF", dark: "#083634")
    /// Body copy and the terms line on the entry screen.
    static let muted          = Color(hex: "#7A9594")
    /// "Have an account?"
    static let prompt         = Color(light: "#527472", dark: "#C5D0D0")
    /// "Log in" next to the prompt.
    static let promptAction   = Color(light: "#005854", dark: "#00FFB6")
    static let pillFill       = Color(light: "#F2F9F9", dark: "#08302E")
    static let pillBorder     = Color(light: "#DAEEEC", dark: "#12423F")
    static let pillLabel      = Color(light: "#527472", dark: "#C5D0D0")
    static let pattern        = Color(hex: "#005854")
    /// Spot Reserved's "Bring your friends along" card and its code pill.
    static let inviteCard       = Color(light: "#D9F2F0", dark: "#11423F")
    static let inviteCardBorder = Color(light: "#DAEEEC", dark: "#12423F")
    static let invitePillBorder = Color(light: "#D9F2F0", dark: "#11423F")

    // MARK: Metrics (the frames are 393 × 852)

    static let gutter: CGFloat = 20
    /// From the top of the safe area to the back chevron.
    static let topBarInset: CGFloat = 41
    /// From the bottom of the top bar to the first line of content.
    static let contentInset: CGFloat = 88
    static let fieldHeight: CGFloat = 52
    static let fieldRadius: CGFloat = 12
    static let buttonHeight: CGFloat = 48
    /// Space under the primary button.
    static let footerInset: CGFloat = 24
}

// MARK: - Type

/// The Saayr text styles. The file sets everything in Thmanyah Sans; until its
/// font files are bundled (and listed under `UIAppFonts` in Info.plist) the
/// faces don't resolve and each style falls back to the system font at the
/// same size and weight, so swapping the font in is a resource change only.
enum AuthTextStyle {
    case h2Bold        // 24 / 32
    case titleBold     // 20 / 28
    case titleMedium   // 20 / 28
    case title2Medium  // 18 / 24
    case title2Bold    // 18 / 24
    case body          // 16 / 24
    case bodyMedium    // 16 / 24
    case bodyBold      // 16 / 24
    case caption       // 14 / 20
    case captionMedium // 14 / 20
    case captionBold   // 14 / 20
    case caption2      // 12 / 20

    var size: CGFloat {
        switch self {
        case .h2Bold: return 24
        case .titleBold, .titleMedium: return 20
        case .title2Medium, .title2Bold: return 18
        case .body, .bodyBold, .bodyMedium: return 16
        case .caption, .captionMedium, .captionBold: return 14
        case .caption2: return 12
        }
    }

    var weight: Font.Weight {
        switch self {
        case .h2Bold, .titleBold, .title2Bold, .bodyBold, .captionBold: return .bold
        case .titleMedium, .title2Medium, .bodyMedium, .captionMedium: return .medium
        case .body, .caption, .caption2: return .regular
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .h2Bold: return 32
        case .titleBold, .titleMedium: return 28
        case .title2Medium, .title2Bold, .body, .bodyBold, .bodyMedium: return 24
        case .caption, .captionMedium, .captionBold, .caption2: return 20
        }
    }

    var font: Font { SaayrFont.font(size: size, weight: weight) }
}

enum SaayrFont {
    /// PostScript names of the Thmanyah Sans faces the designs use.
    private static let faces: [Font.Weight: String] = [
        .regular: "ThmanyahSans-Regular",
        .medium: "ThmanyahSans-Medium",
        .bold: "ThmanyahSans-Bold",
    ]

    static func font(size: CGFloat, weight: Font.Weight) -> Font {
        if let name = faces[weight], UIFont(name: name, size: size) != nil {
            return .custom(name, size: size)
        }
        return .system(size: size, weight: weight)
    }
}

extension View {
    func authText(_ style: AuthTextStyle) -> some View {
        font(style.font)
            .lineSpacing(max(0, style.lineHeight - style.size * 1.2))
    }
}

extension Color {
    /// A colour that follows the interface style.
    init(light: String, dark: String) {
        let lightColor = UIColor(Color(hex: light))
        let darkColor = UIColor(Color(hex: dark))
        self.init(UIColor { $0.userInterfaceStyle == .dark ? darkColor : lightColor })
    }
}
