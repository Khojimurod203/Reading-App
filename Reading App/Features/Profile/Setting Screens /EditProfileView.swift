import FirebaseAuth
import PhotosUI
import SwiftUI
import UIKit

struct EditProfileView: View {
    @EnvironmentObject private var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var displayName = ""
    @State private var originalDisplayName = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var selectedPhotoData: Data?
    @State private var isPhotoMarkedForRemoval = false
    @State private var isSaving = false
    @State private var isUpdatingPhoto = false
    @State private var isShowingPhotoRemovalConfirmation = false
    @State private var message: String?
    @State private var isError = false

    private var normalizedDisplayName: String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        !isSaving
            && !isUpdatingPhoto
            && !normalizedDisplayName.isEmpty
            && (normalizedDisplayName != originalDisplayName
                || selectedPhotoData != nil
                || isPhotoMarkedForRemoval)
    }

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()

            if let user = authViewModel.currentUser {
                VStack(spacing: 0) {
                    EditProfileHeader(onBack: { dismiss() })
                    ScrollView {
                        VStack(spacing: 24) {
                            EditProfilePhotoSection(
                                displayName: displayName,
                                photoURL: isPhotoMarkedForRemoval ? nil : user.photoURL,
                                selectedPhotoData: selectedPhotoData,
                                selectedPhoto: $selectedPhoto,
                                isUpdating: isUpdatingPhoto,
                                canRemove: !isPhotoMarkedForRemoval && (user.photoURL != nil || selectedPhotoData != nil),
                                onRemove: { isShowingPhotoRemovalConfirmation = true }
                            )
                            EditProfileDetailsCard(
                                displayName: $displayName,
                                email: user.email ?? "Not available"
                            )
                            Text("Your email is tied to your account and can’t be changed here.")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.secondaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                            if let message {
                                EditProfileStatusMessage(message: message, isError: isError)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 28)
                        .padding(.bottom, 130)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
                .safeAreaInset(edge: .bottom) {
                    EditProfileSaveButton(
                        isEnabled: canSave,
                        isSaving: isSaving,
                        action: { Task { await saveProfile() } }
                    )
                }
            } else {
                ContentUnavailableView(
                    "Sign In Required",
                    systemImage: "person.crop.circle.badge.exclamationmark",
                    description: Text("Sign in before editing your profile.")
                )
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            let currentName = authViewModel.currentUser?.displayName ?? ""
            displayName = currentName
            originalDisplayName = currentName
        }
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            Task { await updatePhoto(from: item) }
        }
        .confirmationDialog(
            "Remove profile photo?",
            isPresented: $isShowingPhotoRemovalConfirmation,
            titleVisibility: .visible
        ) {
            Button("Remove Photo", role: .destructive) {
                markPhotoForRemoval()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your initials will be shown instead.")
        }
    }

    @MainActor
    private func saveProfile() async {
        guard let user = authViewModel.currentUser, canSave else { return }
        let nameChanged = normalizedDisplayName != originalDisplayName
        isSaving = true
        message = nil
        defer { isSaving = false }
        do {
            if nameChanged {
                let request = user.createProfileChangeRequest()
                request.displayName = normalizedDisplayName
                try await request.commitChanges()
            }
            if let selectedPhotoData {
                try await authViewModel.updateProfilePhoto(with: selectedPhotoData)
            } else if isPhotoMarkedForRemoval {
                try await authViewModel.removeProfilePhoto()
            } else if nameChanged {
                try await user.reload()
                authViewModel.refreshCurrentUser()
            }
            originalDisplayName = normalizedDisplayName
            displayName = normalizedDisplayName
            selectedPhoto = nil
            selectedPhotoData = nil
            isPhotoMarkedForRemoval = false
            message = "Your profile was updated."
            isError = false
        } catch {
            message = AuthenticationMessage.text(for: error)
            isError = true
        }
    }

    @MainActor
    private func updatePhoto(from item: PhotosPickerItem) async {
        isUpdatingPhoto = true
        message = nil
        defer {
            isUpdatingPhoto = false
            selectedPhoto = nil
        }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), UIImage(data: data) != nil else {
                throw ProfilePhotoError.invalidImage
            }
            selectedPhotoData = data
            isPhotoMarkedForRemoval = false
            message = nil
            isError = false
        } catch {
            selectedPhotoData = nil
            message = error.localizedDescription
            isError = true
        }
    }

    private func markPhotoForRemoval() {
        guard !isUpdatingPhoto else { return }
        selectedPhoto = nil
        selectedPhotoData = nil
        isPhotoMarkedForRemoval = true
        message = nil
        isError = false
    }
}

private struct EditProfileHeader: View {
    let onBack: () -> Void

    var body: some View {
        ZStack {
            Text("Edit Profile")
                .font(.title2.bold())
                .foregroundStyle(AppTheme.primaryText)
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.title3.bold())
                        .foregroundStyle(AppTheme.primaryText)
                        .frame(width: 52, height: 52)
                        .background(AppTheme.surface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

private struct EditProfilePhotoSection: View {
    let displayName: String
    let photoURL: URL?
    let selectedPhotoData: Data?
    @Binding var selectedPhoto: PhotosPickerItem?
    let isUpdating: Bool
    let canRemove: Bool
    let onRemove: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            ZStack(alignment: .bottomTrailing) {
                EditableProfilePhoto(
                    displayName: displayName,
                    photoURL: photoURL,
                    selectedPhotoData: selectedPhotoData
                )
                Image(systemName: "camera.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(Color(red: 0.10, green: 0.11, blue: 0.10), in: Circle())
                    .overlay(Circle().stroke(AppTheme.background, lineWidth: 4))
                    .accessibilityHidden(true)
            }

            ViewThatFits {
                HStack(spacing: 12) { photoActions }
                VStack(spacing: 12) { photoActions }
            }

            if isUpdating {
                ProgressView("Updating photo…")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
    }

    @ViewBuilder
    private var photoActions: some View {
        PhotosPicker(selection: $selectedPhoto, matching: .images) {
            Label("Change", systemImage: "photo")
                .font(.headline)
                .foregroundStyle(EditProfilePalette.green)
                .padding(.horizontal, 24)
                .frame(minHeight: 48)
                .background(AppTheme.surface, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isUpdating)

        Button(role: .destructive, action: onRemove) {
            Label("Remove", systemImage: "trash")
                .font(.headline)
                .foregroundStyle(Color.red)
                .padding(.horizontal, 24)
                .frame(minHeight: 48)
                .background(Color.red.opacity(0.10), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isUpdating || !canRemove)
    }
}

private struct EditProfileDetailsCard: View {
    @Binding var displayName: String
    let email: String

    var body: some View {
        VStack(spacing: 0) {
            EditProfileNameRow(displayName: $displayName)
            Divider().padding(.leading, 76)
            EditProfileEmailRow(email: email)
        }
        .padding(.horizontal, 16)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private struct EditProfileNameRow: View {
    @Binding var displayName: String

    var body: some View {
        HStack(spacing: 14) {
            EditProfileFieldIcon(systemName: "person.fill", isAccent: true)
            VStack(alignment: .leading, spacing: 3) {
                Text("FULL NAME")
                    .font(.caption.bold())
                    .foregroundStyle(EditProfilePalette.green)
                    .tracking(0.8)
                TextField("Full name", text: $displayName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .textContentType(.name)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
            }
        }
        .padding(.vertical, 16)
    }
}

private struct EditProfileEmailRow: View {
    let email: String

    var body: some View {
        HStack(spacing: 14) {
            EditProfileFieldIcon(systemName: "envelope", isAccent: false)
            VStack(alignment: .leading, spacing: 3) {
                Text("EMAIL")
                    .font(.caption.bold())
                    .foregroundStyle(AppTheme.secondaryText)
                    .tracking(0.8)
                Text(email)
                    .font(.body)
                    .foregroundStyle(AppTheme.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Image(systemName: "lock.fill")
                .foregroundStyle(AppTheme.secondaryText)
                .accessibilityLabel("Email cannot be changed")
        }
        .padding(.vertical, 16)
    }
}

private struct EditProfileFieldIcon: View {
    let systemName: String
    let isAccent: Bool

    var body: some View {
        Image(systemName: systemName)
            .font(.headline)
            .foregroundStyle(isAccent ? Color.white : AppTheme.secondaryText)
            .frame(width: 48, height: 48)
            .background(
                isAccent ? EditProfilePalette.green : AppTheme.subtleFill,
                in: RoundedRectangle(cornerRadius: 14)
            )
            .accessibilityHidden(true)
    }
}

private struct EditProfileStatusMessage: View {
    let message: String
    let isError: Bool

    var body: some View {
        Label(message, systemImage: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isError ? Color.red : AppTheme.accentText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                isError ? Color.red.opacity(0.10) : AppTheme.subtleFill,
                in: RoundedRectangle(cornerRadius: 14)
            )
    }
}

private struct EditProfileSaveButton: View {
    let isEnabled: Bool
    let isSaving: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isSaving { ProgressView().tint(.white) }
                Text("Save Changes").font(.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 54)
            .background(EditProfilePalette.green.opacity(isEnabled ? 1 : 0.38), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(AppTheme.background)
    }
}

private struct EditableProfilePhoto: View {
    let displayName: String
    let photoURL: URL?
    let selectedPhotoData: Data?

    private var initials: String {
        let value = displayName.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        return value.isEmpty ? "R" : value
    }

    var body: some View {
        Group {
            if let selectedPhotoData, let image = UIImage(data: selectedPhotoData) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                AsyncImage(url: photoURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Circle().fill(EditProfilePalette.green).overlay {
                            Text(initials)
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    }
                }
            }
        }
        .frame(width: 150, height: 150)
        .clipShape(Circle())
        .overlay(Circle().stroke(EditProfilePalette.green, lineWidth: 3))
        .overlay(Circle().inset(by: 7).stroke(AppTheme.background, lineWidth: 3))
        .accessibilityLabel("Profile photo")
    }
}

private enum EditProfilePalette {
    static let green = Color(red: 0.18, green: 0.42, blue: 0.31)
}

#Preview {
    NavigationStack {
        EditProfileView().environmentObject(AuthViewModel())
    }
}
