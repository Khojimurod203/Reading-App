import SwiftUI
import FirebaseAuth

struct ProfileView: View {
    @Binding var selectedTab: Int
    @EnvironmentObject private var authViewModel: AuthViewModel
    @Environment(AuthenticationGate.self) private var authenticationGate
    @Environment(HomeViewModel.self) private var library
    @State private var path: [ProfileRoute] = []
    @AppStorage("profile.yearlyBookGoal") private var yearlyBookGoal = 20

    private var displayName: String {
        authViewModel.currentUser?.displayName ?? "Guest Reader"
    }

    private var readerID: String {
        guard let userID = authViewModel.currentUser?.uid else {
            return "Guest mode"
        }
        return "ID: \(userID.prefix(12).uppercased())"
    }

    private var initials: String {
        let result = displayName
            .split(separator: " ")
            .prefix(2)
            .compactMap(\.first)
            .map(String.init)
            .joined()
            .uppercased()
        return result.isEmpty ? (authViewModel.isSignedIn ? "R" : "G") : result
    }

    private var finishedBooks: Int {
        library.books.filter {
            library.progress(for: $0.id)?.isFinished(totalPages: $0.totalPages) == true
        }.count
    }

    private var pagesReached: Int {
        library.books
            .filter { $0.format == .pdf }
            .reduce(0) { total, book in
                total + (library.progress(for: book.id)?.currentPage ?? 0)
            }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    ProfileHeader()

                    ProfileIdentityCard(
                        initials: initials,
                        name: displayName,
                        readerID: readerID,
                        photoURL: authViewModel.currentUser?.photoURL
                    )

                    ProfileReadingCard(
                        current: library.currentlyReading,
                        onRead: openCurrentBook
                    )

                    ProfileStatisticsGrid(
                        finishedBooks: finishedBooks,
                        pagesReached: pagesReached,
                        savedItems: library.notes.count,
                        libraryBooks: library.books.count
                    )

                    ProfileYearlyGoalCard(
                        year: Calendar.current.component(.year, from: .now),
                        finishedBooks: finishedBooks,
                        goal: $yearlyBookGoal
                    )

                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 110)
            }
            .background(ProfilePalette.background)
            .safeAreaPadding(.top, 8)
            .navigationBarHidden(true)
            .navigationDestination(for: ProfileRoute.self) { route in
                destination(for: route)
                    .toolbar(.hidden, for: .tabBar)
            }
            .sheet(
                isPresented: Binding(
                    get: { authenticationGate.shouldPresentProfileEditor },
                    set: { authenticationGate.shouldPresentProfileEditor = $0 }
                )
            ) {
                ProfileEditorView()
            }
            .sheet(
                isPresented: Binding(
                    get: { authenticationGate.shouldPresentPasswordEditor },
                    set: { authenticationGate.shouldPresentPasswordEditor = $0 }
                )
            ) {
                NavigationStack { ChangePasswordView() }
            }
            .sheet(
                isPresented: Binding(
                    get: { authenticationGate.shouldPresentSyncSettings },
                    set: { authenticationGate.shouldPresentSyncSettings = $0 }
                )
            ) {
                NavigationStack { SyncBackupView() }
            }
        }
    }

    private func openCurrentBook() {
        guard let book = library.currentlyReading?.book else { return }
        authenticationGate.perform(
            .read(book),
            isAuthenticated: authViewModel.isSignedIn
        )
    }

    @ViewBuilder
    private func destination(for route: ProfileRoute) -> some View {
        switch route {
        case .settings:
            SettingsView {
                path.removeAll()
                selectedTab = 0
            }
        case .darkMode:
            AppearanceView()
        case .fontSize:
            ReaderFontSizeView()
        case .goal:
            DailyGoalView()
        case .reminderDaily:
            DailyReminderView()
        case .summaryWeekly:
            WeeklySummaryView()
        case .profile:
            EditProfileView()
        case .password:
            ChangePasswordView()
        case .syncBackup:
            SyncBackupView()
        case .appVersion:
            AppVersionView()
        case .privacyPolicy:
            PrivacyPolicyView()
        case .termsOfService:
            TermsOfServiceView()
        }
    }
}

private enum ProfilePalette {
    static let background = AppTheme.background
    static let ink = AppTheme.primaryText
    static let muted = AppTheme.secondaryText
    static let green = Color(red: 0.18, green: 0.42, blue: 0.31)
    static let greenSoft = AppTheme.subtleFill
    static let track = AppTheme.subtleFill
}

private struct ProfileHeader: View {
    var body: some View {
        HStack {
            Text("Profile")
                .font(.largeTitle.bold())
                .foregroundStyle(ProfilePalette.ink)
            Spacer()
            NavigationLink(value: ProfileRoute.settings) {
                Image(systemName: "gearshape")
                    .font(.headline)
                    .foregroundStyle(ProfilePalette.ink)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.surface, in: Circle())
            }
            .accessibilityLabel("Settings")
        }
    }
}

private struct ProfileIdentityCard: View {
    let initials: String
    let name: String
    let readerID: String
    let photoURL: URL?

    var body: some View {
        HStack(spacing: 16) {
            ProfileAvatar(initials: initials, photoURL: photoURL)

            VStack(alignment: .leading, spacing: 3) {
                Text(name)
                    .font(.title3.bold())
                    .foregroundStyle(ProfilePalette.ink)
                    .lineLimit(2)

                Text(readerID)
                    .font(.caption)
                    .foregroundStyle(ProfilePalette.muted)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }
}

private struct ProfileAvatar: View {
    let initials: String
    let photoURL: URL?

    var body: some View {
        AsyncImage(url: photoURL) { phase in
            if let image = phase.image {
                image
                    .resizable()
                    .scaledToFill()
            } else {
                Circle()
                    .fill(ProfilePalette.green)
                    .overlay {
                        Text(initials)
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                    }
            }
        }
        .id(photoURL?.absoluteString ?? "profile-avatar-placeholder")
        .frame(width: 72, height: 72)
        .clipShape(Circle())
    }
}

private struct ProfileReadingCard: View {
    let current: (book: Book, progress: ReadingProgress)?
    let onRead: () -> Void

    @Environment(ReadingAnalytics.self) private var readingAnalytics
    @AppStorage("reading.dailyGoalMinutes") private var dailyGoalMinutes = 30

    private let weekdayLabels = ["M", "T", "W", "T", "F", "S", "S"]

    private var todayMinutes: Int {
        readingAnalytics.minutesRead(on: .now)
    }

    private var weeklyMinutes: [Int] {
        readingAnalytics.currentWeek().map(\.minutes)
    }

    private var currentStreak: Int {
        readingAnalytics.currentStreak(dailyGoalMinutes: dailyGoalMinutes)
    }

    private var goalDaysThisWeek: Int {
        readingAnalytics.goalDaysThisWeek(dailyGoalMinutes: dailyGoalMinutes)
    }

    private var goalProgress: Double {
        guard dailyGoalMinutes > 0 else { return 0 }
        return min(Double(todayMinutes) / Double(dailyGoalMinutes), 1)
    }

    private var remainingMinutes: Int {
        max(dailyGoalMinutes - todayMinutes, 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .center, spacing: 20) {
                dailyProgressRing

                VStack(alignment: .leading, spacing: 7) {
                    Text("TODAY")
                        .font(.caption.bold())
                        .kerning(1.8)
                        .foregroundStyle(AppTheme.accentText)

                    Text(todayHeadline)
                        .font(.title2.bold())
                        .foregroundStyle(ProfilePalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(activitySummary)
                        .font(.subheadline)
                        .foregroundStyle(ProfilePalette.muted)

                    if current != nil {
                        Button(action: onRead) {
                            Label("Read now", systemImage: "play.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 22)
                                .frame(height: 44)
                                .background(ProfilePalette.green, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text("This week")
                        .font(.title3.bold())
                        .foregroundStyle(ProfilePalette.ink)
                    Spacer()
                    Menu {
                        Picker("Daily reading goal", selection: $dailyGoalMinutes) {
                            Text("10 minutes").tag(10)
                            Text("15 minutes").tag(15)
                            Text("20 minutes").tag(20)
                            Text("30 minutes").tag(30)
                            Text("45 minutes").tag(45)
                            Text("60 minutes").tag(60)
                        }
                    } label: {
                        Label(
                            "Goal: \(dailyGoalMinutes) min",
                            systemImage: "chevron.up.chevron.down"
                        )
                        .font(.subheadline.bold())
                        .foregroundStyle(AppTheme.accentText)
                    }
                    .accessibilityHint("Changes your daily reading goal")
                }

                weeklyChart

                HStack(spacing: 18) {
                    chartLegend(color: ProfilePalette.green, title: "Goal reached")
                    chartLegend(color: ProfilePalette.green.opacity(0.45), title: "Read")
                    chartLegend(color: ProfilePalette.track, title: "No reading")
                }
                .font(.caption)
                .foregroundStyle(ProfilePalette.muted)
            }
        }
        .padding(20)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 22))
    }

    private var dailyProgressRing: some View {
        ZStack {
            Circle()
                .stroke(ProfilePalette.track, lineWidth: 10)
            Circle()
                .trim(from: 0, to: goalProgress)
                .stroke(
                    ProfilePalette.green,
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            VStack(spacing: 0) {
                Text("\(todayMinutes)")
                    .font(.system(.title, design: .rounded, weight: .bold))
                Text("of \(dailyGoalMinutes) min")
                    .font(.caption)
                    .foregroundStyle(ProfilePalette.muted)
            }
        }
        .frame(width: 112, height: 112)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today, \(todayMinutes) of \(dailyGoalMinutes) reading minutes")
    }

    private var weeklyChart: some View {
        HStack(alignment: .bottom, spacing: 12) {
            ForEach(Array(weeklyMinutes.enumerated()), id: \.offset) { index, minutes in
                VStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(barColor(for: minutes))
                        .frame(height: barHeight(for: minutes))
                        .overlay {
                            if index == weeklyMinutes.indices.last {
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(ProfilePalette.ink, lineWidth: 2)
                                    .padding(-4)
                            }
                        }

                    Text(weekdayLabels[index])
                        .font(.caption.bold())
                        .foregroundStyle(
                            index == weeklyMinutes.indices.last
                                ? ProfilePalette.ink
                                : ProfilePalette.muted
                        )
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(weekdayLabels[index]), \(minutes) minutes read")
            }
        }
        .frame(height: 116, alignment: .bottom)
        .overlay(alignment: .topTrailing) {
            Text("\(dailyGoalMinutes) min")
                .font(.caption.bold())
                .foregroundStyle(ProfilePalette.muted)
                .padding(.top, 12)
        }
    }

    private var todayHeadline: String {
        remainingMinutes == 0
            ? "Daily goal reached"
            : "\(remainingMinutes) minutes to reach your goal"
    }

    private var activitySummary: String {
        if currentStreak > 0 {
            return "\(currentStreak)-day streak · \(goalDaysThisWeek) goal days this week"
        }
        if todayMinutes > 0 {
            return "\(todayMinutes) minutes read today · keep going"
        }
        return "Start reading to build your streak"
    }

    private func barHeight(for minutes: Int) -> CGFloat {
        guard dailyGoalMinutes > 0, minutes > 0 else { return 8 }
        return max(18, min(CGFloat(minutes) / CGFloat(dailyGoalMinutes), 1) * 78)
    }

    private func barColor(for minutes: Int) -> Color {
        if minutes >= dailyGoalMinutes {
            return ProfilePalette.green
        }
        if minutes > 0 {
            return ProfilePalette.green.opacity(0.45)
        }
        return ProfilePalette.track
    }

    private func chartLegend(color: Color, title: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(width: 12, height: 12)
            Text(title)
        }
    }
}

private struct ProfileStatisticsGrid: View {
    let finishedBooks: Int
    let pagesReached: Int
    let savedItems: Int
    let libraryBooks: Int

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ProfileStatCard(
                icon: "checkmark",
                iconColor: ProfilePalette.green,
                iconBackground: ProfilePalette.greenSoft,
                value: "\(finishedBooks)",
                label: "Books finished"
            )
            ProfileStatCard(
                icon: "book.pages",
                iconColor: Color(red: 0.14, green: 0.28, blue: 0.48),
                iconBackground: Color(red: 0.89, green: 0.93, blue: 0.97),
                value: pagesReached.formatted(),
                label: "PDF pages reached"
            )
            ProfileStatCard(
                icon: "highlighter",
                iconColor: Color(red: 0.43, green: 0.33, blue: 0.06),
                iconBackground: Color(red: 0.97, green: 0.89, blue: 0.63),
                value: "\(savedItems)",
                label: "Saved items"
            )
            ProfileStatCard(
                icon: "books.vertical",
                iconColor: Color(red: 0.35, green: 0.23, blue: 0.47),
                iconBackground: Color(red: 0.93, green: 0.89, blue: 0.95),
                value: "\(libraryBooks)",
                label: "Books in library"
            )
        }
    }
}

private struct ProfileStatCard: View {
    let icon: String
    let iconColor: Color
    let iconBackground: Color
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: icon)
                .font(.subheadline.bold())
                .foregroundStyle(iconColor)
                .frame(width: 34, height: 34)
                .background(iconBackground, in: RoundedRectangle(cornerRadius: 10))
                .padding(.bottom, 5)

            Text(value)
                .font(.title2.bold())
                .foregroundStyle(ProfilePalette.ink)

            Text(label)
                .font(.caption)
                .foregroundStyle(ProfilePalette.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct ProfileYearlyGoalCard: View {
    let year: Int
    let finishedBooks: Int
    @Binding var goal: Int
    @State private var showsGoalEditor = false

    private var progress: Double {
        guard goal > 0 else { return 0 }
        return min(Double(finishedBooks) / Double(goal), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(verbatim: "\(String(format: "%04d", year)) goal")
                    .font(.headline)
                Spacer()
                Button("Edit goal") {
                    showsGoalEditor = true
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.accentText)
            }

            Text("\(finishedBooks) of \(goal) books finished")
                .font(.caption)
                .foregroundStyle(ProfilePalette.muted)

            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<min(goal, 30), id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(index < finishedBooks ? spineColor(index) : Color.clear)
                        .overlay {
                            if index >= finishedBooks {
                                RoundedRectangle(cornerRadius: 3)
                                    .stroke(
                                        ProfilePalette.muted.opacity(0.32),
                                        style: StrokeStyle(lineWidth: 1, dash: [3])
                                    )
                            }
                        }
                        .frame(height: CGFloat(36 + ((index * 7) % 17)))
                }
            }
            .frame(height: 54, alignment: .bottom)

            ProgressView(value: progress)
                .tint(ProfilePalette.green)

            Text(goalMessage)
                .font(.caption)
                .foregroundStyle(ProfilePalette.muted)
        }
        .padding(18)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 22))
        .sheet(isPresented: $showsGoalEditor) {
            ProfileGoalEditor(goal: $goal, year: year)
                .presentationDetents([.height(430)])
                .presentationDragIndicator(.visible)
        }
    }

    private var goalMessage: String {
        let remaining = max(goal - finishedBooks, 0)
        return remaining == 0
            ? "Goal reached. Anything more is a bonus."
            : "\(remaining) \(remaining == 1 ? "book" : "books") to go."
    }

    private func spineColor(_ index: Int) -> Color {
        let colors = [
            ProfilePalette.green,
            Color(red: 0.18, green: 0.22, blue: 0.33),
            Color(red: 0.45, green: 0.28, blue: 0.23),
            Color(red: 0.35, green: 0.29, blue: 0.42)
        ]
        return colors[index % colors.count]
    }
}

private struct ProfileGoalEditor: View {
    @Binding var goal: Int
    let year: Int
    @Environment(\.dismiss) private var dismiss
    @State private var draftGoal: Int

    private let presets = [12, 20, 30, 52]

    init(goal: Binding<Int>, year: Int) {
        _goal = goal
        self.year = year
        _draftGoal = State(initialValue: goal.wrappedValue)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: "\(String(format: "%04d", year)) reading goal")
                        .font(.title.bold())
                        .foregroundStyle(ProfilePalette.ink)

                    Text("How many books do you want to finish this year? Books count when you reach the end or mark them as finished.")
                        .font(.body)
                        .foregroundStyle(ProfilePalette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 0) {
                    Button {
                        draftGoal = max(draftGoal - 1, 1)
                    } label: {
                        Image(systemName: "minus")
                            .font(.title2.bold())
                            .frame(width: 76, height: 76)
                            .background(AppTheme.surface, in: Circle())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    VStack(spacing: 2) {
                        Text("\(draftGoal)")
                            .font(.system(size: 52, weight: .bold))
                        Text("books")
                            .font(.title3)
                            .foregroundStyle(ProfilePalette.muted)
                    }
                    .frame(minWidth: 110)

                    Spacer()

                    Button {
                        draftGoal = min(draftGoal + 1, 200)
                    } label: {
                        Image(systemName: "plus")
                            .font(.title2.bold())
                            .frame(width: 76, height: 76)
                            .background(AppTheme.surface, in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(ProfilePalette.ink)

                HStack(spacing: 10) {
                    ForEach(presets, id: \.self) { preset in
                        Button {
                            draftGoal = preset
                        } label: {
                            VStack(spacing: 4) {
                                Text("\(preset)")
                                    .font(.title3.bold())
                                Text(presetLabel(preset))
                                    .font(.caption)
                                    .foregroundStyle(ProfilePalette.muted)
                            }
                            .foregroundStyle(ProfilePalette.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 76)
                            .background(
                                draftGoal == preset ? ProfilePalette.greenSoft : AppTheme.surface,
                                in: RoundedRectangle(cornerRadius: 18)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 18)
                                    .stroke(
                                        draftGoal == preset
                                            ? ProfilePalette.green
                                            : Color.clear,
                                        lineWidth: 2
                                    )
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(draftGoal == preset ? .isSelected : [])
                    }
                }

                Button {
                    goal = draftGoal
                    dismiss()
                } label: {
                    Text("Save goal")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                }
                    .foregroundStyle(.white)
                    .background(ProfilePalette.green, in: Capsule())
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 35)
            .padding(.bottom, 35)
        }
        .background(ProfilePalette.background)
    }

    private func presetLabel(_ preset: Int) -> String {
        switch preset {
        case 12:
            "1 a month"
        case 52:
            "1 a week"
        default:
            "books"
        }
    }
}

private struct ProfileEditorView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Profile Editor",
                systemImage: "person.crop.circle",
                description: Text("Profile editing will be available here.")
            )
            .navigationTitle("Edit Profile")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

#Preview {
    ProfileView(selectedTab: .constant(4))
        .environmentObject(AuthViewModel())
        .environment(AuthenticationGate())
        .environment(HomeViewModel())
        .environment(ReadingAnalytics())
}
