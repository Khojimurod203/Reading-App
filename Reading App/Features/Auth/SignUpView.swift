import SwiftUI

struct SignUpView: View {
    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var isPasswordVisible = false

    var body: some View {
        ZStack {
            AppTheme.background
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 28) {
                    brandingSection
                    formSection
                    signUpButton
                    orDivider
                    SocialSignInButtons(mode: .signUp)
                    signInLink
                }
                .padding(.horizontal, 24)
                .padding(.top, 60)
                .padding(.bottom, 40)
            }
        }
        .navigationBarHidden(true)
        // Covers both the "Sign In" button and the swipe-back gesture.
        .onDisappear {
            authViewModel.clearMessages()
        }
    }

    // MARK: - Branding

    private var brandingSection: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(red: 0.14, green: 0.21, blue: 0.31))
                    .frame(width: 64, height: 64)
                Image(systemName: "book.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(.white)
            }
            Text("Reading App")
                .font(.largeTitle)
                .fontWeight(.bold)
                .foregroundStyle(AppTheme.primaryText)
            Text("Create your account")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText)
        }
    }

    // MARK: - Form

    private var formSection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "person")
                    .foregroundStyle(AppTheme.secondaryText)
                TextField("", text: $name, prompt: Text("Full Name").foregroundColor(AppTheme.secondaryText))
                    .foregroundColor(AppTheme.primaryText)
                    .autocorrectionDisabled()
            }
            .padding(14)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            HStack(spacing: 10) {
                Image(systemName: "envelope")
                    .foregroundStyle(AppTheme.secondaryText)
                TextField("", text: $email, prompt: Text("Email").foregroundColor(AppTheme.secondaryText))
                    .foregroundColor(AppTheme.primaryText)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }
            .padding(14)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            HStack(spacing: 10) {
                Image(systemName: "lock")
                    .foregroundStyle(AppTheme.secondaryText)
                Group {
                    if isPasswordVisible {
                        TextField("", text: $password, prompt: Text("Password").foregroundColor(AppTheme.secondaryText))
                            .foregroundColor(AppTheme.primaryText)
                    } else {
                        SecureField("", text: $password, prompt: Text("Password").foregroundColor(AppTheme.secondaryText))
                            .foregroundColor(AppTheme.primaryText)
                    }
                }
                Button {
                    isPasswordVisible.toggle()
                } label: {
                    Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }
            .padding(14)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            HStack(spacing: 10) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(AppTheme.secondaryText)
                SecureField("", text: $confirmPassword, prompt: Text("Confirm Password").foregroundColor(AppTheme.secondaryText))
                    .foregroundColor(AppTheme.primaryText)
            }
            .padding(14)
            .background(AppTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            if let error = authViewModel.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let status = authViewModel.statusMessage {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.green)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - Sign Up Button

    private var signUpButton: some View {
        Button {
            guard password == confirmPassword else {
                authViewModel.errorMessage = "Passwords do not match"
                return
            }
            Task { await authViewModel.signUp(name: name, email: email, password: password) }
        } label: {
            ZStack {
                Text("Create Account")
                    .font(.headline)
                    .opacity(authViewModel.isLoading ? 0 : 1)

                if authViewModel.isLoading {
                    ProgressView()
                        .tint(.white)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Color(red: 0.14, green: 0.21, blue: 0.31))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(
            authViewModel.isLoading
                || name.isEmpty
                || email.isEmpty
                || password.isEmpty
                || confirmPassword.isEmpty
        )
    }

    // MARK: - Divider

    private var orDivider: some View {
        HStack {
            Rectangle().fill(AppTheme.divider).frame(height: 1)
            Text("or")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText)
                .padding(.horizontal, 12)
            Rectangle().fill(AppTheme.divider).frame(height: 1)
        }
    }

    // MARK: - Sign In Link

    private var signInLink: some View {
        HStack(spacing: 4) {
            Text("Already have an account?")
                .foregroundStyle(AppTheme.secondaryText)
            Button("Sign In") {
                dismiss()
            }
            .fontWeight(.semibold)
            .foregroundStyle(Color(red: 0.14, green: 0.21, blue: 0.31))
        }
        .font(.subheadline)
    }
}

#Preview {
    NavigationStack {
        SignUpView()
            .environmentObject(AuthViewModel())
    }
}
