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

struct AuthPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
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
struct AuthTextField: View {
    let placeholder: String
    @Binding var text: String
    var hasError: Bool = false
    var focus: FocusState<Bool>.Binding
    var contentType: UITextContentType? = nil
    var autocapitalization: TextInputAutocapitalization = .words
    var submitLabel: SubmitLabel = .done
    var onSubmit: () -> Void = {}

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundColor(AuthTheme.placeholder))
            .authText(.body)
            .foregroundColor(AuthTheme.input)
            .tint(AuthTheme.input)
            .textContentType(contentType)
            .textInputAutocapitalization(autocapitalization)
            .autocorrectionDisabled()
            .submitLabel(submitLabel)
            .onSubmit(onSubmit)
            .focused(focus)
            .padding(.horizontal, 16)
            .authFieldChrome(AuthFieldState(isFocused: focus.wrappedValue, hasValue: !text.isEmpty, hasError: hasError))
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = true }
    }
}

/// Saudi mobile number: a fixed 🇸🇦 +966 prefix and nine digits that start
/// with 5, shown grouped as "51 234 5678". `digits` holds the bare digits.
/// Stays left-to-right in Arabic, as in the AR frames.
struct PhoneNumberField: View {
    @Binding var digits: String
    var hasError: Bool = false
    var focus: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Text("🇸🇦").font(.system(size: 16))
            Text("+966")
                .authText(.bodyBold)
                .foregroundColor(AuthTheme.input)
            TextField("", text: formatted, prompt: Text("5X XXX XXXX").foregroundColor(AuthTheme.placeholder))
                .authText(.body)
                .foregroundColor(AuthTheme.input)
                .tint(AuthTheme.input)
                .keyboardType(.numberPad)
                .textContentType(.telephoneNumber)
                .focused(focus)
        }
        .padding(.horizontal, 16)
        .authFieldChrome(AuthFieldState(isFocused: focus.wrappedValue, hasValue: !digits.isEmpty, hasError: hasError))
        .environment(\.layoutDirection, .leftToRight)
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = true }
    }

    private var formatted: Binding<String> {
        Binding(
            get: { Self.group(digits) },
            set: { digits = Self.normalise($0) }
        )
    }

    /// Keeps up to nine digits and drops anything before the leading 5, so
    /// pasting "+966 5…" or "05…" lands as the bare number.
    static func normalise(_ raw: String) -> String {
        var numbers = raw.westernDigits
        if numbers.hasPrefix("966") && numbers.count > 9 { numbers.removeFirst(3) }
        let fromFive = numbers.drop(while: { $0 != "5" })
        return String(fromFive.prefix(9))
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
            TextField("", text: Binding(
                get: { code },
                set: { code = String($0.westernDigits.prefix(Self.length)) }
            ))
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
