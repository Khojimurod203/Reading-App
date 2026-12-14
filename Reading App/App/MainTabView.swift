import SwiftUI
import FirebaseAuth

@MainActor
@Observable
final class AuthenticationGate {
    struct ReadingRequest: Identifiable {
        let id = UUID()
        let book: Book
        let page: Int?
        let locatorJSON: String?
        let note: BookNote?
    }

    enum PendingAction {
        case read(Book)
        case readNote(Book, BookNote)
        case importDocument
        case createNote
        case downloadCatalogBook
        case editProfile
        case changePassword
        case syncAndBackup
        
    }

    var isShowingAuthentication = false
    var authenticationReason = "Sign in to continue."
    var presentedReadingRequest: ReadingRequest?
    var shouldPresentImporter = false
    var shouldPresentNoteComposer = false
    var shouldPresentProfileEditor = false
    var shouldPresentPasswordEditor = false
    var shouldPresentSyncSettings = false
    var catalogDownloadResumeToken = 0

    private var pendingAction: PendingAction?

    func perform(_ action: PendingAction, isAuthenticated: Bool) {
        if isAuthenticated || !requiresAuthentication(action) {
            complete(action)
        } else {
            pendingAction = action
            authenticationReason = reason(for: action)
            isShowingAuthentication = true
        }
    }

    private func requiresAuthentication(_ action: PendingAction) -> Bool {
        true
    }

    func requestAuthentication(reason: String = "Sign in to continue.") {
        pendingAction = nil
        authenticationReason = reason
        isShowingAuthentication = true
    }

    func authenticationDidComplete() {
        isShowingAuthentication = false
        guard let pendingAction else { return }
        self.pendingAction = nil
        complete(pendingAction)
    }

    func enterSignedOutMode() {
        pendingAction = nil
        isShowingAuthentication = false
        presentedReadingRequest = nil
        shouldPresentImporter = false
        shouldPresentNoteComposer = false
        shouldPresentProfileEditor = false
        shouldPresentPasswordEditor = false
        shouldPresentSyncSettings = false
    }

    private func complete(_ action: PendingAction) {
        switch action {
        case .read(let book):
            presentedReadingRequest = ReadingRequest(
                book: book,
                page: nil,
                locatorJSON: nil,
                note: nil
            )
        case .readNote(let book, let note):
            presentedReadingRequest = ReadingRequest(
                book: book,
                page: note.page,
                locatorJSON: note.locatorJSON,
                note: note
            )
        case .importDocument:
            shouldPresentImporter = true
        case .createNote:
            shouldPresentNoteComposer = true
        case .downloadCatalogBook:
            catalogDownloadResumeToken += 1
        case .editProfile:
            shouldPresentProfileEditor = true
        case .changePassword:
            shouldPresentPasswordEditor = true
        case .syncAndBackup:
            shouldPresentSyncSettings = true
        }
    }

    private func reason(for action: PendingAction) -> String {
        switch action {
        case .read, .readNote:
            "Sign in to read books and save your progress."
        case .importDocument:
            "Sign in to import documents into your library."
        case .createNote:
            "Sign in to create and sync notes."
        case .downloadCatalogBook:
            "Sign in to download this book and keep it in your library."
        case .editProfile:
            "Sign in to edit your profile."
        case .changePassword:
            "Sign in to change your password."
        case .syncAndBackup:
            "Sign in to sync and back up your library."
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject private var authViewModel: AuthViewModel
    @State private var library = HomeViewModel()
    @State private var readingAnalytics = ReadingAnalytics()
    @State private var authenticationGate = AuthenticationGate()
    @State private var notificationStore = InAppNotificationStore()
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Home", systemImage: "house.fill")
                }
                .tag(0)

            DiscoverView()
                .tabItem {
                    Label("Discover", systemImage: "safari")
                }
                .tag(1)

            LibraryView()
                .tabItem {
                    Label("Library", systemImage: "books.vertical.fill")
                }
                .tag(2)

            NotesView()
                .tabItem {
                    Label("Notes", systemImage: "note.text")
                }
                .tag(3)

            ProfileView(selectedTab: $selectedTab)
                .tabItem {
                    Label("Profile", systemImage: "person.fill")
                }
                .tag(4)
        }
        .environment(library)
        .environment(readingAnalytics)
        .environment(authenticationGate)
        .environment(notificationStore)
        .task(id: authViewModel.currentUser?.uid) {
            if let userID = authViewModel.currentUser?.uid {
                notificationStore.switchOwner(to: userID)
                readingAnalytics.switchOwner(to: userID)
                await library.loadUserLibrary(userID: userID)
                if authenticationGate.isShowingAuthentication {
                    authenticationGate.authenticationDidComplete()
                }
            } else {
                notificationStore.enterSignedOutMode()
                authenticationGate.enterSignedOutMode()
                library.enterSignedOutMode()
                readingAnalytics.enterSignedOutMode()
            }
        }
        .fullScreenCover(isPresented: $authenticationGate.isShowingAuthentication) {
            SignInView(
                message: authenticationGate.authenticationReason,
                showsCloseButton: true
            )
            .environmentObject(authViewModel)
        }
        .fullScreenCover(item: $authenticationGate.presentedReadingRequest) { request in
            let book = request.book
            if book.format == .pdf {
                DocumentReaderView(
                    book: book,
                    initialPage: request.page
                        ?? library.progress(for: book.id)?.currentPage
                        ?? 1,
                    focusedNote: request.note
                )
                .environment(library)
                .environment(readingAnalytics)
            } else {
                EPUBReaderView(
                    book: book,
                    library: library,
                    initialLocatorJSON: request.locatorJSON,
                    focusedNoteID: request.note?.id
                )
                .environment(readingAnalytics)
            }
        }
        .alert(
            "Library Sync",
            isPresented: Binding(
                get: { library.libraryErrorMessage != nil },
                set: { if !$0 { library.clearLibraryError() } }
            )
        ) {
            Button("OK", role: .cancel) {
                library.clearLibraryError()
            }
        } message: {
            Text(library.libraryErrorMessage ?? "")
        }
    }
}

#Preview {
    MainTabView()
        .environmentObject(AuthViewModel())
}
