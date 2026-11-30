//
//  NameEntryView.swift
//  SAAYR
//
//  "Sign Up – 03 Name". Continue creates the account.
//

import SwiftUI

struct NameEntryView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager

    @FocusState private var nameFocused: Bool
    @State private var name = ""

    private var copy: AuthCopy { AuthCopy(isEnglish: languageManager.currentLanguage == .english) }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        AuthScaffold(onBack: { authManager.returnToPhoneEntry() }) {
            VStack(alignment: .leading, spacing: 12) {
                AuthFieldLabel(text: copy.whatsYourName)
                VStack(alignment: .leading, spacing: 8) {
                    AuthTextField(
                        placeholder: copy.namePlaceholder,
                        text: $name,
                        hasError: authManager.nameError != nil,
                        focus: $nameFocused,
                        contentType: .name,
                        submitLabel: .continue,
                        sanitize: { String($0.prefix(AuthManager.nameLengths.upperBound)) },
                        onSubmit: submit
                    )
                    if let error = authManager.nameError {
                        AuthFieldError(text: error)
                    }
                }
            }
            .padding(.top, 16)
        } footer: {
            AuthPrimaryButton(
                title: copy.continueLabel,
                isEnabled: AuthManager.isValidName(trimmed),
                isLoading: authManager.isLoading,
                action: submit
            )
        }
        .onAppear {
            name = authManager.tempFullName
            nameFocused = true
        }
        .onChange(of: name) { _ in authManager.nameError = nil }
    }

    private func submit() {
        guard AuthManager.isValidName(trimmed) else { return }
        nameFocused = false
        authManager.submitName(trimmed)
    }
}

#Preview {
    NameEntryView()
        .environmentObject(AuthManager())
        .environmentObject(LanguageManager())
}
