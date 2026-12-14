//
//  SpotReservedView.swift
//  SAAYR
//
//  "Waitlist – 04 Spot Reserved": where a signed-in player stays until the
//  app unlocks. Reached by joining the waitlist, by logging in to it, or by
//  opening the app pre-launch with an active session. The root swaps it for
//  the app as soon as `AppGate` says the app is open.
//
//  The invite code comes from `GET /user/referral-info` (the profile's
//  `referral_code` if that fails), the name from the profile. Share opens
//  the native share sheet with the text from the Waitlist notes. Log out at
//  the bottom signs out and returns to Join.
//

import SwiftUI
import UIKit

struct SpotReservedView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager

    @State private var name = ""
    @State private var code: String?
    @State private var justCopied = false

    private var copy: AuthCopy { AuthCopy(isEnglish: languageManager.currentLanguage == .english) }

    var body: some View {
        AuthScaffold(onBack: nil) {
            VStack(spacing: 64) {
                VStack(spacing: 16) {
                    Text(copy.spotReservedTitle(name))
                        .authText(.title2Bold)
                        .foregroundColor(AuthTheme.brand)
                    Text(copy.spotReservedBody)
                        .authText(.body)
                        .foregroundColor(AuthTheme.muted)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

                inviteCard
                followUs
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .padding(.horizontal, 14)
        } footer: {
            // "Spot Reserved — Log out": back to Join, no confirmation.
            AuthTertiaryButton(title: copy.logOut) {
                authManager.logout()
            }
        }
        .onAppear {
            name = authManager.tempFullName
            loadProfile()
        }
    }

    // MARK: Invite card

    private var inviteCard: some View {
        VStack(spacing: 16) {
            VStack(spacing: 8) {
                Text(copy.bringFriends)
                    .authText(.body)
                    .foregroundColor(AuthTheme.heading)
                Text(copy.inviteThem)
                    .authText(.caption)
                    .foregroundColor(AuthTheme.prompt)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                codePill
                shareButton
            }
        }
        .padding(.vertical, 24)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(AuthTheme.inviteCard)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(AuthTheme.inviteCardBorder, lineWidth: 1)
        )
    }

    private var codePill: some View {
        HStack(spacing: 12) {
            if let code {
                Text(code)
                    .authText(.bodyBold)
                    .foregroundColor(AuthTheme.heading)
                    .frame(maxWidth: .infinity)
                Button {
                    UIPasteboard.general.string = code
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeOut(duration: 0.15)) { justCopied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        withAnimation(.easeOut(duration: 0.2)) { justCopied = false }
                    }
                } label: {
                    Image(systemName: justCopied ? "checkmark" : "square.on.square")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(AuthTheme.heading)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(justCopied ? copy.copied : copy.copyCode))
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Capsule().fill(AuthTheme.screen))
        .overlay(Capsule().strokeBorder(AuthTheme.invitePillBorder, lineWidth: 1))
        .environment(\.layoutDirection, .leftToRight)
    }

    @ViewBuilder
    private var shareButton: some View {
        let label = Text(copy.share)
            .authText(.bodyMedium)
            .foregroundColor(AuthTheme.buttonLabel)
            .padding(.horizontal, 16)
            .frame(minWidth: 96, minHeight: 36)
            .background(Capsule().fill(AuthTheme.buttonFill))

        if let code {
            ShareLink(item: copy.shareMessage(code: code)) { label }
                .buttonStyle(AuthPressStyle())
        } else {
            label.opacity(0.5)
        }
    }

    // MARK: Follow us

    private var followUs: some View {
        VStack(spacing: 16) {
            Text(copy.followUs)
                .authText(.body)
                .foregroundColor(AuthTheme.heading)
            HStack(spacing: 12) {
                ForEach(SocialLink.all) { link in
                    Link(destination: link.url) {
                        link.icon
                            .foregroundColor(AuthTheme.link)
                            .frame(width: 20, height: 20)
                            .frame(width: 52, height: 52)
                            .background(Circle().fill(AuthTheme.pillFill))
                            .overlay(Circle().strokeBorder(AuthTheme.pillBorder, lineWidth: 1))
                    }
                    .accessibilityLabel(Text(link.name))
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    // MARK: Data

    private func loadProfile() {
        ServiceModel.shared.getRequest(endpoint: WebService.referralInfo) { result in
            guard case .success(let data) = result,
                  let info = try? JSONDecoder().decode(ReferralInfoResponse.self, from: data)
            else { return }
            DispatchQueue.main.async { code = info.referral_code }
        }
        ServiceModel.shared.getRequest(endpoint: WebService.profile) { result in
            guard case .success(let data) = result,
                  let profile = try? JSONDecoder().decode(UserProfileResponse.self, from: data)
            else { return }
            DispatchQueue.main.async {
                if let fullName = profile.fullName, !fullName.isEmpty { name = fullName }
                if code == nil { code = profile.referralCode }
            }
        }
    }
}

// MARK: - Social links

/// The accounts in "Follow us", in the design's order.
struct SocialLink: Identifiable {
    let id: String
    let name: String
    let url: URL
    let assetName: String?
    let systemName: String?

    @ViewBuilder
    var icon: some View {
        if let assetName {
            Image(assetName).renderingMode(.template).resizable().scaledToFit()
        } else {
            Image(systemName: systemName ?? "envelope")
                .font(.system(size: 17, weight: .regular))
        }
    }

    static let all: [SocialLink] = [
        SocialLink(id: "instagram", name: "Instagram",
                   url: URL(string: "https://www.instagram.com/saayrapp/")!,
                   assetName: "SocialInstagram", systemName: nil),
        SocialLink(id: "tiktok", name: "TikTok",
                   url: URL(string: "https://www.tiktok.com/@saayrapp")!,
                   assetName: "SocialTikTok", systemName: nil),
        SocialLink(id: "x", name: "X",
                   url: URL(string: "https://x.com/saayrapp")!,
                   assetName: "SocialX", systemName: nil),
        SocialLink(id: "linkedin", name: "LinkedIn",
                   url: URL(string: "https://www.linkedin.com/company/saayr")!,
                   assetName: "SocialLinkedIn", systemName: nil),
        SocialLink(id: "email", name: "Email",
                   url: URL(string: "mailto:salam@saayr.sa")!,
                   assetName: nil, systemName: "envelope"),
    ]
}

#Preview {
    SpotReservedView()
        .environmentObject(AuthManager())
        .environmentObject(LanguageManager())
}
