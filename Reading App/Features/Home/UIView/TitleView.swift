import SwiftUI

struct TitleView: View {
    var displayName: String?
    var email: String?
    var photoURL: URL?
    var unreadNotificationCount = 0
    var onNotifications: () -> Void = {}

    private var initial: String {
        let source = Self.firstName(displayName: displayName, email: email)
        return source?.first.map { String($0).uppercased() } ?? "K"
    }

    private var firstName: String {
        Self.firstName(displayName: displayName, email: email) ?? "Reader"
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            header(at: context.date)
        }
    }

    private func header(at date: Date) -> some View {
        HStack(spacing: 14) {
            AsyncImage(url: photoURL) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .scaledToFill()
                } else {
                    Text(initial)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(HomePalette.green)
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(Circle())
            .accessibilityLabel("Profile photo")

            VStack(alignment: .leading, spacing: 2) {
                Text(Self.greeting(at: date))
                    .font(.caption.weight(.medium))
                    .kerning(1.4)
                Text(firstName)
                    .font(.largeTitle.bold())
            }

            Spacer()

            Button(action: onNotifications) {
                Image(systemName: "bell")
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.surface, in: Circle())
                    .overlay(alignment: .topTrailing) {
                        if unreadNotificationCount > 0 {
                            Text(unreadNotificationCount > 99 ? "99+" : "\(unreadNotificationCount)")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(.red, in: Capsule())
                                .offset(x: 4, y: -4)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Notifications")
            .accessibilityValue("\(unreadNotificationCount) unread")
        }
        .foregroundStyle(AppTheme.primaryText)
        .padding(.horizontal)
    }

    static func greeting(at date: Date, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        if hour < 12 { return "GOOD MORNING" }
        if hour < 18 { return "GOOD AFTERNOON" }
        return "GOOD EVENING"
    }

    static func firstName(displayName: String?, email: String?) -> String? {
        let name = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let first = name.split(whereSeparator: \.isWhitespace).first {
            return String(first)
        }

        let emailName = email?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "@", maxSplits: 1)
            .first
            .map(String.init)
        return emailName?.isEmpty == false ? emailName : nil
    }
}

#Preview {
    TitleView(displayName: "Khojimurod Omonkulov")
}
