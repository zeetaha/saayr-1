//
//  SignUpWelcomeView.swift
//  SAAYR
//
//  "Sign Up – 04 Welcome". Only new accounts see it; a returning player who
//  signs up with a known number goes straight in.
//

import SwiftUI

struct SignUpWelcomeView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager
    @EnvironmentObject var router: AppRouter

    @State private var appeared = false
    private var copy: AuthCopy { AuthCopy(isEnglish: languageManager.currentLanguage == .english) }

    var body: some View {
        AuthScaffold(onBack: nil) {
            VStack(spacing: 12) {
                Text("🎉")
                    .font(.system(size: 44))
                    .frame(width: 48, height: 48)
                    .scaleEffect(appeared ? 1 : 0.4)
                    .rotationEffect(.degrees(appeared ? 0 : -20))
                    .accessibilityHidden(true)
                Text(copy.youreIn)
                    .authText(.h2Bold)
                    .foregroundColor(AuthTheme.heading)
                Text(copy.welcomeLine(authManager.tempFullName))
                    .authText(.body)
                    .foregroundColor(AuthTheme.prompt)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        } footer: {
            AuthPrimaryButton(title: copy.explorePlaces) {
                // "Places near you" live on the map.
                router.show(.map)
                authManager.finishWelcome()
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.1)) {
                appeared = true
            }
        }
    }
}

#Preview {
    SignUpWelcomeView()
        .environmentObject(AuthManager())
        .environmentObject(LanguageManager())
        .environmentObject(AppRouter())
}
