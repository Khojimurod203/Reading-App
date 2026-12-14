import SwiftUI

struct NotificationsView: View {
    @Environment(InAppNotificationStore.self) private var store

    var body: some View {
        ZStack {
            AppTheme.background
                .ignoresSafeArea()

            if store.notifications.isEmpty {
                ContentUnavailableView(
                    "No Notifications",
                    systemImage: "bell.slash",
                    description: Text("Reading reminders, completed goals, summaries, and downloads will appear here.")
                )
                .foregroundStyle(AppTheme.primaryText)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        ForEach(store.notifications) { notification in
                            NotificationRow(notification: notification)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if store.unreadCount > 0 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Mark All Read") {
                        store.markAllRead()
                    }
                }
            }
        }
        .task {
            await store.syncDeliveredSystemNotifications()
        }
    }
}

private struct NotificationRow: View {
    @Environment(InAppNotificationStore.self) private var store
    let notification: InAppNotification

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
                Image(systemName: notification.kind.systemImage)
                    .font(.headline)
                    .foregroundStyle(HomePalette.green)
                    .frame(width: 42, height: 42)
                    .background(HomePalette.green.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(notification.title)
                            .font(.headline)
                            .foregroundStyle(AppTheme.primaryText)
                        if !notification.isRead {
                            Circle()
                                .fill(HomePalette.green)
                                .frame(width: 8, height: 8)
                                .accessibilityLabel("Unread")
                        }
                    }

                    Text(notification.message)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText)
                        .multilineTextAlignment(.leading)

                    Text(notification.createdAt, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText.opacity(0.8))
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(role: .destructive) {
                    store.delete(notification.id)
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.red.opacity(0.75))
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete notification")
        }
        .padding(16)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
        .opacity(notification.isRead ? 0.78 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .onTapGesture {
            store.markRead(notification.id)
        }
        .accessibilityAction(named: "Mark as read") {
            store.markRead(notification.id)
        }
        .accessibilityHint("Marks this notification as read")
    }
}

#Preview {
    NavigationStack {
        NotificationsView()
            .environment(InAppNotificationStore())
    }
}
