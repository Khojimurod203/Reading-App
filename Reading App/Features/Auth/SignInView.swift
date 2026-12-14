import SwiftUI

struct SignInView: View {
    let message: String?
    let showsCloseButton: Bool

    @EnvironmentObject var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var password = ""
    @State private var isPasswordVisible = false
    @State private var goToSignUp = false

    init(message: String? = nil, showsCloseButton: Bool = false) {
        self.message = message
        self.showsCloseButton = showsCloseButton
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 28) {
                        brandingSection
                        if let message {
                            Text(message)
                                .font(.subheadline)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(AppTheme.secondaryText)
                        }
                        formSection
                        signInButton
                        orDivider
                        SocialSignInButtons(mode: .signIn)
                        signUpLink
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 60)
                    .padding(.bottom, 40)
                }
            }
            .navigationBarHidden(true)
            .overlay(alignment: .topTrailing) {
                if showsCloseButton {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .foregroundStyle(AppTheme.primaryText)
                            .frame(width: 44, height: 44)
                            .background(AppTheme.surface, in: Circle())
                    }
                    .accessibilityLabel("Close")
                    .padding()
                }
            }
            .navigationDestination(isPresented: $goToSignUp) {
                SignUpView()
                    .environmentObject(authViewModel)
            }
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
            Text("Welcome back")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText)
        }
    }

    // MARK: - Form

    private var formSection: some View {
        VStack(spacing: 12) {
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

            HStack {
                Spacer()
                Button("Forgot password?") {
                    Task { await authViewModel.sendPasswordReset(email: email) }
                }
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText)
                    .disabled(authViewModel.isLoading)
            }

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

    // MARK: - Sign In Button

    private var signInButton: some View {
        Button {
            Task { await authViewModel.signIn(email: email, password: password) }
        } label: {
            Group {
                if authViewModel.isLoading {
                    ProgressView().tint(.white)
                } else {
                    Text("Sign In").font(.headline)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Color(red: 0.14, green: 0.21, blue: 0.31))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .disabled(authViewModel.isLoading || email.isEmpty || password.isEmpty)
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

    // MARK: - Social


    // MARK: - Sign Up Link

    private var signUpLink: some View {
        HStack(spacing: 4) {
            Text("Don't have an account?")
                .foregroundStyle(AppTheme.secondaryText)
            Button("Sign Up") {
                authViewModel.clearMessages()
                goToSignUp = true
            }
            .fontWeight(.semibold)
            .foregroundStyle(Color(red: 0.14, green: 0.21, blue: 0.31))
        }
        .font(.subheadline)
    }
}

#Preview {
    SignInView()
        .environmentObject(AuthViewModel())
}
