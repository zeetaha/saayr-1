//
//  WaitlistInfoView.swift
//  SAAYR
//
//  "Waitlist – 02 User Info": pre-launch sign-up takes the name, number and
//  optional invite code on one screen, then the code, then the account is
//  created and the player lands on Spot Reserved.
//

import SwiftUI

struct WaitlistInfoView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager

    @FocusState private var nameFocused: Bool
    @FocusState private var phoneFocused: Bool
    @FocusState private var inviteFocused: Bool
    @State private var name = ""
    @State private var showsInviteField = false

    private var copy: AuthCopy { AuthCopy(isEnglish: languageManager.currentLanguage == .english) }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        AuthScaffold(onBack: { authManager.returnToEntry() }) {
            VStack(alignment: .leading, spacing: 16) {
                // Name
                VStack(alignment: .leading, spacing: 12) {
                    AuthFieldLabel(text: copy.yourName)
                    VStack(alignment: .leading, spacing: 8) {
                        AuthTextField(
                            placeholder: copy.namePlaceholder,
                            text: $name,
                            hasError: authManager.nameError != nil,
                            focus: $nameFocused,
                            contentType: .name,
                            submitLabel: .next,
                            sanitize: { String($0.prefix(AuthManager.nameLengths.upperBound)) },
                            onSubmit: { phoneFocused = true }
                        )
                        if let error = authManager.nameError {
                            AuthFieldError(text: error)
                        }
                    }
                }

                // Phone
                VStack(alignment: .leading, spacing: 12) {
                    AuthFieldLabel(text: copy.yourPhone)
                    VStack(alignment: .leading, spacing: 8) {
                        PhoneNumberField(
                            digits: Binding(
                                get: { authManager.phoneNumber },
                                set: { newValue in
                                    guard newValue != authManager.phoneNumber else { return }
                                    authManager.phoneNumber = newValue
                                    authManager.phoneError = AuthManager.phoneFormatError(newValue)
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

                InviteCodeSection(
                    showsField: $showsInviteField,
                    focus: $inviteFocused,
                    onSubmit: submit
                )
            }
            .padding(.top, 16)
            .animation(.easeOut(duration: 0.2), value: authManager.phoneError)
            .animation(.easeOut(duration: 0.2), value: authManager.inviteError)
            .animation(.easeOut(duration: 0.2), value: showsInviteField)
        } footer: {
            AuthPrimaryButton(
                title: copy.continueLabel,
                isEnabled: canContinue,
                isLoading: authManager.isLoading,
                action: submit
            )
        }
        .onAppear {
            name = authManager.tempFullName
            showsInviteField = !authManager.inviteCode.isEmpty
            // Arriving from Log in's "Join Saayr", the number is already in.
            if name.isEmpty { nameFocused = true }
        }
        .onChange(of: name) { _ in authManager.nameError = nil }
        .onChange(of: phoneFocused) { focused in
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

    private var phoneErrorText: String? {
        switch authManager.phoneError {
        case .invalidNumber: return copy.invalidPhone
        case .notRegistered: return copy.notRegistered
        case .message(let text): return text
        case nil: return nil
        }
    }

    private var canContinue: Bool {
        AuthManager.isValidName(trimmedName)
            && AuthManager.isValidPhone(authManager.phoneNumber)
            && authManager.phoneError == nil
            && authManager.inviteError == nil
            && authManager.nameError == nil
    }

    private func submit() {
        guard canContinue else { return }
        nameFocused = false
        phoneFocused = false
        inviteFocused = false
        authManager.submitWaitlistInfo(name: trimmedName)
    }
}

#Preview {
    WaitlistInfoView()
        .environmentObject(AuthManager())
        .environmentObject(LanguageManager())
}
