import Foundation
import Observation
import UserNotifications

struct InAppNotification: Identifiable, Codable, Equatable {
    enum Kind: String, Codable {
        case reminder
        case weeklySummary
        case readingGoal
        case download

        var systemImage: String {
            switch self {
            case .reminder: "bell.fill"
            case .weeklySummary: "chart.bar.fill"
            case .readingGoal: "flag.fill"
            case .download: "arrow.down.circle.fill"
            }
        }
    }

    let id: UUID
    let sourceID: String
    let title: String
    let message: String
    let kind: Kind
    let createdAt: Date
    var isRead: Bool

    init(
        id: UUID = UUID(),
        sourceID: String,
        title: String,
        message: String,
        kind: Kind,
        createdAt: Date = .now,
        isRead: Bool = false
    ) {
        self.id = id
        self.sourceID = sourceID
        self.title = title
        self.message = message
        self.kind = kind
        self.createdAt = createdAt
        self.isRead = isRead
    }
}

@MainActor
@Observable
final class InAppNotificationStore {
    private(set) var notifications: [InAppNotification] = []

    private let defaults: UserDefaults
    private var ownerID = "signed-out"
    private var storageKey = "inAppNotifications.signed-out"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var unreadCount: Int {
        notifications.lazy.filter { !$0.isRead }.count
    }

    func switchOwner(to ownerID: String) {
        guard self.ownerID != ownerID else { return }
        self.ownerID = ownerID
        storageKey = "inAppNotifications.\(ownerID)"
        load()
        addWelcomeNotificationIfNeeded(for: ownerID)
    }

    func enterSignedOutMode() {
        ownerID = "signed-out"
        storageKey = "inAppNotifications.signed-out"
        notifications = []
    }

    func add(
        sourceID: String,
        title: String,
        message: String,
        kind: InAppNotification.Kind,
        createdAt: Date = .now
    ) {
        guard !notifications.contains(where: { $0.sourceID == sourceID }) else { return }
        notifications.insert(InAppNotification(
            sourceID: sourceID,
            title: title,
            message: message,
            kind: kind,
            createdAt: createdAt
        ), at: 0)
        save()
    }

    func markRead(_ id: InAppNotification.ID) {
        guard let index = notifications.firstIndex(where: { $0.id == id }),
              !notifications[index].isRead else { return }
        notifications[index].isRead = true
        save()
    }

    func markAllRead() {
        guard notifications.contains(where: { !$0.isRead }) else { return }
        for index in notifications.indices {
            notifications[index].isRead = true
        }
        save()
    }

    func delete(_ id: InAppNotification.ID) {
        notifications.removeAll { $0.id == id }
        save()
    }

    func addGoalAchievement(minutes: Int, goal: Int, date: Date = .now, calendar: Calendar = .autoupdatingCurrent) {
        guard goal > 0, minutes >= goal else { return }
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let sourceID = "goal-\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
        add(
            sourceID: sourceID,
            title: "Daily goal reached",
            message: "You read for \(minutes) minutes today and completed your \(goal)-minute goal.",
            kind: .readingGoal,
            createdAt: date
        )
    }

    func syncDeliveredSystemNotifications() async {
        let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
        for notification in delivered {
            let request = notification.request
            let kind: InAppNotification.Kind
            switch request.identifier {
            case NotificationSettingsService.dailyIdentifier:
                kind = .reminder
            case NotificationSettingsService.weeklyIdentifier:
                kind = .weeklySummary
            default:
                continue
            }

            add(
                sourceID: "system-\(request.identifier)-\(notification.date.timeIntervalSince1970)",
                title: request.content.title,
                message: request.content.body,
                kind: kind,
                createdAt: notification.date
            )
        }
    }

    private func load() {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([InAppNotification].self, from: data) else {
            notifications = []
            return
        }
        notifications = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(notifications) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private func addWelcomeNotificationIfNeeded(for ownerID: String) {
        let welcomeKey = "inAppNotifications.didWelcome.\(ownerID)"
        guard !defaults.bool(forKey: welcomeKey) else { return }

        add(
            sourceID: "welcome",
            title: String(localized: "Welcome to Reading App"),
            message: String(localized: "Your reading reminders, completed goals, weekly summaries, and downloads will appear here."),
            kind: .reminder
        )
        defaults.set(true, forKey: welcomeKey)
    }
}
