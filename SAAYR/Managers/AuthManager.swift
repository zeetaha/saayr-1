import Foundation
import SwiftUI
import Combine
import Alamofire

enum AuthState {
    /// Entry screen: Join Saayr / Log in. Stands in for the third onboarding
    /// screen until onboarding is designed.
    case onboarding
    /// Sign Up – 01 or Log in – 01, depending on `AuthManager.intent`.
    case phoneEntry
    case otpVerification
    /// Sign Up – 03 Name.
    case profileSetup
    case authenticated
    case pinFlow
    /// Falcon name. Not in the new designs, but PvP, the map and the profile
    /// all read `falcon_name`, so new accounts still set one.
    case petName
    /// Sign Up – 04 Welcome.
    case welcome
    /// Waitlist – 02 User Info: name, phone and invite code on one screen.
    /// Pre-launch only.
    case waitlistInfo
    // Passcode log-in and reset. Nothing routes here any more; kept until the
    // passcode screens are removed.
    case login
    case forgotPasscode
    case resetPasscode
    case resetOtp
}

/// Which way the player came in from the entry screen.
enum AuthIntent {
    case signUp
    case logIn
}

/// Which release phase the sign-in screens are serving, from `AppGate`.
enum AuthFlow {
    /// Sign Up / Log in → the app.
    case launch
    /// Pre-launch: join the waitlist / log in to it → Spot Reserved.
    case waitlist
}

enum PhoneFieldError: Equatable {
    case invalidNumber
    /// Log in with a number that has no account.
    case notRegistered
    case message(String)
}

enum InviteFieldError: Equatable {
    /// Not the shape of a code (eight letters and digits); caught on the phone.
    case invalidCode
    /// An invite code entered for a number that already has an account.
    case existingAccount
    /// `complete-signup` turned the code down. Carries the server's `detail`.
    case rejected(InviteRejection)
}

/// Why `complete-signup` refused an invite code. The server's `detail` is
/// English only, so the known ones are mapped to copy in both languages.
enum InviteRejection: Equatable {
    case notFound
    case ownCode
    case alreadyUsed
    case afterFirstCheckIn
    case other(String)

    init(detail: String) {
        let text = detail.lowercased()
        if text.contains("your own") { self = .ownCode }
        else if text.contains("already used") { self = .alreadyUsed }
        else if text.contains("first check-in") || text.contains("first check in") { self = .afterFirstCheckIn }
        else if text.contains("invalid invite code") { self = .notFound }
        else { self = .other(detail) }
    }

    /// Whether a 400's `detail` is about the invite code at all, rather than
    /// the rest of the sign-up.
    static func isAboutInviteCode(_ detail: String) -> Bool {
        detail.lowercased().contains("invite code")
    }
}

enum CodeFieldError: Equatable {
    case incorrect
    case message(String)
}

class AuthManager: ObservableObject {
    @Published var authState: AuthState
    @Published var phoneNumber: String = "" {
        didSet {
            // A session held back over an invite-code mismatch belongs to the
            // number it was verified for.
            if heldSession?.phone != phoneNumber { heldSession = nil }
        }
    }

    // MARK: Sign-up / log-in flow state
    @Published var intent: AuthIntent = .signUp
    @Published var flow: AuthFlow = .launch
    @Published var inviteCode: String = ""
    @Published var phoneError: PhoneFieldError?
    @Published var inviteError: InviteFieldError?
    @Published var codeError: CodeFieldError?
    @Published var nameError: String?
    /// Bumped whenever a new code is sent, so the verify screen restarts its
    /// resend countdown.
    @Published var codeSentAt = Date()

    /// Tokens for an existing account whose number was verified with an
    /// invite code still filled in. The phone screen shows "invite code is for
    /// new accounts only"; once the code is cleared, these sign the player in
    /// without a second SMS.
    private var heldSession: HeldSession?
    /// A number that verified as new. Lets Log in → "Join Saayr" go straight
    /// to the name step without sending another code.
    private var verifiedNewPhone: String?

    private struct HeldSession {
        let phone: String
        let accessToken: String
        let refreshToken: String
        let expiresIn: TimeInterval
        let userId: Int
    }

    /// Every player's code is eight characters, A–Z and 0–9.
    static let inviteCodeLength = 8

    static func isPlausibleInviteCode(_ code: String) -> Bool {
        code.count == inviteCodeLength && code.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    static func isValidPhone(_ digits: String) -> Bool {
        digits.count == 9 && digits.hasPrefix("5")
    }

    /// Shown while typing: a number that doesn't start with 5 can't become
    /// valid, so there's no point waiting for the player to finish it.
    static func phoneFormatError(_ digits: String) -> PhoneFieldError? {
        !digits.isEmpty && !digits.hasPrefix("5") ? .invalidNumber : nil
    }

    /// `complete-signup` takes a full name of 2 to 100 characters.
    static let nameLengths = 2...100

    static func isValidName(_ trimmed: String) -> Bool {
        nameLengths.contains(trimmed.count)
    }
    @Published var countryCode: String = "+966" // Saudi Arabia default
    @Published var otpCode: String = ""
    @Published var isLoading: Bool = false
    @Published var errorMessage: String?
    @Published var isBlockedAlert: Bool = false
    @Published var blockedMessage: String = "Your account has been blocked. Please contact support."
    
    // Temporary storage for profile setup
    @Published var tempFullName: String = ""
    @Published var tempEmail: String = ""
    @Published var tempPetName: String = ""
    @Published var tempPetType: String = ""
    @Published var tempPasscode: String = ""
    
    @Published var otp: String?
    
    
    init() {
        // Signed out always starts on the entry screen (Join Saayr / Log in).
        // The old onboarding slides are no longer shown; the new onboarding
        // isn't designed yet and will slot in ahead of this screen.
        if UserDefaults.standard.bool(forKey: "isAuthenticated") {
            self.authState = .authenticated
        } else {
            self.authState = .onboarding
        }

        NotificationCenter.default.addObserver(
            forName: .userAccountBlocked,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            // The token no longer works, so queued events can't be sent.
            self.logout(sendPendingEvents: false)
            self.blockedMessage = notification.object as? String
                ?? "Your account has been blocked. Please contact support."
            self.isBlockedAlert = true
        }

        // Session expired (refresh token returned 401) — force logout
        NotificationCenter.default.addObserver(
            forName: .sessionExpired,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.logout(sendPendingEvents: false)
            self.errorMessage = "Session expired. Please log in again."
        }

        // Migration: existing users have no refresh_token stored in Keychain.
        // If they have an old UserDefaults token but no Keychain token,
        // force them to re‑authenticate so a refresh token is captured.
        if TokenManager.shared.accessToken == nil,
           UserModel.shared.user?.accessToken != nil {
            logout()
        }
    }

    func sendOTP() {
        isLoading = true
        otp = nil
        errorMessage = nil
        
        let parameters: [String: Any] = [
            "phone_number": "966" + phoneNumber
        ]
        
        print("➡️ Auth State:", self.authState)
        print("➡️ Endpoint:", self.authState == .forgotPasscode
              ? WebService.forgotPasscode
              : WebService.sendOtp)
        
        ServiceModel.shared.postRequest(endpoint: self.authState == .forgotPasscode ? WebService.forgotPasscode : WebService.sendOtp ,
                                        parameters: parameters) { result in
            DispatchQueue.main.async {
                self.isLoading = false
                
                switch result {
                case .success(let data):
                    do {
                        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                            
                            // Production: OTP is sent via SMS, response likely has
                            // `{"success": true}` with no `otp` key.
                            if let otp = json["otp"] as? String {
                                // Never logged: this is the code that signs
                                // the user in, and print() is not compiled out
                                // of release builds.
                                self.otp = otp
                            }
                            // Any successful response → go to OTP input
                            self.authState = self.authState == .forgotPasscode ? .resetPasscode : .otpVerification
                            print("➡️ Navigating to OTP screen")
                            
                        }
                    } catch {
                        self.errorMessage = error.localizedDescription
                        print("❌ Parsing Error:", error.localizedDescription)
                    }
                    
                case .failure(let error):
                    // 403 = blocked account — the ServiceModel notification already
                    // triggers isBlockedAlert, so don't overwrite with Alamofire's
                    // generic "Response status code was unacceptable: 403" text.
                    if error.responseCode == 403 { return }
                    self.errorMessage = self.extractErrorMessage(from: error) ?? error.localizedDescription
                    print("❌ API Error:", error.localizedDescription)
                }
            }
        }
    }


    func verifyOTP(otp: String, onResult: @escaping (_ isNewUser: Bool) -> Void) {
        isLoading = true
        errorMessage = nil
        
        var parameters: [String: Any] = [
            "phone_number": "966" + phoneNumber,
            "otp": otp
        ]
        
        
        if self.authState == .resetOtp {
            parameters["new_passcode"] = tempPasscode
            
            ServiceModel.shared.postRequest(
                endpoint: WebService.resetPasscode,
                parameters: parameters
            ) { result in
                DispatchQueue.main.async {
                    self.isLoading = false
                    
                    switch result {
                    case .success(let data):
                        do {
                            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                                
                                let success = json["success"] as? Bool ?? false
                                let message = json["message"] as? String ?? "Something went wrong"
                                
                                if success {
                                    print("✅ Passcode Reset Success:", message)
                                    
                                    // Clear temp passcode
                                    self.tempPasscode = ""
                                    
                                    self.authState = .login
                                } else {
                                    self.errorMessage = message
                                    print("❌ Reset Failed:", message)
                                }
                            }
                        } catch {
                            self.errorMessage = error.localizedDescription
                            print("❌ Parsing Error:", error.localizedDescription)
                        }
                        
                    case .failure(let error):
                        self.errorMessage = self.extractErrorMessage(from: error) ?? error.localizedDescription
                        print("❌ API Error:", self.errorMessage ?? "")
                    }
                }
            }
        }
        else{
            ServiceModel.shared.postRequest(endpoint: WebService.verifyOtp,
                                            parameters: parameters) { result in
                DispatchQueue.main.async {
                    self.isLoading = false
                    
                    switch result {
                    case .success(let data):
                        do {
                            if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                                
                                let success = json["success"] as? Bool ?? false
                                if success {
                                    let isNewUser = json["is_new_user"] as? Bool ?? false
                                    let userId = json["user_id"] as? Int
                                    
                                    print("✅ OTP Verified")
                                    print("🆕 Is New User:", isNewUser)
                                    print("👤 User ID:", userId ?? -1)
                                    if isNewUser{
                                        onResult(isNewUser)
                                    }else{
                                        if let accessToken = json["access_token"] as? String,
                                           let userId = json["user_id"] as? Int {
                                            
                                            print("✅ Auth Success")
                                            
                                            let refreshToken = json["refresh_token"] as? String ?? ""
                                            let expiresIn = json["expires_in"] as? TimeInterval ?? 3600
                                            TokenManager.shared.saveTokens(
                                                access: accessToken,
                                                refresh: refreshToken,
                                                expiresIn: expiresIn
                                            )
                                            
                                            let user = User(
                                                email: self.tempEmail,
                                                firstName: self.tempFullName,
                                                lastName: "",
                                                accessToken: accessToken,
                                                refreshToken: refreshToken,
                                                id: userId
                                            )
                                            UserModel.shared.saveUser(user)
                                            CustomLocation.shared.signedIn(phone: "966" + self.phoneNumber)
                                            self.completeAuthentication()
                                            onResult(isNewUser)
                                        } else {
                                            self.errorMessage = "Unexpected response from server"
                                            print("❌ Error:", self.errorMessage ?? "")
                                        }
                                    }
                                    
                                  
                                } else {
                                    self.errorMessage = json["message"] as? String ?? "OTP failed"
                                    print("❌ OTP Failed:", self.errorMessage ?? "")
                                }
                            }
                        } catch {
                            self.errorMessage = error.localizedDescription
                            print("❌ Parsing Error:", error.localizedDescription)
                        }
                        
                    case .failure(let error):
                        self.errorMessage = self.extractErrorMessage(from: error) ?? error.localizedDescription
                        print("❌ API Error:", self.errorMessage ?? "")
                    }
                }
            }
        }
        
        
    }
    
    
    
    /// `onInviteRejected` gets the server's `detail` when the invite code was
    /// the reason the account wasn't created (a 400 that names the code).
    /// Nothing is saved in that case, so the same verified number can retry.
    func completeSignup(
        onSuccess: @escaping () -> Void,
        onFailure: ((String) -> Void)? = nil,
        onInviteRejected: ((String) -> Void)? = nil
    ) {
        guard !tempFullName.isEmpty else { return }
        guard tempEmail.isEmpty || tempEmail.contains("@") else { return }
        
        isLoading = true
        errorMessage = nil
        
        // Prepare parameters
        var parameters: [String: Any] = [
            "phone_number": "966" + phoneNumber,
            "full_name": tempFullName,
            "email": tempEmail
        ]

        if !tempPasscode.isEmpty {
            parameters["passcode"] = tempPasscode
        }
        // Optional: left out when the player skipped it. The server trims and
        // ignores case, and refuses the whole sign-up if the code is bad.
        let referralCode = inviteCode.trimmingCharacters(in: .whitespaces)
        if !referralCode.isEmpty {
            parameters["referral_code"] = referralCode
        }

        ServiceModel.shared.postRequestReportingBody(
            endpoint: WebService.completeSignup,
            parameters: parameters
        ) { result, body, status in
            DispatchQueue.main.async {
                self.isLoading = false
                
                switch result {
                case .success(let data):
                    do {
                        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                            
                            if let accessToken = json["access_token"] as? String,
                               let tokenType = json["token_type"] as? String,
                               let userId = json["user_id"] as? Int {
                                
                                print("✅ Signup Success")
                                
                                // Save tokens to Keychain (includes refresh + expiry)
                                let refreshToken = json["refresh_token"] as? String ?? ""
                                let expiresIn = json["expires_in"] as? TimeInterval ?? 3600
                                TokenManager.shared.saveTokens(
                                    access: accessToken,
                                    refresh: refreshToken,
                                    expiresIn: expiresIn
                                )
                                
                                // Save user data (for backward compat + callers that read UserModel)
                                let user = User(
                                    email: self.tempEmail,
                                    firstName: self.tempFullName,
                                    lastName: "",
                                    accessToken: accessToken,
                                    refreshToken: refreshToken,
                                    id: userId
                                )
                                UserModel.shared.saveUser(user)
                                CustomLocation.shared.signedIn(phone: "966" + self.phoneNumber)
                                
                                // Call success closure for UI navigation
                                onSuccess()
                                
                            } else {
                                self.errorMessage = "Unexpected response from server"
                                print("❌ Error:", self.errorMessage ?? "")
                                onFailure?(self.errorMessage ?? "")
                            }
                            
                        }
                    } catch {
                        self.errorMessage = error.localizedDescription
                        print("❌ Parsing Error:", error.localizedDescription)
                        onFailure?(error.localizedDescription)
                    }
                    
                case .failure(let error):
                    print("❌ API Error:", error.localizedDescription)
                    if status == 403 { return }  // blocked: the alert handles it
                    if status == 400, let detail = Self.serverMessage(in: body),
                       InviteRejection.isAboutInviteCode(detail), let onInviteRejected {
                        onInviteRejected(detail)
                        return
                    }
                    let message = Self.serverMessage(in: body)
                        ?? self.extractErrorMessage(from: error, forCode: false)
                        ?? error.localizedDescription
                    self.errorMessage = message
                    onFailure?(message)
                }
            }
        }
    }
    
    func completeLogin(onSuccess: @escaping () -> Void) {
        guard !tempPasscode.isEmpty else { return }
        
        isLoading = true
        errorMessage = nil
        
        let parameters: [String: Any] = [
            "phone_number": "966" + phoneNumber,
            "passcode": tempPasscode
        ]
        
        ServiceModel.shared.postRequest(
            endpoint: WebService.login,
            parameters: parameters
        ) { result in
            DispatchQueue.main.async {
                self.isLoading = false
                
                switch result {
                case .success(let data):
                    do {
                        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                            
                            // ❌ ERROR CASE (401)
                            if let detail = json["detail"] as? String {
                                self.errorMessage = detail
                                print("❌ Login Failed:", detail)
                                return
                            }
                            
                            // ✅ SUCCESS CASE
                            if let accessToken = json["access_token"] as? String,
                               let tokenType = json["token_type"] as? String,
                               let userId = json["user_id"] as? Int {
                                
                                print("✅ Login Success")
                                
                                // Save tokens to Keychain (includes refresh + expiry)
                                let refreshToken = json["refresh_token"] as? String ?? ""
                                let expiresIn = json["expires_in"] as? TimeInterval ?? 3600
                                TokenManager.shared.saveTokens(
                                    access: accessToken,
                                    refresh: refreshToken,
                                    expiresIn: expiresIn
                                )
                                
                                let user = User(
                                    email: "",
                                    firstName: "",
                                    lastName: "",
                                    accessToken: accessToken,
                                    refreshToken: refreshToken,
                                    id: userId
                                )
                                UserModel.shared.saveUser(user)
                                CustomLocation.shared.signedIn(phone: "966" + self.phoneNumber)
                                
                                onSuccess()
                            } else {
                                self.errorMessage = "Unexpected response"
                            }
                        }
                    } catch {
                        self.errorMessage = error.localizedDescription
                    }
                    
                case .failure(let error):
                    self.errorMessage = self.extractErrorMessage(from: error) ?? error.localizedDescription

                    if error.responseCode == 403 { return }
                    print("❌ API Error:", error.localizedDescription)
                }
            }
        }
    }
    
    // MARK: - Sign up / Log in

    private var copy: AuthCopy {
        AuthCopy(isEnglish: UserDefaults.standard.string(forKey: "selectedLanguage") != Language.arabic.rawValue)
    }

    /// "Join Saayr" on the entry screen. Pre-launch that's the waitlist.
    func startSignUp(waitlist: Bool = false) { begin(.signUp, waitlist: waitlist) }
    /// "Log in" on the entry screen. Pre-launch that's the waitlist log in.
    func startLogIn(waitlist: Bool = false) { begin(.logIn, waitlist: waitlist) }

    private func begin(_ intent: AuthIntent, waitlist: Bool) {
        self.intent = intent
        flow = waitlist ? .waitlist : .launch
        clearFieldErrors()
        if intent == .logIn { inviteCode = "" }
        withAnimation { authState = signUpFormState }
    }

    /// Where sign-up details are entered: the phone screen, or pre-launch the
    /// combined name + phone screen.
    private var signUpFormState: AuthState {
        flow == .waitlist && intent == .signUp ? .waitlistInfo : .phoneEntry
    }

    /// Back from the phone screen.
    func returnToEntry() {
        clearFieldErrors()
        withAnimation { authState = .onboarding }
    }

    /// Back from the code or name screen.
    func returnToPhoneEntry() {
        codeError = nil
        nameError = nil
        withAnimation { authState = signUpFormState }
    }

    /// "Join Saayr" on Log in's not-registered state: same number, sign-up
    /// form (pre-launch, the waitlist form, which still needs a name).
    func switchToSignUp() {
        intent = .signUp
        clearFieldErrors()
        if flow == .waitlist {
            withAnimation { authState = .waitlistInfo }
        }
    }

    /// Continue on the waitlist form: name, then the same checks and code as
    /// the phone screen. The account is created straight after the code.
    func submitWaitlistInfo(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isLoading else { return }
        nameError = nil
        tempFullName = trimmed
        tempEmail = ""
        submitPhone()
    }

    func clearFieldErrors() {
        phoneError = nil
        inviteError = nil
        codeError = nil
        nameError = nil
        errorMessage = nil
    }

    /// Continue on the phone screen.
    func submitPhone() {
        guard !isLoading else { return }
        phoneError = nil
        inviteError = nil

        guard Self.isValidPhone(phoneNumber) else {
            phoneError = .invalidNumber
            return
        }
        let code = intent == .signUp ? inviteCode : ""
        if !code.isEmpty && !Self.isPlausibleInviteCode(code) {
            inviteError = .invalidCode
            return
        }

        if intent == .signUp {
            // Already verified this number: no second SMS.
            if let held = heldSession, held.phone == phoneNumber {
                if code.isEmpty {
                    finishSignIn(held)
                } else {
                    inviteError = .existingAccount
                }
                return
            }
            if verifiedNewPhone == phoneNumber {
                // Verified already, so no second code. Back here after the
                // invite code was turned down, the name is known too: retry
                // the sign-up straight from this screen.
                if flow == .waitlist || !tempFullName.isEmpty {
                    createAccount()
                } else {
                    withAnimation { authState = .profileSetup }
                }
                return
            }
        }

        requestCode { [weak self] outcome in
            guard let self else { return }
            switch outcome {
            case .sent:
                self.codeError = nil
                withAnimation { self.authState = .otpVerification }
            case .failed(let status, let message):
                self.phoneError = status == 422 ? .invalidNumber : .message(message)
            case .blocked:
                break
            }
        }
    }

    /// "Resend code" on the verify screen.
    func resendCode() {
        guard !isLoading else { return }
        codeError = nil
        requestCode { [weak self] outcome in
            if case .failed(_, let message) = outcome {
                self?.codeError = .message(message)
            }
        }
    }

    private enum CodeRequestOutcome {
        case sent
        case failed(status: Int?, message: String)
        /// The blocked-account alert is already on its way from ServiceModel.
        case blocked
    }

    private func requestCode(completion: @escaping (CodeRequestOutcome) -> Void) {
        isLoading = true
        otp = nil
        ServiceModel.shared.postRequest(
            endpoint: WebService.sendOtp,
            parameters: ["phone_number": "966" + phoneNumber]
        ) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLoading = false
                switch result {
                case .success(let data):
                    // Staging returns the code in the body instead of texting it.
                    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let otp = json["otp"] as? String {
                        self.otp = otp
                    }
                    self.codeSentAt = Date()
                    completion(.sent)
                case .failure(let error):
                    if error.responseCode == 403 {
                        completion(.blocked)
                    } else if error.responseCode == 429 {
                        completion(.failed(status: 429, message: self.copy.tooManyAttempts))
                    } else {
                        completion(.failed(
                            status: error.responseCode,
                            message: self.extractErrorMessage(from: error, forCode: false) ?? self.copy.somethingWentWrong
                        ))
                    }
                }
            }
        }
    }

    /// Continue on the verify screen.
    func verifyCode(_ code: String) {
        guard !isLoading, code.count == OTPCodeField.length else { return }
        isLoading = true
        codeError = nil
        let phone = phoneNumber

        ServiceModel.shared.postRequest(
            endpoint: WebService.verifyOtp,
            parameters: ["phone_number": "966" + phone, "otp": code]
        ) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLoading = false

                switch result {
                case .success(let data):
                    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                        self.codeError = .message(self.copy.somethingWentWrong)
                        return
                    }
                    guard json["success"] as? Bool ?? false else {
                        self.codeError = .incorrect
                        return
                    }

                    if json["is_new_user"] as? Bool ?? false {
                        self.verifiedNewPhone = phone
                        switch self.intent {
                        case .signUp:
                            if self.flow == .waitlist {
                                // The name was taken with the phone number.
                                self.createAccount()
                            } else {
                                withAnimation { self.authState = .profileSetup }
                            }
                        case .logIn:
                            // The API can only tell after the code. Back to the
                            // phone screen in its "Not Registered" state; its
                            // Join Saayr button carries the number over.
                            self.phoneError = .notRegistered
                            withAnimation { self.authState = .phoneEntry }
                        }
                        return
                    }

                    guard let accessToken = json["access_token"] as? String,
                          let userId = json["user_id"] as? Int else {
                        self.codeError = .message(self.copy.somethingWentWrong)
                        return
                    }
                    let session = HeldSession(
                        phone: phone,
                        accessToken: accessToken,
                        refreshToken: json["refresh_token"] as? String ?? "",
                        expiresIn: json["expires_in"] as? TimeInterval ?? 3600,
                        userId: userId
                    )
                    if self.intent == .signUp && !self.inviteCode.isEmpty {
                        // Invite codes are for new accounts only.
                        self.heldSession = session
                        self.inviteError = .existingAccount
                        withAnimation { self.authState = self.signUpFormState }
                    } else {
                        // Returning player: skip Name and Welcome.
                        self.finishSignIn(session)
                    }

                case .failure(let error):
                    switch error.responseCode {
                    case 403:
                        break
                    case 400, 401, 422:
                        self.codeError = .incorrect
                    case 429:
                        self.codeError = .message(self.copy.tooManyAttempts)
                    default:
                        self.codeError = .message(
                            self.extractErrorMessage(from: error, forCode: false) ?? self.copy.somethingWentWrong
                        )
                    }
                }
            }
        }
    }

    private func finishSignIn(_ session: HeldSession) {
        heldSession = nil
        TokenManager.shared.saveTokens(
            access: session.accessToken,
            refresh: session.refreshToken,
            expiresIn: session.expiresIn
        )
        UserModel.shared.saveUser(User(
            email: "",
            firstName: "",
            lastName: "",
            accessToken: session.accessToken,
            refreshToken: session.refreshToken,
            id: session.userId
        ))
        CustomLocation.shared.signedIn(phone: "966" + session.phone)
        completeAuthentication()
    }

    /// Continue on the name screen: creates the account, then redeems the
    /// invite code if one was given.
    func submitName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isLoading else { return }
        nameError = nil
        tempFullName = trimmed
        tempEmail = ""
        createAccount()
    }

    /// Creates the account from `tempFullName`, the verified number and the
    /// invite code (sent with it, not redeemed afterwards), then the falcon
    /// name.
    private func createAccount() {
        completeSignup(onSuccess: { [weak self] in
            guard let self else { return }
            self.verifiedNewPhone = nil
            self.inviteCode = ""
            withAnimation { self.authState = .petName }
        }, onFailure: { [weak self] message in
            guard let self else { return }
            // Shown on whichever screen asked.
            switch self.authState {
            case .otpVerification: self.codeError = .message(message)
            case .phoneEntry: self.phoneError = .message(message)
            default: self.nameError = message
            }
        }, onInviteRejected: { [weak self] detail in
            guard let self else { return }
            // Back to the field the code was typed in, to fix or clear it.
            // The number stays verified, so retrying sends no new SMS.
            self.inviteError = .rejected(InviteRejection(detail: detail))
            withAnimation { self.authState = self.signUpFormState }
        })
    }

    /// FastAPI puts a human-readable reason in `detail` (a string) or `message`.
    private static func serverMessage(in body: Data?) -> String? {
        guard let body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return nil }
        return (json["detail"] as? String) ?? (json["message"] as? String)
    }

    /// "Explore places near you" on the welcome screen.
    func finishWelcome() {
        completeAuthentication()
    }

    // MARK: - Onboarding

    func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: "hasSeenOnboarding")
        withAnimation {
            authState = .phoneEntry
        }
    }
    
    func sendPinFlow() {
        isLoading = true
        errorMessage = nil
        print("Sending pin flow...")

        completeSignup { [weak self] in
            guard let self else { return }

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isLoading = false

                withAnimation {
                    self.authState = .petName
                    print("Pin flow sent")
                }
            }
        }
    }
    
    func validatePhoneNumber() -> Bool {
        // Basic validation - should have at least 9 digits for Saudi numbers
        let digits = phoneNumber.filter { $0.isNumber }
        return digits.count >= 9
    }
    
    // MARK: - OTP Verification
    
    func verifyOTP() {
        guard otpCode.count == 6 else {
            errorMessage = "Please enter the 6-digit code"
            return
        }
        
        isLoading = true
        errorMessage = nil
        
        // Simulate API call to verify OTP
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.isLoading = false
            
            // In production, verify with backend
            // For demo, accept "123456" as valid OTP
            if self?.otpCode == "123456" {
                // Check if user exists (has profile)
                let hasProfile = UserDefaults.standard.bool(forKey: "hasProfile")
                
                withAnimation {
                    if hasProfile {
                        // Existing user - go straight to app
                        self?.completeAuthentication()
                    } else {
                        // New user - need profile setup
                        self?.authState = .profileSetup
                    }
                }
            } else {
                self?.errorMessage = "Invalid code. Please try again."
            }
        }
    }
    
    func resendOTP() {
        otpCode = ""
        errorMessage = nil
        sendOTP()
    }
    
    // MARK: - Profile Setup
    
    func completeProfileSetup() {
        guard validateProfileData() else {
            errorMessage = "Please fill in all required fields"
            return
        }

        isLoading = true
        errorMessage = nil

        UserDefaults.standard.set(tempFullName, forKey: "fullName")
        UserDefaults.standard.set(tempEmail,    forKey: "email")
        UserDefaults.standard.set(true,         forKey: "hasProfile")

        sendPinFlow()
    }
    
    func completeSetup() {
        
        
        guard !tempPetName.isEmpty else { return }
        
        isLoading = true
        errorMessage = nil
        
        let parameters: [String: Any] = [
            "falcon_name": tempPetName
        ]
        
        ServiceModel.shared.postRequest(
            endpoint: WebService.addFalconName,
            parameters: parameters,
        ) { result in
            DispatchQueue.main.async {
                self.isLoading = false
                
                switch result {
                case .success(let data):
                    do {
                        if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                            
                            let success = json["success"] as? Bool ?? false
                            let message = json["message"] as? String ?? "Falcon name update failed"
                            
                            if success {
                                print("✅ Falcon Name Added:", message)
                                // Optionally update tempPetName or save to user model
                                if let data = json["data"] as? [String: Any],
                                   let falconName = data["falcon_name"] as? String {
                                    self.tempPetName = falconName
                                }
                                
                                if self.flow == .waitlist {
                                    // Signed in pre-launch: the root shows
                                    // Spot Reserved.
                                    self.completeAuthentication()
                                } else {
                                    withAnimation { self.authState = .welcome }
                                }
                                
                            } else {
                                self.errorMessage = message
                                print("❌ Error:", message)
                            }
                        }
                    } catch {
                        self.errorMessage = error.localizedDescription
                        print("❌ Parsing Error:", error.localizedDescription)
                    }
                    
                case .failure(let error):
                    switch error.responseCode {
                    case 400:
                        self.errorMessage = self.copy.falconTaken
                    case 422:
                        self.errorMessage = self.copy.falconInvalid
                    default:
                        self.errorMessage = self.extractErrorMessage(from: error) ?? error.localizedDescription
                    }
                    print("❌ API Error:", error.localizedDescription)
                }
            }
        }
        
    }
    
    func validateProfileData() -> Bool {
        // Required field
        if tempFullName.isEmpty {
            return false
        }

        // Optional email: validate only if entered
        if !tempEmail.isEmpty && !tempEmail.contains("@") {
            return false
        }

        // Optional future validations
        // if tempPetName.isEmpty { return false }
        // if tempPetType.isEmpty { return false }

        return true
    }
    
    // MARK: - Complete Authentication
    
    func completeAuthentication() {
        UserDefaults.standard.set(true, forKey: "isAuthenticated")
        UserDefaults.standard.set("\(countryCode)\(phoneNumber)", forKey: "phoneNumber")
        
        withAnimation {
            authState = .authenticated
        }
    }
    
    // MARK: - Logout
    
    /// `sendPendingEvents`: send this player's queued behaviour events with
    /// their token before it's cleared (false when the token is already dead).
    func logout(sendPendingEvents: Bool = true) {
        // First, while the token is still this player's: the server credits
        // events to whoever's token carries them.
        EventTracker.shared.userSigningOut(sendPending: sendPendingEvents)

        // Notify server (fire‑and‑forget — always clear local state)
        ServiceModel.shared.postRequest(endpoint: WebService.authLogout) { _ in }

        // Clear Keychain tokens
        TokenManager.shared.clearTokens()

        // Clear UserDefaults tokens
        UserModel.shared.removeUser()

        UserDefaults.standard.set(false, forKey: "isAuthenticated")
        CustomLocation.shared.signedOut()

        // Clear sensitive data
        phoneNumber = ""
        otpCode = ""
        tempFullName = ""
        tempEmail = ""
        tempPetName = ""
        tempPetType = ""
        inviteCode = ""
        intent = .signUp
        flow = .launch
        verifiedNewPhone = nil
        clearFieldErrors()

        withAnimation {
            authState = .onboarding
        }
    }
    
    // MARK: - Edit Phone Number
    
    func editPhoneNumber() {
        otpCode = ""
        errorMessage = nil
        withAnimation {
            authState = .phoneEntry
        }
    }
    
    // MARK: - Error Handling
    
    /// `forCode` keeps the wording the code screens have always used for 400
    /// and 422; other callers get a generic line for those.
    private func extractErrorMessage(from error: AFError, forCode: Bool = true) -> String? {
        // Provide user-friendly messages based on error codes
        if let code = error.responseCode {
            switch code {
            case 400:
                return forCode ? "Invalid OTP. Please check your input." : copy.somethingWentWrong
            case 401:
                return "Unauthorized. Please try again."
            case 403:
                return "Your account has been blocked. Please contact support Info@saayr.sa"
            case 422:
                return forCode ? "Invalid OTP or phone number. Please try again." : copy.somethingWentWrong
            case 429:
                return "Too many attempts. Please try again later."
            case 500...599:
                return "Server error. Please try again later."
            default:
                return nil
            }
        }
        return nil
    }
}
