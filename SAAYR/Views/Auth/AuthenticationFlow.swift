import SwiftUI

struct AuthenticationFlow: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager

    /// Mirrored into local state rather than bound through a derived
    /// `Binding`: the flow re-renders on every loading tick, which would
    /// dismiss an alert bound that way.
    @State private var inviteFailure: String?
    @State private var showInviteFailure = false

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
        .alert(copy.inviteNotAppliedTitle, isPresented: $showInviteFailure) {
            Button(copy.ok, role: .cancel) {}
        } message: {
            Text(inviteFailure ?? "")
        }
        .onChange(of: authManager.inviteRedeemFailure) { message in
            guard let message else { return }
            inviteFailure = message
            showInviteFailure = true
            authManager.inviteRedeemFailure = nil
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
