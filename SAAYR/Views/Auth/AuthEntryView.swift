//
//  AuthEntryView.swift
//  SAAYR
//
//  Where a signed-out player lands after the splash: Join Saayr or Log in,
//  the language switch, and the terms line.
//
//  Onboarding isn't designed yet; its last screen ("Onboarding – 03 Choice")
//  is a wireframe with exactly these controls in these positions. This
//  screen fills that slot using the finished design of the same layout from
//  the Waitlist flow ("Waitlist – 01 Join"), and gets replaced when the
//  onboarding design lands.
//
//  Pre-launch (Waitlist – 01 Join) the top bar has the language and theme
//  buttons. After launch it has the language button only, in the same spot;
//  the screens still go dark with the system (see `AuthAppearance`).
//

import SwiftUI

struct AuthEntryView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager
    /// Pre-launch, Join and Log in lead into the waitlist instead.
    @EnvironmentObject var appGate: AppGate
    @State private var legalPage: WebPage?

    private var isEnglish: Bool { languageManager.currentLanguage == .english }
    private var copy: AuthCopy { AuthCopy(isEnglish: isEnglish) }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            .frame(height: 36)
            .padding(.top, 25)
            .padding(.horizontal, AuthTheme.gutter)

            Image("JoinIllustration")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 298, maxHeight: 300)
                .padding(.top, 32)
                .accessibilityHidden(true)

            Spacer(minLength: 24)

            content
                .padding(.horizontal, AuthTheme.gutter)
        }
        .background(background)
        .sheet(item: $legalPage) { page in
            SafariView(url: page.url).ignoresSafeArea()
        }
    }

    // MARK: Pieces

    private var background: some View {
        ZStack {
            AuthTheme.screen
            Image(isEnglish ? "JoinMapEN" : "JoinMapAR")
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .clipped()
                .accessibilityHidden(true)
            LinearGradient(
                colors: [AuthTheme.screen.opacity(0), AuthTheme.screen],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var topBar: some View {
        if appGate.isLocked {
            // Language on the left and theme on the right in both languages:
            // the AR Join frames don't mirror this bar.
            HStack {
                languageButton
                    .environment(\.layoutDirection, isEnglish ? .leftToRight : .rightToLeft)
                Spacer()
                AuthThemeButton(isEnglish: isEnglish)
            }
            .environment(\.layoutDirection, .leftToRight)
        } else {
            HStack {
                languageButton
                Spacer()
            }
        }
    }

    private var languageButton: some View {
        AuthLanguageButton(isEnglish: isEnglish) {
            languageManager.toggleLanguage()
        }
    }

    private var content: some View {
        VStack(spacing: 36) {
            VStack(spacing: 16) {
                Text(copy.entryTitle)
                    .authText(.titleBold)
                    .foregroundColor(AuthTheme.heading)
                Text(copy.entryBody)
                    .authText(.body)
                    .foregroundColor(AuthTheme.muted)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 16) {
                AuthPrimaryButton(title: copy.joinSaayr) {
                    authManager.startSignUp(waitlist: appGate.isLocked)
                }

                HStack(spacing: 6) {
                    Text(copy.haveAccount)
                        .authText(.body)
                        .foregroundColor(AuthTheme.prompt)
                    Button(copy.logIn) {
                        authManager.startLogIn(waitlist: appGate.isLocked)
                    }
                    .authText(.bodyBold)
                    .foregroundColor(AuthTheme.promptAction)
                }
            }

            Text(termsText)
                .authText(.caption2)
                .foregroundColor(AuthTheme.muted)
                .multilineTextAlignment(.center)
                .tint(AuthTheme.muted)
                .environment(\.openURL, OpenURLAction { url in
                    legalPage = WebPage(url: url)
                    return .handled
                })
        }
    }

    private var termsText: AttributedString {
        let markdown = copy.terms(termsURL: LegalPage.terms, privacyURL: LegalPage.privacy)
        var text = (try? AttributedString(markdown: markdown)) ?? AttributedString(markdown)
        for run in text.runs where run.link != nil {
            text[run.range].underlineStyle = .single
        }
        return text
    }
}

#Preview {
    AuthEntryView()
        .environmentObject(AuthManager())
        .environmentObject(LanguageManager())
        .environmentObject(AppGate())
}
