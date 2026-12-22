import Foundation
import UserNotifications

/// "You haven't read today" reminders at 6 PM and 8 PM, only on days with nothing logged.
/// They are scheduled one day at a time for the next two weeks and rebuilt whenever the
/// app opens or today's log changes, so a day that already has reading gets none.
enum ReadingReminders {
    static let enabledKey = "readingReminders"
    private static let idPrefix = "reading-reminder-"
    private static let daysAhead = 14
    private static let slots: [(hour: Int, title: String, body: String)] = [
        (18, "You haven’t read today", "Log some reading time before the day is over."),
        (20, "Still no reading today", "There’s still time. Read a little and log it."),
    ]

    static var isEnabled: Bool {
        let d = UserDefaults.standard
        return d.object(forKey: enabledKey) == nil ? true : d.bool(forKey: enabledKey)
    }

    /// Ask for permission if it hasn't been asked yet. Returns whether notifications are allowed.
    @discardableResult
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
        }
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Rebuild the schedule. `readToday`: something is already logged for today.
    static func refresh(readToday: Bool) async {
        let center = UNUserNotificationCenter.current()
        let ours = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)
        if readToday {
            // Clear a 6 PM reminder still sitting in Notification Center once you've logged.
            let delivered = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix(idPrefix) }
            center.removeDeliveredNotifications(withIdentifiers: delivered)
        }
        guard isEnabled, await requestPermission() else { return }

        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        for offset in 0..<daysAhead {
            if offset == 0 && readToday { continue }
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            for slot in slots {
                guard let fire = cal.date(bySettingHour: slot.hour, minute: 0, second: 0, of: day),
                      fire > .now else { continue }
                let content = UNMutableNotificationContent()
                content.title = slot.title
                content.body = slot.body
                content.sound = .default
                let when = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let request = UNNotificationRequest(
                    identifier: idPrefix + String(Int(fire.timeIntervalSince1970)),
                    content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
                try? await center.add(request)
            }
        }
    }
}
