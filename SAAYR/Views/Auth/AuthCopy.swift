//
//  AuthCopy.swift
//  SAAYR
//
//  Every string the splash, sign-up and log-in screens show, in both
//  languages, as written in the Figma EN and AR frames. The falcon-name step
//  isn't in the file, so its copy is carried over from the screen it
//  replaces.
//

import Foundation

struct AuthCopy {

    let isEnglish: Bool

    private func t(_ english: String, _ arabic: String) -> String {
        isEnglish ? english : arabic
    }

    // MARK: Entry

    var entryTitle: String     { t("Every outing can be a win!", "كل طلعة ممكن تصير مكسب!") }
    var entryBody: String      { t("Saayr turns your Riyadh outings into challenges and rewards. Every visit earns points, and the more you collect, the higher you level up.",
                                   "سيّر يحوّل طلعاتك في الرياض لتحديات ومكافآت. كل مكان تزوره يعطيك نقاط، وكل ما جمعت أكثر ارتفع مستواك.") }
    var joinSaayr: String      { t("Join Saayr", "انضم لسيّر") }
    var haveAccount: String    { t("Have an account?", "عندك حساب؟") }
    var logIn: String          { t("Log in", "سجّل دخولك") }
    /// Shows the language you'd switch *to*. The tatweels are in the Figma
    /// text; the swash style stretches them further.
    var otherLanguage: String  { t("عـــــربي", "English") }

    /// Markdown, so the two links can be tapped.
    func terms(termsURL: URL, privacyURL: URL) -> String {
        t("By joining, you agree to our [Terms of Use](\(termsURL.absoluteString)) and [Privacy Policy](\(privacyURL.absoluteString))",
          "بالانضمام، أنت توافق على [شروط الاستخدام](\(termsURL.absoluteString)) و[سياسة الخصوصية](\(privacyURL.absoluteString))")
    }

    // MARK: Phone number

    var signUpTitle: String    { t("Welcome to Saayr!", "هـلابك في سـيّر!") }
    var logInTitle: String     { t("Welcome back!", "هـلابك مرة ثانية!") }
    var enterPhone: String     { t("Enter your phone number", "أدخل رقم جوالك") }
    var haveInviteCode: String { t("Have an invite code?", "عندك رمز دعوة؟") }
    var invitePlaceholder: String { t("Invite code (optional)", "رمز الدعوة (اختياري)") }
    var continueLabel: String  { t("Continue", "تم") }

    var invalidPhone: String   { t("Invalid phone number. Please try again.", "رقم الجوال غير صحيح. تأكد منه لا هنت.") }
    var invalidInvite: String  { t("Check the code and try again.", "تأكد من الرمز وحاول مرة ثانية.") }
    var inviteForNewAccounts: String { t("Invite code is for new accounts only.", "رمز الدعوة للحسابات الجديدة بس.") }
    var ownInviteCode: String  { t("You can’t use your own invite code.", "ما تقدر تستخدم رمز دعوتك.") }
    var inviteAlreadyUsed: String { t("You’ve already used an invite code.", "سبق واستخدمت رمز دعوة.") }
    var inviteAfterCheckIn: String { t("Invite codes only work before your first check-in.", "رمز الدعوة يشتغل قبل أول تشيك-إن بس.") }

    var notRegistered: String  { t("No account found. Check the number or join Saayr.", "ما لقينا حساب بهذا الرقم. تأكد منه أو انضم لسيّر.") }

    // MARK: Verify

    var codeSent: String       { t("We’ve sent a code to your number", "أرسلنا رمز التحقق لرقمك") }
    func resendIn(_ countdown: String) -> String {
        t("Resend code in \(countdown)", "أرسله مرة ثانية بعد \(countdown)")
    }
    var resend: String         { t("Resend code", "أرسله مرة ثانية") }
    var incorrectCode: String  { t("Incorrect code. Please try again.", "رمز التحقق غير صحيح، تأكد منه لا هنت") }

    // MARK: Name

    var whatsYourName: String  { t("What’s your name?", "عرفنا عليك") }
    var namePlaceholder: String { t("Your name", "اسمك") }

    // MARK: Falcon (not in the file; copy from the previous screen)

    var falconTitle: String    { t("Name your companion", "سمِ رفيقك") }
    var falconPlaceholder: String { t("Falcon name", "اسم الصقر") }
    var falconHint: String     { t("Letters and numbers only, no spaces.", "حروف وأرقام فقط، بدون مسافات.") }
    var falconTooShort: String { t("Use at least 2 characters.", "استخدم حرفين على الأقل.") }
    var falconTaken: String    { t("That name is taken. Try another one.", "هذا الاسم مستخدم. جرّب اسمًا آخر.") }
    var falconInvalid: String  { t("Use only letters and numbers, no spaces or symbols.", "استخدم حروفًا وأرقامًا فقط، بدون مسافات أو رموز.") }

    // MARK: Welcome

    var youreIn: String        { t("You’re in!", "أسفرت وأنورت") }
    /// The line under "You’re in!": the first word of the name given at
    /// sign-up, or no name if there isn't one ("Welcome screen – Notes").
    func welcomeLine(_ name: String) -> String {
        let first = Self.firstName(name)
        return first.isEmpty
            ? t("Welcome to Saayr", "هلابك في سيّر")
            : t("Welcome to Saayr, \(first)", "هلابك في سيّر يا \(first)")
    }
    var explorePlaces: String  { t("Explore places near you", "سيّر على الأماكن القريبة منك") }

    // MARK: Waitlist (pre-launch)

    var yourName: String       { t("Your name", "عرفنا عليك") }
    var yourPhone: String      { t("Your phone number", "رقم جوالك") }

    func spotReservedTitle(_ name: String) -> String {
        let first = Self.firstName(name)
        return first.isEmpty
            ? t("You’re in 👋", "مكانك محفوظ 👋")
            : t("You’re in, \(first) 👋", "مكانك محفوظ يا \(first) 👋")
    }
    var spotReservedBody: String { t("You’re one of the first to try Saayr\nWe’ll text you when we launch.",
                                     "أنت من أوائل اللي بيجربون سيّر\nوبتوصلك رسالة على رقمك عند الإطلاق.") }
    var bringFriends: String   { t("Bring your friends along", "خل اللي حولك يسيّرون معك") }
    var inviteThem: String     { t("Invite them, earn points on their first visit.", "شاركهم الدعوة، وتكسب نقاط مع أول زيارة لهم.") }
    var share: String          { t("Share", "شارك") }
    var copied: String         { t("Copied", "تم النسخ") }
    var copyCode: String       { t("Copy invite code", "انسخ رمز الدعوة") }
    var followUs: String       { t("Follow us", "تابعنا على حساباتنا") }
    var logOut: String         { t("Log out", "تسجيل الخروج") }

    /// The share sheet text, from the Waitlist notes. Follows the app language.
    func shareMessage(code: String) -> String {
        t("Hey! Join me on Saayr💚\nExplore Riyadh, take on challenges, earn real rewards.\nSave your spot: saayr.app/i/\(code) or use my invite code: \(code)",
          "هلا والله! حياك معي في سيّر💚\nاستكشف الرياض، جرّب التحديات، واكسب مكافآت حقيقية.\nاحجز مكانك: saayr.app/i/\(code) أو استخدم رمز دعوتي: \(code)")
    }

    var ok: String             { t("OK", "تمام") }

    // MARK: Generic

    /// The first word of a full name, for greetings.
    static func firstName(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
    }

    var somethingWentWrong: String { t("Something went wrong. Please try again.", "صار خطأ. حاول مرة ثانية.") }
    var tooManyAttempts: String { t("Too many attempts. Please try again later.", "محاولات كثيرة. حاول بعد شوي.") }
    var accountBlocked: String { t("Account Blocked", "الحساب موقوف") }
}
