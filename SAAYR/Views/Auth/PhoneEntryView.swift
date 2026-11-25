//
//  PhoneEntryView.swift
//  SAAYR
//
//  "Sign Up – 01 Phone Number" and "Log in – 01 Phone Number". The two are
//  the same screen apart from the title, the invite code (sign up only) and
//  Log in's "Not Registered" state, whose button turns into Join Saayr and
//  carries the number over to sign up.
//

import SwiftUI

struct PhoneEntryView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager

    @FocusState private var phoneFocused: Bool
    @FocusState private var inviteFocused: Bool
    @State private var showsInviteField = false

    private var copy: AuthCopy { AuthCopy(isEnglish: languageManager.currentLanguage == .english) }
    private var isSignUp: Bool { authManager.intent == .signUp }
    private var isNotRegistered: Bool { authManager.phoneError == .notRegistered }

    var body: some View {
        AuthScaffold(onBack: { authManager.returnToEntry() }) {
            VStack(alignment: .leading, spacing: 32) {
                // The waitlist log in has no title, just the number.
                if authManager.flow == .launch {
                    Text(isSignUp ? copy.signUpTitle : copy.logInTitle)
                        .authText(.titleBold)
                        .foregroundColor(AuthTheme.brand)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }

                VStack(alignment: .leading, spacing: 16) {
                    phoneSection
                    if isSignUp {
                        InviteCodeSection(
                            showsField: $showsInviteField,
                            focus: $inviteFocused,
                            onSubmit: primaryAction
                        )
                    }
                }
            }
            .animation(.easeOut(duration: 0.2), value: authManager.phoneError)
            .animation(.easeOut(duration: 0.2), value: authManager.inviteError)
            .animation(.easeOut(duration: 0.2), value: showsInviteField)
        } footer: {
            AuthPrimaryButton(
                title: isNotRegistered ? copy.joinSaayr : copy.continueLabel,
                isEnabled: canContinue,
                isLoading: authManager.isLoading,
                action: primaryAction
            )
        }
        .onAppear {
            showsInviteField = !authManager.inviteCode.isEmpty
            if authManager.phoneNumber.isEmpty { phoneFocused = true }
        }
        .onChange(of: phoneFocused) { focused in
            // A half-typed number is flagged once the player moves on.
            if !focused, !authManager.phoneNumber.isEmpty,
               !AuthManager.isValidPhone(authManager.phoneNumber), authManager.phoneError == nil {
                authManager.phoneError = .invalidNumber
            }
        }
        .onChange(of: inviteFocused) { focused in
            let code = authManager.inviteCode
            if !focused, !code.isEmpty, !AuthManager.isPlausibleInviteCode(code), authManager.inviteError == nil {
                authManager.inviteError = .invalidCode
            }
        }
    }

    // MARK: Phone

    private var phoneSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuthFieldLabel(text: copy.enterPhone)
            VStack(alignment: .leading, spacing: 8) {
                PhoneNumberField(
                    digits: Binding(
                        get: { authManager.phoneNumber },
                        set: { newValue in
                            guard newValue != authManager.phoneNumber else { return }
                            authManager.phoneNumber = newValue
                            authManager.phoneError = nil
                            // The held-back session belonged to the old number.
                            if authManager.inviteError == .existingAccount { authManager.inviteError = nil }
                        }
                    ),
                    hasError: authManager.phoneError != nil,
                    focus: $phoneFocused
                )
                if let error = phoneErrorText {
                    AuthFieldError(text: error)
                }
            }
        }
    }

    private var phoneErrorText: String? {
        switch authManager.phoneError {
        case .invalidNumber: return copy.invalidPhone
        case .notRegistered: return copy.notRegistered
        case .message(let text): return text
        case nil: return nil
        }
    }

    // MARK: Action

    private var canContinue: Bool {
        if isNotRegistered { return true }
        return AuthManager.isValidPhone(authManager.phoneNumber)
            && authManager.phoneError == nil
            && authManager.inviteError == nil
    }

    private func primaryAction() {
        if isNotRegistered {
            authManager.switchToSignUp()
            return
        }
        phoneFocused = false
        inviteFocused = false
        if authManager.authState == .forgotPasscode {
            // The old passcode-reset path; nothing links to it any more.
            authManager.sendOTP()
        } else {
            authManager.submitPhone()
        }
    }
}

#Preview {
    PhoneEntryView()
        .environmentObject(AuthManager())
        .environmentObject(LanguageManager())
}

// MARK: - Invite code

/// "Have an invite code?" and the field it reveals. Shared by Sign Up and the
/// waitlist form.
struct InviteCodeSection: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager
    @Binding var showsField: Bool
    var focus: FocusState<Bool>.Binding
    var onSubmit: () -> Void

    private var copy: AuthCopy { AuthCopy(isEnglish: languageManager.currentLanguage == .english) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button {
                showsField = true
                focus.wrappedValue = true
            } label: {
                Text(copy.haveInviteCode)
                    .authText(.captionBold)
                    .foregroundColor(AuthTheme.link)
            }
            .buttonStyle(.plain)

            if showsField {
                VStack(alignment: .leading, spacing: 8) {
                    AuthTextField(
                        placeholder: copy.invitePlaceholder,
                        text: Binding(
                            get: { authManager.inviteCode },
                            set: { newValue in
                                let cleaned = String(
                                    newValue.uppercased()
                                        .filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
                                        .prefix(AuthManager.inviteCodeLength)
                                )
                                guard cleaned != authManager.inviteCode else { return }
                                authManager.inviteCode = cleaned
                                authManager.inviteError = nil
                            }
                        ),
                        hasError: authManager.inviteError != nil,
                        focus: focus,
                        autocapitalization: .characters,
                        submitLabel: .continue,
                        onSubmit: onSubmit
                    )
                    if let error = errorText {
                        AuthFieldError(text: error)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var errorText: String? {
        switch authManager.inviteError {
        case .invalidCode, .rejected(.notFound): return copy.invalidInvite
        case .existingAccount: return copy.inviteForNewAccounts
        case .rejected(.ownCode): return copy.ownInviteCode
        case .rejected(.alreadyUsed): return copy.inviteAlreadyUsed
        case .rejected(.afterFirstCheckIn): return copy.inviteAfterCheckIn
        case .rejected(.other(let detail)): return detail
        case nil: return nil
        }
    }
}
