//
//  AuthComponents.swift
//  SAAYR
//
//  The pieces every sign-up / log-in screen is built from: the patterned
//  background, the screen scaffold (back chevron, content, button pinned
//  above the keyboard), the primary button and the three kinds of field.
//

import SwiftUI

// MARK: - Background pattern

/// The faint Sadu motif behind the form screens ("Pattern BG" in the file):
/// one kite shape tiled in rows, drawn at 2% so it reads as texture.
struct AuthPatternBackground: View {
    private static let stepX: CGFloat = 55.27
    private static let stepY: CGFloat = 84.7733
    private static let origin = CGPoint(x: -28.99, y: -2)

    var body: some View {
        Canvas { context, size in
            var y = Self.origin.y
            while y < size.height {
                var x = Self.origin.x
                while x < size.width {
                    context.fill(
                        Self.motif.applying(CGAffineTransform(translationX: x, y: y)),
                        with: .color(AuthTheme.pattern)
                    )
                    x += Self.stepX
                }
                y += Self.stepY
            }
        }
        .opacity(0.02)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static let motif: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 0.0, y: 28.404))
        path.addCurve(to: CGPoint(x: 19.998, y: 51.08), control1: CGPoint(x: 0.0, y: 29.834), control2: CGPoint(x: 11.807, y: 42.961))
        path.addCurve(to: CGPoint(x: 8.191, y: 64.922), control1: CGPoint(x: 13.731, y: 57.523), control2: CGPoint(x: 8.191, y: 63.731))
        path.addCurve(to: CGPoint(x: 35.659, y: 94.041), control1: CGPoint(x: 8.191, y: 67.548), control2: CGPoint(x: 33.735, y: 94.041))
        path.addCurve(to: CGPoint(x: 63.127, y: 64.922), control1: CGPoint(x: 37.346, y: 94.041), control2: CGPoint(x: 63.127, y: 67.308))
        path.addCurve(to: CGPoint(x: 43.365, y: 42.245), control1: CGPoint(x: 63.127, y: 63.491), control2: CGPoint(x: 51.319, y: 50.124))
        path.addCurve(to: CGPoint(x: 54.93, y: 28.404), control1: CGPoint(x: 49.39, y: 35.802), control2: CGPoint(x: 54.93, y: 29.594))
        path.addCurve(to: CGPoint(x: 27.942, y: 0.0), control1: CGPoint(x: 54.93, y: 26.258), control2: CGPoint(x: 30.593, y: 0.0))
        path.addCurve(to: CGPoint(x: -0.011, y: 28.404), control1: CGPoint(x: 25.048, y: 0.0), control2: CGPoint(x: -0.011, y: 26.018))
        path.closeSubpath()
        return path
    }()
}

// MARK: - Scaffold

/// Back chevron at the top, scrolling content, and a footer (the primary
/// button) that stays pinned above the keyboard as it does in the "Typing"
/// frames.
struct AuthScaffold<Content: View, Footer: View>: View {
    var onBack: (() -> Void)?
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let onBack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(AuthTheme.heading)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle().inset(by: -10))
                    }
                    .accessibilityLabel(Text("Back"))
                }
                Spacer()
            }
            .frame(height: 24)
            .padding(.top, AuthTheme.topBarInset)
            .padding(.horizontal, AuthTheme.gutter)

            ScrollView(showsIndicators: false) {
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, AuthTheme.contentInset)
                    .padding(.horizontal, AuthTheme.gutter)
                    .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            // Only scrolls when the content is taller than the screen (the
            // keyboard is up, or very large text). Otherwise a short screen
            // like Spot Reserved could be dragged about with nothing there.
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom) {
            footer()
                .padding(.horizontal, AuthTheme.gutter)
                .padding(.top, 8)
                .padding(.bottom, AuthTheme.footerInset)
        }
        .background(
            ZStack {
                AuthTheme.screen
                AuthPatternBackground()
            }
            .ignoresSafeArea()
        )
    }
}

// MARK: - Button

struct AuthPrimaryButton: View {
    let title: String
    var isEnabled: Bool = true
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                if isLoading {
                    ProgressView().tint(AuthTheme.buttonLabel)
                } else {
                    Text(title).authText(.bodyBold)
                }
            }
            .frame(maxWidth: .infinity, minHeight: AuthTheme.buttonHeight)
            .foregroundColor(isEnabled ? AuthTheme.buttonLabel : AuthTheme.buttonLabelOff)
            .background(Capsule().fill(isEnabled ? AuthTheme.buttonFill : AuthTheme.buttonFillOff))
            .contentShape(Capsule())
        }
        .buttonStyle(AuthPressStyle())
        .disabled(!isEnabled || isLoading)
        .animation(.easeOut(duration: 0.15), value: isEnabled)
    }
}

/// "Button / Tertiary / Large": a full-width label with no fill, such as
/// Spot Reserved's Log out.
struct AuthTertiaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .authText(.bodyBold)
                .foregroundColor(AuthTheme.prompt)
                .frame(maxWidth: .infinity, minHeight: AuthTheme.buttonHeight)
                .contentShape(Capsule())
        }
        .buttonStyle(AuthPressStyle())
    }
}

struct AuthPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Top bar buttons

/// "Theme & Language Button" (language variant): the language to switch to,
/// then a globe. The label and globe follow the app's direction, so the
/// globe sits right of "عـــــربي" in English and left of "English" in Arabic.
struct AuthLanguageButton: View {
    let isEnglish: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text(AuthCopy(isEnglish: isEnglish).otherLanguage)
                    .authText(.captionSwash)
                    .lineLimit(1)
                Image("IconGlobe")
                    .renderingMode(.template)
                    .resizable()
                    .frame(width: 16, height: 16)
            }
            .foregroundColor(AuthTheme.pillLabel)
            .padding(.horizontal, 8)
            .frame(minWidth: 88, minHeight: 36)
            .background(Capsule().fill(AuthTheme.pillFill))
            .overlay(Capsule().strokeBorder(AuthTheme.pillBorder, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(AuthPressStyle())
        .accessibilityLabel(Text(isEnglish ? "Switch to Arabic" : "التبديل إلى الإنجليزية"))
    }
}

/// "Theme & Language Button" (theme variant): a moon in light mode, a sun in
/// dark. Stores the choice in `AuthAppearance`.
struct AuthThemeButton: View {
    let isEnglish: Bool
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(AuthAppearance.storageKey) private var appearance = AuthAppearance.system

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        Button {
            appearance = isDark ? .light : .dark
        } label: {
            Image(isDark ? "IconSun" : "IconMoon")
                .renderingMode(.template)
                .resizable()
                .frame(width: 16, height: 16)
                .foregroundColor(AuthTheme.pillLabel)
                .frame(width: 36, height: 36)
                .background(Circle().fill(AuthTheme.pillFill))
                .overlay(Circle().strokeBorder(AuthTheme.pillBorder, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(AuthPressStyle())
        .accessibilityLabel(Text(label))
    }

    private var label: String {
        switch (isEnglish, isDark) {
        case (true, false): return "Switch to dark mode"
        case (true, true): return "Switch to light mode"
        case (false, false): return "التبديل إلى الوضع الداكن"
        case (false, true): return "التبديل إلى الوضع الفاتح"
        }
    }
}

// MARK: - Fields

enum AuthFieldState {
    case idle, active, error

    var border: Color {
        switch self {
        case .idle: return AuthTheme.fieldBorder
        case .active: return AuthTheme.fieldActive
        case .error: return AuthTheme.error
        }
    }

    init(isFocused: Bool, hasValue: Bool, hasError: Bool) {
        if hasError { self = .error }
        else if isFocused || hasValue { self = .active }
        else { self = .idle }
    }
}

extension View {
    /// The 52pt rounded box every input sits in.
    func authFieldChrome(_ state: AuthFieldState, height: CGFloat = AuthTheme.fieldHeight) -> some View {
        self
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: AuthTheme.fieldRadius, style: .continuous)
                    .fill(AuthTheme.fieldFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AuthTheme.fieldRadius, style: .continuous)
                    .strokeBorder(state.border, lineWidth: 1)
            )
            .animation(.easeOut(duration: 0.15), value: state)
    }
}

/// A field label ("Enter your phone number", "What's your name?").
struct AuthFieldLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .authText(.title2Medium)
            .foregroundColor(AuthTheme.label)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The red line under a field.
struct AuthFieldError: View {
    let text: String
    var body: some View {
        Text(text)
            .authText(.caption)
            .foregroundColor(AuthTheme.error)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

/// Plain text input in the field box.
///
/// The placeholder is drawn here rather than by the text field: UIKit lines
/// an empty field's placeholder up with the keyboard's language, and these
/// screens want it on the app language's side whatever the keyboard.
struct AuthTextField: View {
    let placeholder: String
    @Binding var text: String
    var hasError: Bool = false
    var focus: FocusState<Bool>.Binding
    var contentType: UITextContentType? = nil
    var autocapitalization: TextInputAutocapitalization = .words
    var submitLabel: SubmitLabel = .done
    /// Cleans what's typed or pasted (allowed characters, length). The
    /// cleaned text is written back to the field, so it never shows a
    /// character that was refused.
    var sanitize: ((String) -> String)? = nil
    var onSubmit: () -> Void = {}

    var body: some View {
        ZStack(alignment: .leading) {
            if text.isEmpty {
                Text(placeholder)
                    .authText(.body)
                    .foregroundColor(AuthTheme.placeholder)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            TextField("", text: $text)
                .authText(.body)
                .foregroundColor(AuthTheme.input)
                .tint(AuthTheme.input)
                .textContentType(contentType)
                .textInputAutocapitalization(autocapitalization)
                .autocorrectionDisabled()
                .submitLabel(submitLabel)
                .onSubmit(onSubmit)
                .focused(focus)
                .accessibilityLabel(Text(placeholder))
        }
        .padding(.horizontal, 16)
        .authFieldChrome(AuthFieldState(isFocused: focus.wrappedValue, hasValue: !text.isEmpty, hasError: hasError))
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = true }
        .onChange(of: text) { newValue in
            guard let sanitize else { return }
            let cleaned = sanitize(newValue)
            if cleaned != newValue { text = cleaned }
        }
    }
}

/// Saudi mobile number: a fixed 🇸🇦 +966 prefix and nine digits, shown
/// grouped as "51 234 5678". `digits` holds the bare digits. Stays
/// left-to-right in Arabic, as in the AR frames.
///
/// The field edits its own text and writes the cleaned, grouped version
/// back, so a tenth digit (or a letter) never appears in it.
struct PhoneNumberField: View {
    @Binding var digits: String
    var hasError: Bool = false
    var focus: FocusState<Bool>.Binding

    @State private var text = ""

    static let length = 9

    var body: some View {
        HStack(spacing: 8) {
            Text("🇸🇦").font(.system(size: 16))
            Text("+966")
                .authText(.bodyBold)
                .foregroundColor(AuthTheme.input)
            ZStack(alignment: .leading) {
                // Drawn here for the same reason as `AuthTextField`'s: always
                // on the left, whatever language the keyboard was last in.
                if text.isEmpty {
                    Text("5X XXX XXXX")
                        .authText(.body)
                        .foregroundColor(AuthTheme.placeholder)
                        .lineLimit(1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                TextField("", text: $text)
                    .authText(.body)
                    .foregroundColor(AuthTheme.input)
                    .tint(AuthTheme.input)
                    .keyboardType(.numberPad)
                    .textContentType(.telephoneNumber)
                    .focused(focus)
                    .accessibilityLabel(Text("+966"))
            }
        }
        .padding(.horizontal, 16)
        .authFieldChrome(AuthFieldState(isFocused: focus.wrappedValue, hasValue: !digits.isEmpty, hasError: hasError))
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = true }
        .onAppear { text = Self.group(digits) }
        .onChange(of: text) { newValue in
            let cleaned = Self.normalise(newValue)
            if cleaned != digits { digits = cleaned }
            let shown = Self.group(cleaned)
            if shown != newValue { text = shown }
        }
        .onChange(of: digits) { newValue in
            // Set from outside (carried over from Log in, or cleared).
            if Self.normalise(text) != newValue { text = Self.group(newValue) }
        }
    }

    /// Keeps at most nine digits. A pasted "+966 5…", "966 5…" or "05…"
    /// lands as the bare number; anything else is kept as typed, so a number
    /// that doesn't start with 5 shows its error straight away.
    static func normalise(_ raw: String) -> String {
        var numbers = raw.westernDigits
        if numbers.hasPrefix("966") && numbers.count > length { numbers.removeFirst(3) }
        while numbers.hasPrefix("0") { numbers.removeFirst() }
        return String(numbers.prefix(length))
    }

    /// "512345678" → "51 234 5678"
    static func group(_ digits: String) -> String {
        var parts: [String] = []
        var rest = Substring(digits)
        for size in [2, 3, 4] where !rest.isEmpty {
            parts.append(String(rest.prefix(size)))
            rest = rest.dropFirst(size)
        }
        return parts.joined(separator: " ")
    }
}

extension String {
    /// Western digits, whatever numeral system they were typed in (an Arabic
    /// keyboard produces ٠–٩).
    var westernDigits: String {
        String(compactMap { $0.wholeNumberValue.map { Character(String($0)) } })
    }
}

// MARK: - One-time code

/// Six boxes over a hidden text field, so the code can be typed, pasted or
/// filled from Messages. Left-to-right in both languages.
struct OTPCodeField: View {
    @Binding var code: String
    var hasError: Bool = false
    var focus: FocusState<Bool>.Binding
    static let length = 6

    var body: some View {
        ZStack {
            TextField("", text: $code)
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            .focused(focus)
            .foregroundColor(.clear)
            .tint(.clear)
            .frame(width: 1, height: 1)
            .opacity(0.02)
            .accessibilityLabel(Text("Verification code"))

            HStack(spacing: 0) {
                ForEach(0..<Self.length, id: \.self) { index in
                    if index > 0 { Spacer(minLength: 4) }
                    box(at: index)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = true }
        }
        .environment(\.layoutDirection, .leftToRight)
        .onChange(of: code) { newValue in
            // Written back so the hidden field never holds a seventh digit
            // that a later backspace would quietly delete.
            let cleaned = String(newValue.westernDigits.prefix(Self.length))
            if cleaned != newValue { code = cleaned }
        }
    }

    private func box(at index: Int) -> some View {
        let digits = Array(code)
        let digit = index < digits.count ? String(digits[index]) : ""
        let isCurrent = focus.wrappedValue && index == min(digits.count, Self.length - 1) && digit.isEmpty
        let state: AuthFieldState = hasError ? .error : ((!digit.isEmpty || isCurrent) ? .active : .idle)

        return ZStack {
            Text(digit)
                .authText(.titleMedium)
                .foregroundColor(AuthTheme.input)
            if isCurrent {
                BlinkingCaret()
            }
        }
        .frame(width: 52)
        .authFieldChrome(state)
    }
}

private struct BlinkingCaret: View {
    @State private var visible = true

    var body: some View {
        Rectangle()
            .fill(AuthTheme.input)
            .frame(width: 1.5, height: 22)
            .opacity(visible ? 1 : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true)) {
                    visible = false
                }
            }
    }
}
