import ActivityKit
import SwiftUI
import WidgetKit

@main
struct ReadingLogWidgets: WidgetBundle {
    var body: some Widget {
        ReadingTimerLiveActivity()
    }
}

private extension Color {
    static let band = Color(red: 0x1e / 255, green: 0x4d / 255, blue: 0x3b / 255)
    static let gold = Color(red: 0xe8 / 255, green: 0xbf / 255, blue: 0x4a / 255)
    static let mist = Color(red: 0xcf / 255, green: 0xe3 / 255, blue: 0xd6 / 255)
}

/// Pause / resume right from the lock screen or Dynamic Island.
private struct PlayPauseButton: View {
    let isRunning: Bool
    var size: CGFloat = 44
    var body: some View {
        Group {
            if isRunning {
                Button(intent: PauseReadingTimerIntent()) { icon("pause.fill") }
                    .accessibilityLabel("Pause timer")
            } else {
                Button(intent: ResumeReadingTimerIntent()) { icon("play.fill") }
                    .accessibilityLabel("Resume timer")
            }
        }
        .buttonStyle(.plain)
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(Color(red: 0x24 / 255, green: 0x19 / 255, blue: 0))
            .frame(width: size, height: size)
            .background(Color.gold, in: Circle())
    }
}

/// The clock: counts up by itself while running, shows a fixed time while paused.
private struct TimerText: View {
    let state: ReadingTimerAttributes.ContentState
    var body: some View {
        if state.isRunning {
            Text(timerInterval: state.countingFrom...Date.distantFuture, countsDown: false)
                .monospacedDigit()
        } else {
            Text(state.pausedText).monospacedDigit()
        }
    }
}

struct ReadingTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ReadingTimerAttributes.self) { context in
            // Lock screen and notification banner
            let state = context.state
            HStack(spacing: 14) {
                Image(systemName: state.isRunning ? "book.fill" : "pause.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.gold)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.isRunning ? "Reading" : "Paused")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.mist)
                    Text(state.bookTitle ?? "Reading Log")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                TimerText(state: state)
                    .font(.system(size: 30, weight: .bold, design: .serif))
                    .foregroundStyle(state.isRunning ? Color.gold : .white)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 130, alignment: .trailing)
                PlayPauseButton(isRunning: state.isRunning)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .activityBackgroundTint(Color.band)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: state.isRunning ? "book.fill" : "pause.circle.fill")
                        .font(.title2)
                        .foregroundStyle(Color.gold)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(state: state)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color.gold)
                        .frame(maxWidth: 110, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(state.bookTitle ?? (state.isRunning ? "Reading" : "Paused"))
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer()
                        PlayPauseButton(isRunning: state.isRunning, size: 36)
                    }
                }
            } compactLeading: {
                Image(systemName: "book.fill").foregroundStyle(Color.gold)
            } compactTrailing: {
                TimerText(state: state)
                    .foregroundStyle(Color.gold)
                    .frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "book.fill").foregroundStyle(Color.gold)
            }
            .keylineTint(Color.gold)
        }
    }
}
