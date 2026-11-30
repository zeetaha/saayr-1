import SwiftUI

struct AuthenticationFlow: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager

    private var copy: AuthCopy { AuthCopy(isEnglish: languageManager.currentLanguage == .english) }

    var body: some View {
        ZStack {
            switch authManager.authState {
            case .onboarding, .authenticated:
                AuthEntryView()
            case .phoneEntry, .forgotPasscode:
                PhoneEntryView()
            case .otpVerification, .resetOtp:
                VerifyPhoneView()
            case .waitlistInfo:
                WaitlistInfoView()
            case .profileSetup:
                NameEntryView()
            case .petName:
                FalconNameView()
            case .welcome:
                SignUpWelcomeView()
            case .pinFlow, .resetPasscode:
                PINFlowView()
            case .login:
                PINLoginView()
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.25), value: authManager.authState)
        .alert(copy.accountBlocked, isPresented: $authManager.isBlockedAlert) {
            Button(copy.ok, role: .cancel) { authManager.isBlockedAlert = false }
        } message: {
            Text(authManager.blockedMessage)
        }
    }
}

#Preview {
    AuthenticationFlow()
        .environmentObject(AuthManager())
        .environmentObject(LanguageManager())
        .environmentObject(AppRouter())
        .environmentObject(AppGate())
}
