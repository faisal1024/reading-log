import ActivityKit
import Foundation

/// The Live Activity that shows the reading timer on the lock screen and in the
/// Dynamic Island. Shared by the app (which starts and updates it) and the
/// widget extension (which draws it).
struct ReadingTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// When the current run started; nil while paused.
        var startDate: Date?
        /// Seconds counted before the current run.
        var accumulated: Double
        var bookTitle: String?

        var isRunning: Bool { startDate != nil }

        /// The moment the clock would read 0:00, so the system can count up from it
        /// without the app running.
        var countingFrom: Date {
            (startDate ?? .now).addingTimeInterval(-accumulated)
        }

        /// Elapsed time as text, for the paused state.
        var pausedText: String {
            let total = Int(accumulated)
            let h = total / 3600, m = (total % 3600) / 60, s = total % 60
            return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
        }
    }
}
