import SwiftUI
import FirebaseAuth

struct HomeView: View {
    @Environment(HomeViewModel.self) private var viewModel
    @Environment(AuthenticationGate.self) private var authenticationGate
    @Environment(InAppNotificationStore.self) private var notificationStore
    @Environment(ReadingAnalytics.self) private var readingAnalytics
    @EnvironmentObject private var authViewModel: AuthViewModel
    @State private var searchText = ""
    @State private var showsNotifications = false
    @AppStorage("reading.dailyGoalMinutes") private var dailyGoalMinutes = 30
    @Binding var selectedTab: Int

    init(selectedTab: Binding<Int> = .constant(0)) {
        _selectedTab = selectedTab
    }

    private var normalizedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var searchResults: [Book] {
        viewModel.filteredBooks(
            searchText: normalizedSearchText,
            format: nil,
            finishedOnly: false
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        TitleView(
                            displayName: authViewModel.currentUser?.displayName,
                            email: authViewModel.currentUser?.email,
                            photoURL: authViewModel.currentUser?.photoURL,
                            unreadNotificationCount: notificationStore.unreadCount,
                            onNotifications: { showsNotifications = true }
                        )
                        HomeSearchBar(searchText: $searchText)

                        if normalizedSearchText.isEmpty {
                            if viewModel.books.isEmpty {
                                StartShelfCard(
                                    onImport: {
                                        selectedTab = 2
                                        authenticationGate.perform(
                                            .importDocument,
                                            isAuthenticated: authViewModel.isSignedIn
                                        )
                                    },
                                    onBrowse: { selectedTab = 1 }
                                )
                            } else {
                                ContinueReadingCard()
                            }
                            RecommendedBooksView(onBrowse: { selectedTab = 1 })
                            RecentlyImportedView(onImport: {
                                selectedTab = 2
                                authenticationGate.perform(
                                    .importDocument,
                                    isAuthenticated: authViewModel.isSignedIn
                                )
                            })
                        } else {
                            HomeSearchResultsView(books: searchResults) { book in
                                authenticationGate.perform(
                                    .read(book),
                                    isAuthenticated: authViewModel.isSignedIn
                                )
                            }
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                    .foregroundStyle(AppTheme.primaryText)
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(isPresented: $showsNotifications) {
                NotificationsView()
                    .toolbar(.hidden, for: .tabBar)
            }
        }
        
        .task(id: authViewModel.currentUser?.uid) {
            guard authViewModel.isSignedIn else { return }
            await notificationStore.syncDeliveredSystemNotifications()
            addGoalNotificationIfNeeded()
        }
        .onChange(of: readingAnalytics.sessions.count) {
            addGoalNotificationIfNeeded()
        }
    }

    private func addGoalNotificationIfNeeded() {
        guard authViewModel.isSignedIn else { return }
        notificationStore.addGoalAchievement(
            minutes: readingAnalytics.minutesRead(on: .now),
            goal: dailyGoalMinutes
        )
    }
}

private struct StartShelfCard: View {
    let onImport: () -> Void
    let onBrowse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: "book.pages")
                    .font(.title2)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Start your shelf")
                        .font(.title3.bold())
                    Text("Import your own files or pick a free book.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.82))
                }
            }

            HStack(spacing: 10) {
                Button(action: onImport) {
                    Label("Import file", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(HomePillButtonStyle(background: .white, foreground: HomePalette.green))

                Button(action: onBrowse) {
                    Text("Browse books")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(HomePillButtonStyle(background: .white.opacity(0.92), foreground: HomePalette.green))
            }
        }
        .foregroundStyle(.white)
        .padding(20)
        .background(HomePalette.green, in: RoundedRectangle(cornerRadius: 22))
        .padding(.horizontal)
    }
}

private struct HomePillButtonStyle: ButtonStyle {
    let background: Color
    let foreground: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.bold())
            .foregroundStyle(foreground)
            .padding(.vertical, 13)
            .background(background.opacity(configuration.isPressed ? 0.75 : 1), in: Capsule())
    }
}

enum HomePalette {
    static let green = Color(red: 0.18, green: 0.42, blue: 0.31)
}

#Preview {
    HomeView()
        .environment(HomeViewModel())
        .environment(AuthenticationGate())
        .environmentObject(AuthViewModel())
}
