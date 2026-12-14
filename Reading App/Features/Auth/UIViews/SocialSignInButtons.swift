import SwiftUI
import AuthenticationServices

struct SocialSignInButtons: View {
    enum Mode {
        case signIn
        case signUp
    }

    @EnvironmentObject private var authViewModel: AuthViewModel

    let mode: Mode

    private var googleButtonTitle: String {
        switch mode {
        case .signIn:
            "Sign in with Google"
        case .signUp:
            "Sign up with Google"
        }
    }

    private var appleButtonLabel: SignInWithAppleButton.Label {
        mode == .signIn ? .signIn : .signUp
    }

    var body: some View {
        VStack(spacing: 12) {
            SignInWithAppleButton(appleButtonLabel) { request in
                request.requestedScopes = [.fullName, .email]
                request.nonce = authViewModel.prepareAppleSignIn()
            } onCompletion: { result in
                Task { await authViewModel.handleAppleSignIn(result: result) }
            }
            .signInWithAppleButtonStyle(.black)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .disabled(authViewModel.isLoading)

            Button {
                Task { await authViewModel.signInWithGoogle() }
            } label: {
                ZStack {
                    HStack {
                        Image("google")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)

                        Text(googleButtonTitle)
                            .font(.headline)
                    }
                    .opacity(authViewModel.isLoading ? 0 : 1)

                    if authViewModel.isLoading {
                        ProgressView()
                            .tint(.black)
                    }
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Color.black.opacity(0.18), lineWidth: 1)
                }
            }
            .buttonStyle(.plain)
            .disabled(authViewModel.isLoading)
        }
    }
}

#Preview {
    SocialSignInButtons(mode: .signIn)
        .environmentObject(AuthViewModel())
}
