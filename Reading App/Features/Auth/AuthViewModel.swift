import Combine
import FirebaseAuth
import FirebaseCore
import FirebaseStorage
import GoogleSignIn
import AuthenticationServices
import CryptoKit
import UIKit

enum AccountDeletionError: LocalizedError {
    case noSignedInUser
    case requiresRecentSignIn
    case missingEmail
    case unsupportedProvider
    case verificationCancelled

    var errorDescription: String? {
        switch self {
        case .noSignedInUser:
            "Sign in before deleting your account."
        case .requiresRecentSignIn:
            "Verify your identity before deleting your account."
        case .missingEmail:
            "This account does not have an email address available for verification."
        case .unsupportedProvider:
            "This sign-in method cannot verify account deletion yet."
        case .verificationCancelled:
            "Account deletion verification was cancelled."
        }
    }
}

enum AccountDeletionVerification {
    case password
    case google
    case unsupported
}

enum ProfilePhotoError: LocalizedError {
    case noSignedInUser
    case invalidImage

    var errorDescription: String? {
        switch self {
        case .noSignedInUser:
            "Sign in before changing your profile photo."
        case .invalidImage:
            "The selected photo could not be prepared. Please choose another image."
        }
    }
}

enum AuthenticationMessage {
    static func text(for error: Error) -> String {
        let code = AuthErrorCode(rawValue: (error as NSError).code)
        switch code {
        case .invalidEmail:
            return "Enter a valid email address."
        case .wrongPassword, .invalidCredential:
            return "The email or password is incorrect."
        case .userNotFound:
            return "No account was found for this email address."
        case .emailAlreadyInUse:
            return "An account already exists for this email address."
        case .weakPassword:
            return "Use a stronger password with at least six characters."
        case .userDisabled:
            return "This account has been disabled. Contact support for help."
        case .networkError:
            return "Check your internet connection and try again."
        case .tooManyRequests:
            return "Too many attempts were made. Please wait and try again."
        case .requiresRecentLogin:
            return "Verify your identity before continuing."
        default:
            return "Something went wrong. Please try again."
        }
    }
}

class AuthViewModel: ObservableObject {
    @Published var currentUser: FirebaseAuth.User? = nil
    @Published var isLoading = false
    @Published var errorMessage: String? = nil
    @Published var statusMessage: String? = nil

    private var authStateHandle: AuthStateDidChangeListenerHandle?
    private var currentNonce: String?

    init() {
        authStateHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            DispatchQueue.main.async {
                self?.currentUser = Self.allowedUser(user)
            }
            // The cached user may be stale if the profile was changed on another device.
            if user != nil {
                Task { await self?.reloadCurrentUser() }
            }
        }
    }

    deinit {
        if let handle = authStateHandle {
            Auth.auth().removeStateDidChangeListener(handle)
        }
    }

    var isSignedIn: Bool { currentUser != nil }

    var accountDeletionVerification: AccountDeletionVerification {
        guard let user = Auth.auth().currentUser else { return .unsupported }
        if user.providerData.contains(where: { $0.providerID == "google.com" }) {
            return .google
        }
        if user.providerData.contains(where: { $0.providerID == "password" }) {
            return .password
        }
        return .unsupported
    }

    @MainActor
    func refreshCurrentUser() {
        currentUser = Self.allowedUser(Auth.auth().currentUser)
    }

    /// Fetches the latest profile (name, photo, email verification) from Firebase.
    /// Firebase Auth caches the user on the device, so changes made on another
    /// device are not visible until the user is reloaded.
    @MainActor
    func reloadCurrentUser() async {
        guard let user = Auth.auth().currentUser else { return }
        try? await user.reload()
        refreshCurrentUser()
    }

    private static func allowedUser(_ user: FirebaseAuth.User?) -> FirebaseAuth.User? {
        guard let user else { return nil }
        let usesPassword = user.providerData.contains { $0.providerID == "password" }
        return usesPassword && !user.isEmailVerified ? nil : user
    }

    /// Clears any error or status message so it doesn't carry over between auth screens.
    @MainActor
    func clearMessages() {
        errorMessage = nil
        statusMessage = nil
    }

    // MARK: - Email / Password

    @MainActor
    func signIn(email: String, password: String) async {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty && !password.isEmpty else {
            errorMessage = "Please enter your email and password"
            statusMessage = nil
            return
        }
        
        isLoading = true
        errorMessage = nil
        statusMessage = nil
        defer{ isLoading = false }
        
        do {
            let result = try await Auth.auth().signIn(withEmail: email, password: password)
            if !result.user.isEmailVerified {
                try? await result.user.sendEmailVerification()
                try Auth.auth().signOut()
                errorMessage = "Verify your email before signing in. We sent you a new verification link."
            }
            
        } catch {
            errorMessage = AuthenticationMessage.text(for: error)
        }
    }

    
    func signUp(name: String, email: String, password: String) async {
        await MainActor.run { isLoading = true; errorMessage = nil; statusMessage = nil }
        do {
            let result = try await Auth.auth().createUser(withEmail: email, password: password)
            let changeRequest = result.user.createProfileChangeRequest()
            changeRequest.displayName = name
            try await changeRequest.commitChanges()
            try await result.user.sendEmailVerification()
            try Auth.auth().signOut()
            await MainActor.run {
                statusMessage = "Account created. Check your email and verify your address before signing in."
            }
        } catch {
            await MainActor.run { errorMessage = AuthenticationMessage.text(for: error) }
        }
        await MainActor.run { isLoading = false }
    }

    func sendPasswordReset(email: String) async {
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedEmail.isEmpty else {
            await MainActor.run { errorMessage = "Enter your email address first."; statusMessage = nil }
            return
        }

        await MainActor.run { isLoading = true; errorMessage = nil; statusMessage = nil }
        do {
            try await Auth.auth().sendPasswordReset(withEmail: normalizedEmail)
            await MainActor.run {
                statusMessage = "Password reset email sent. Check your inbox and spam folder."
            }
        } catch {
            await MainActor.run { errorMessage = AuthenticationMessage.text(for: error) }
        }
        await MainActor.run { isLoading = false }
    }

    // MARK: - Google Sign In

    @MainActor
    func signInWithGoogle() async {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            errorMessage = "Google Sign-In is not configured for this app."
            return
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
              let rootViewController = windowScene.windows
                .first(where: \.isKeyWindow)?.rootViewController else {
            errorMessage = "Google Sign-In could not open. Please try again."
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
            guard let idToken = result.user.idToken?.tokenString else {
                errorMessage = "Google Sign-In did not return an identity token. Please try again."
                return
            }
            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )
            try await Auth.auth().signIn(with: credential)
        } catch {
            let nsError = error as NSError
            if nsError.code != GIDSignInError.canceled.rawValue {
                errorMessage = AuthenticationMessage.text(for: error)
            }
        }
    }

    // MARK: - Apple Sign In

    func prepareAppleSignIn() -> String {
        let nonce = randomNonceString()
        currentNonce = nonce
        return sha256(nonce)
    }

    func handleAppleSignIn(result: Result<ASAuthorization, Error>) async {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let auth):
            guard
                let appleCredential = auth.credential as? ASAuthorizationAppleIDCredential,
                let nonce = currentNonce,
                let tokenData = appleCredential.identityToken,
                let idToken = String(data: tokenData, encoding: .utf8)
            else { return }

            let credential = OAuthProvider.appleCredential(
                withIDToken: idToken,
                rawNonce: nonce,
                fullName: appleCredential.fullName
            )
            await MainActor.run { isLoading = true; errorMessage = nil }
            do {
                try await Auth.auth().signIn(with: credential)
            } catch {
                await MainActor.run { errorMessage = AuthenticationMessage.text(for: error) }
            }
            await MainActor.run { isLoading = false }
        }
    }

    // MARK: - Sign Out

    @discardableResult
    func signOut() -> Bool {
        errorMessage = nil
        statusMessage = nil
        do {
            try Auth.auth().signOut()
            GIDSignIn.sharedInstance.signOut()
            return true
        } catch {
            errorMessage = AuthenticationMessage.text(for: error)
            return false
        }
    }

    @MainActor
    func validateRecentSignInForAccountDeletion() throws -> FirebaseAuth.User {
        guard let user = Auth.auth().currentUser else {
            throw AccountDeletionError.noSignedInUser
        }

        guard let lastSignInDate = user.metadata.lastSignInDate,
              Date().timeIntervalSince(lastSignInDate) < 5 * 60 else {
            throw AccountDeletionError.requiresRecentSignIn
        }

        return user
    }

    @MainActor
    func reauthenticateForAccountDeletion(password: String) async throws -> FirebaseAuth.User {
        guard let user = Auth.auth().currentUser else {
            throw AccountDeletionError.noSignedInUser
        }
        guard let email = user.email else {
            throw AccountDeletionError.missingEmail
        }

        let credential = EmailAuthProvider.credential(withEmail: email, password: password)
        _ = try await user.reauthenticate(with: credential)
        return user
    }

    @MainActor
    func reauthenticateWithGoogleForAccountDeletion() async throws -> FirebaseAuth.User {
        guard let user = Auth.auth().currentUser else {
            throw AccountDeletionError.noSignedInUser
        }
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AccountDeletionError.unsupportedProvider
        }

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        guard let windowScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
              let rootViewController = windowScene.windows
                .first(where: \.isKeyWindow)?.rootViewController else {
            throw AccountDeletionError.unsupportedProvider
        }

        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: rootViewController)
            guard let idToken = result.user.idToken?.tokenString else {
                throw AccountDeletionError.unsupportedProvider
            }
            let credential = GoogleAuthProvider.credential(
                withIDToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )
            _ = try await user.reauthenticate(with: credential)
            return user
        } catch let error as NSError where error.code == GIDSignInError.canceled.rawValue {
            throw AccountDeletionError.verificationCancelled
        }
    }

    @MainActor
    func deleteCurrentUser(_ user: FirebaseAuth.User) async throws {
        do {
            try await user.delete()
            GIDSignIn.sharedInstance.signOut()
        } catch let error as NSError
            where AuthErrorCode(rawValue: error.code) == .requiresRecentLogin {
            throw AccountDeletionError.requiresRecentSignIn
        }
    }

    @MainActor
    func updateProfilePhoto(with imageData: Data) async throws {
        guard let user = Auth.auth().currentUser else {
            throw ProfilePhotoError.noSignedInUser
        }
        guard let image = UIImage(data: imageData),
              let uploadData = preparedProfilePhotoData(from: image) else {
            throw ProfilePhotoError.invalidImage
        }

        let reference = Storage.storage().reference(withPath: "users/\(user.uid)/profile/avatar.jpg")
        let metadata = StorageMetadata()
        metadata.contentType = "image/jpeg"
        _ = try await reference.putDataAsync(uploadData, metadata: metadata)

        do {
            var components = URLComponents(url: try await reference.downloadURL(), resolvingAgainstBaseURL: false)
            let existingQueryItems = components?.queryItems ?? []
            components?.queryItems = existingQueryItems + [
                URLQueryItem(name: "updated", value: String(Date().timeIntervalSince1970))
            ]
            guard let photoURL = components?.url else {
                throw ProfilePhotoError.invalidImage
            }
            let request = user.createProfileChangeRequest()
            request.photoURL = photoURL
            try await request.commitChanges()
            try await user.reload()
            refreshCurrentUser()
        } catch {
            try? await reference.delete()
            throw error
        }
    }

    @MainActor
    func removeProfilePhoto() async throws {
        guard let user = Auth.auth().currentUser else {
            throw ProfilePhotoError.noSignedInUser
        }

        let request = user.createProfileChangeRequest()
        request.photoURL = nil
        try await request.commitChanges()
        try await user.reload()
        refreshCurrentUser()
        try? await Storage.storage()
            .reference(withPath: "users/\(user.uid)/profile/avatar.jpg")
            .delete()
    }

    private func preparedProfilePhotoData(from image: UIImage) -> Data? {
        let maximumDimension: CGFloat = 1024
        let longestSide = max(image.size.width, image.size.height)
        guard longestSide > 0 else { return nil }

        let scale = min(maximumDimension / longestSide, 1)
        let targetSize = CGSize(
            width: max(image.size.width * scale, 1),
            height: max(image.size.height * scale, 1)
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderedImage = UIGraphicsImageRenderer(size: targetSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return renderedImage.jpegData(compressionQuality: 0.82)
    }

    // MARK: - Nonce helpers

    private func randomNonceString(length: Int = 32) -> String {
        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var randomBytes = [UInt8](repeating: 0, count: length)
        _ = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
        return String(randomBytes.map { charset[Int($0) % charset.count] })
    }

    private func sha256(_ input: String) -> String {
        let hashed = SHA256.hash(data: Data(input.utf8))
        return hashed.compactMap { String(format: "%02x", $0) }.joined()
    }
}
