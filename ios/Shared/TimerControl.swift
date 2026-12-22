import ActivityKit
import AppIntents
import Foundation

/// The timer's saved state, which the lock-screen buttons change directly.
/// The app's ReadingTimer reads the same record and reloads when told it changed.
enum TimerStore {
    static let key = "readingTimer.v1"
    static let changedOutsideApp = Notification.Name("ReadingTimerChangedOutsideApp")

    static func setRunning(_ run: Bool) async {
        var d = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        let acc = d["acc"] as? Double ?? 0
        if run, d["start"] == nil {
            d["start"] = Date.now
        } else if !run, let start = d["start"] as? Date {
            d["acc"] = acc + max(0, Date.now.timeIntervalSince(start))
            d.removeValue(forKey: "start")
        } else {
            return
        }
        UserDefaults.standard.set(d, forKey: key)

        let state = ReadingTimerAttributes.ContentState(
            startDate: d["start"] as? Date,
            accumulated: d["acc"] as? Double ?? 0,
            bookTitle: d["title"] as? String)
        for activity in Activity<ReadingTimerAttributes>.activities {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
        await MainActor.run { NotificationCenter.default.post(name: changedOutsideApp, object: nil) }
    }
}

struct PauseReadingTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Pause reading timer"
    func perform() async throws -> some IntentResult {
        await TimerStore.setRunning(false)
        return .result()
    }
}

struct ResumeReadingTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Resume reading timer"
    func perform() async throws -> some IntentResult {
        await TimerStore.setRunning(true)
        return .result()
    }
}
