import ActivityKit
import Foundation

/// Keeps the lock-screen Live Activity in step with the reading timer.
/// Started when the timer starts, updated on pause/resume or book change,
/// ended when the timer is reset or saved.
enum TimerLiveActivity {
    static func sync(startDate: Date?, accumulated: TimeInterval, bookTitle: String?) {
        let hasTime = startDate != nil || accumulated > 0
        let state = ReadingTimerAttributes.ContentState(
            startDate: startDate, accumulated: accumulated, bookTitle: bookTitle)

        Task {
            let existing = Activity<ReadingTimerAttributes>.activities
            guard hasTime else {
                for a in existing { await a.end(nil, dismissalPolicy: .immediate) }
                return
            }
            let content = ActivityContent(state: state, staleDate: nil)
            if let current = existing.first {
                await current.update(content)
                // Only one timer exists, so drop any extras.
                for a in existing.dropFirst() { await a.end(nil, dismissalPolicy: .immediate) }
            } else if startDate != nil, ActivityAuthorizationInfo().areActivitiesEnabled {
                _ = try? Activity.request(attributes: ReadingTimerAttributes(), content: content)
            }
        }
    }
}
