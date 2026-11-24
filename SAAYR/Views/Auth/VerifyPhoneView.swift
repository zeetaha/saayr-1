//
//  VerifyPhoneView.swift
//  SAAYR
//
//  "02 Verify Phone" for both sign up and log in: six boxes, a resend
//  countdown, and Continue once all six digits are in.
//

import SwiftUI
import Combine

struct VerifyPhoneView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager

    @FocusState private var codeFocused: Bool
    @State private var code = ""
    @State private var now = Date()

    private static let resendAfter: TimeInterval = 60
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var copy: AuthCopy { AuthCopy(isEnglish: languageManager.currentLanguage == .english) }

    var body: some View {
        AuthScaffold(onBack: { authManager.returnToPhoneEntry() }) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(copy.codeSent)
                        .authText(.title2Medium)
                        .foregroundColor(AuthTheme.label)
                    // Isolated left-to-right so "+966" keeps its place in Arabic.
                    Text("\u{2066}+966 \(PhoneNumberField.group(authManager.phoneNumber))\u{2069}")
                        .authText(.caption)
                        .foregroundColor(AuthTheme.label)
                }

                OTPCodeField(code: $code, hasError: errorText != nil, focus: $codeFocused)

                if let errorText {
                    AuthFieldError(text: errorText)
                }

                resendLine

                if let otp = authManager.otp {
                    // Shown whenever send-otp returns the code in its body
                    // (staging does, instead of texting it), as the previous
                    // verify screen did. Tap to fill the boxes.
                    Button {
                        code = otp
                    } label: {
                        Text("OTP: \(otp)")
                            .authText(.bodyBold)
                            .foregroundColor(AuthTheme.link)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 8)
                }
            }
            .animation(.easeOut(duration: 0.2), value: errorText)
        } footer: {
            AuthPrimaryButton(
                title: copy.continueLabel,
                isEnabled: code.count == OTPCodeField.length && errorText == nil,
                isLoading: authManager.isLoading,
                action: submit
            )
        }
        .onAppear {
            codeFocused = true
            now = Date()
        }
        .onReceive(ticker) { now = $0 }
        .onChange(of: code) { _ in
            authManager.codeError = nil
            authManager.errorMessage = nil
        }
        .onChange(of: authManager.codeSentAt) { _ in
            code = ""
            now = Date()
        }
    }

    // MARK: Resend

    private var secondsLeft: Int {
        max(0, Int(ceil(Self.resendAfter - now.timeIntervalSince(authManager.codeSentAt))))
    }

    @ViewBuilder
    private var resendLine: some View {
        if secondsLeft > 0 {
            Text(copy.resendIn(String(format: "%d:%02d", secondsLeft / 60, secondsLeft % 60)))
                .authText(.captionBold)
                .foregroundColor(AuthTheme.link)
                .monospacedDigit()
        } else {
            Button {
                authManager.resendCode()
            } label: {
                Text(copy.resend)
                    .authText(.captionBold)
                    .foregroundColor(AuthTheme.link)
            }
            .buttonStyle(.plain)
            .disabled(authManager.isLoading)
        }
    }

    // MARK: Submit

    private var errorText: String? {
        switch authManager.codeError {
        case .incorrect: return copy.incorrectCode
        case .message(let text): return text
        case nil:
            // The old passcode-reset path reports through `errorMessage`.
            return authManager.authState == .resetOtp ? authManager.errorMessage : nil
        }
    }

    private func submit() {
        guard code.count == OTPCodeField.length else { return }
        if authManager.authState == .resetOtp {
            // The old passcode-reset path; nothing links to it any more.
            authManager.verifyOTP(otp: code) { _ in }
        } else {
            authManager.verifyCode(code)
        }
    }
}

#Preview {
    VerifyPhoneView()
        .environmentObject(AuthManager())
        .environmentObject(LanguageManager())
}
