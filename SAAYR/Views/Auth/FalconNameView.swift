//
//  FalconNameView.swift
//  SAAYR
//
//  Naming the falcon, between Name and Welcome. The new designs don't have
//  this step, but PvP, the map's king markers and the profile all read
//  `falcon_name` (PvP decodes it as a required string), so a new account
//  still needs one. Drawn with the same pieces as the Name screen so it sits
//  in the flow without looking borrowed.
//
//  There's no back button: the account already exists at this point.
//

import SwiftUI

struct FalconNameView: View {
    @EnvironmentObject var authManager: AuthManager
    @EnvironmentObject var languageManager: LanguageManager

    @FocusState private var nameFocused: Bool
    @State private var name = ""
    @State private var tooShort = false

    private static let maxLength = 20
    private var copy: AuthCopy { AuthCopy(isEnglish: languageManager.currentLanguage == .english) }

    var body: some View {
        AuthScaffold(onBack: nil) {
            VStack(alignment: .leading, spacing: 12) {
                AuthFieldLabel(text: copy.falconTitle)
                VStack(alignment: .leading, spacing: 8) {
                    AuthTextField(
                        placeholder: copy.falconPlaceholder,
                        text: Binding(
                            get: { name },
                            set: { name = String($0.filter { !$0.isWhitespace }.prefix(Self.maxLength)) }
                        ),
                        hasError: errorText != nil,
                        focus: $nameFocused,
                        autocapitalization: .never,
                        submitLabel: .continue,
                        onSubmit: submit
                    )
                    if let errorText {
                        AuthFieldError(text: errorText)
                    } else {
                        Text(copy.falconHint)
                            .authText(.caption)
                            .foregroundColor(AuthTheme.placeholder)
                    }
                }
            }
            .padding(.top, 16)
        } footer: {
            AuthPrimaryButton(
                title: copy.continueLabel,
                isEnabled: !name.isEmpty && errorText == nil,
                isLoading: authManager.isLoading,
                action: submit
            )
        }
        .onAppear {
            authManager.errorMessage = nil
            nameFocused = true
        }
        .onChange(of: name) { _ in
            tooShort = false
            authManager.errorMessage = nil
        }
    }

    private var errorText: String? {
        if tooShort { return copy.falconTooShort }
        return authManager.errorMessage
    }

    private func submit() {
        guard name.count >= 2 else {
            tooShort = true
            return
        }
        nameFocused = false
        authManager.tempPetName = name
        authManager.completeSetup()
    }
}

#Preview {
    FalconNameView()
        .environmentObject(AuthManager())
        .environmentObject(LanguageManager())
}
