import SwiftUI
import FirebaseAuth

struct ChangePasswordView: View {
    @EnvironmentObject private var authViewModel: AuthViewModel

    @State private var isSending = false
    @State private var message: String?
    @State private var isError = false

    var body: some View {
        SettingsPage(title: "Change Password") {
            if let email = authViewModel.currentUser?.email {
                Section {
                    LabeledContent("Account", value: email)
                } header: {
                    Text("Password reset")
                } footer: {
                    Text("For security, a password-reset link will be sent to your email address.")
                }

                Section {
                    Button {
                        Task { await sendReset(to: email) }
                    } label: {
                        HStack {
                            Text("Send Reset Email")
                            Spacer()
                            if isSending {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isSending)
                }

                if let message {
                    Section {
                        Label(message, systemImage: isError ? "exclamationmark.triangle" : "envelope.badge")
                            .foregroundStyle(isError ? .red : .green)
                    }
                }
            } else {
                ContentUnavailableView(
                    "Password Reset Unavailable",
                    systemImage: "key.slash",
                    description: Text("Sign in with an email and password account to reset your password.")
                )
            }
        }
    }

    private func sendReset(to email: String) async {
        isSending = true
        message = nil

        do {
            try await Auth.auth().sendPasswordReset(withEmail: email)
            message = "Check your inbox for a password-reset link."
            isError = false
        } catch {
            message = error.localizedDescription
            isError = true
        }

        isSending = false
    }
}

#Preview {
    NavigationStack {
        ChangePasswordView()
            .environmentObject(AuthViewModel())
    }
}
