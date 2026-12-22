import SwiftData
import SwiftUI

struct Ring: View {
    var progress: Double
    var color: Color
    var track: Color = .white.opacity(0.14)
    var lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.easeOut(duration: 0.6), value: progress)
    }
}

struct Bar: View {
    var value: Double
    var color: Color = .bar
    var height: CGFloat = 8

    var body: some View {
        Capsule()
            .fill(Color.secondary.opacity(0.18))
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { g in
                    Capsule().fill(color).frame(width: g.size.width * max(0, min(1, value)))
                }
            }
            .animation(.easeOut, value: value)
    }
}

/// A book cover: the real cover when one is known, otherwise a coloured cloth cover with the title.
struct CoverView: View {
    let book: Book
    var showPercent = false
    var compact = false

    var body: some View {
        Color(hexString: book.colorHex)
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title)
                        .font(.system(compact ? .caption2 : .headline, design: .serif, weight: .bold))
                        .lineLimit(compact ? 4 : 5)
                    if !compact && !book.author.isEmpty {
                        Text(book.author).font(.caption).opacity(0.85).lineLimit(2)
                    }
                }
                .foregroundStyle(.white)
                .padding(compact ? 5 : 14)
                .padding(.leading, compact ? 4 : 8)
            }
            .overlay {
                if book.coverURL.hasPrefix("https://"), let url = URL(string: book.coverURL) {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Color.clear
                        }
                    }
                }
            }
            .overlay(alignment: .leading) {
                HStack(spacing: 0) {
                    Rectangle().fill(.black.opacity(0.22)).frame(width: compact ? 4 : 8)
                    Rectangle().fill(.white.opacity(0.25)).frame(width: 1.5)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if showPercent && book.totalPages > 0 {
                    Text("\(book.percent)%")
                        .font(.system(.title3, design: .serif, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                        .padding(10)
                }
            }
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: compact ? 2 : 4, bottomLeadingRadius: compact ? 2 : 4,
                                              bottomTrailingRadius: compact ? 6 : 12, topTrailingRadius: compact ? 6 : 12))
            .shadow(color: .black.opacity(0.18), radius: compact ? 3 : 10, y: compact ? 2 : 6)
            .accessibilityElement()
            .accessibilityLabel("\(book.title)\(book.author.isEmpty ? "" : ", by \(book.author)")")
    }
}

/// Start, pause or resume the timer for one book.
struct BookTimerButton: View {
    let book: Book
    var fill = true
    @Environment(ReadingTimer.self) private var timer
    @Environment(Toaster.self) private var toaster
    @Environment(\.modelContext) private var ctx

    var body: some View {
        let mine = timer.bookID == book.uid && timer.hasTime
        Button {
            if mine && timer.isRunning {
                timer.pause()
            } else if mine {
                timer.start()
            } else {
                toaster.show(Reading.startTimer(for: book, timer: timer, ctx: ctx))
            }
        } label: {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 6) {
                    Image(systemName: mine && timer.isRunning ? "pause.fill" : "play.fill")
                    Text(mine ? clockString(timer.elapsed(at: context.date)) : "Timer").monospacedDigit()
                }
            }
        }
        .buttonStyle(PillStyle(variant: mine && timer.isRunning ? .primary : .outline, small: true, fill: fill))
        .accessibilityLabel(mine ? (timer.isRunning ? "Pause timer for \(book.title)" : "Resume timer for \(book.title)")
                                 : "Start timer for \(book.title)")
    }
}

/// "Log" normally; "Finish & log" while this book's timer has time on it.
struct BookLogButton: View {
    let book: Book
    var fill = true
    @Environment(ReadingTimer.self) private var timer
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var ctx

    var body: some View {
        let mine = timer.bookID == book.uid && timer.hasTime
        Button(mine ? "Finish & log" : "Log") {
            if mine {
                Reading.finishTimer(timer, router: router, ctx: ctx)
            } else {
                router.sheet = .log(LogDraft(book: book))
            }
        }
        .buttonStyle(PillStyle(variant: .primary, small: true, fill: fill))
    }
}

/// Floating bar on the other tabs while a timer has time on it.
struct MiniTimerBar: View {
    @Environment(ReadingTimer.self) private var timer
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var ctx
    @Query private var books: [Book]

    var body: some View {
        if timer.hasTime {
            let name = books.first { $0.uid == timer.bookID }?.title ?? "Reading"
            HStack(spacing: 12) {
                Circle().fill(timer.isRunning ? Color.gold : Color.mist).frame(width: 10, height: 10)
                Text(timer.isRunning ? name : "Paused · \(name)")
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 4)
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(clockString(timer.elapsed(at: context.date)))
                        .font(.system(.title3, design: .serif, weight: .bold)).monospacedDigit()
                        .foregroundStyle(timer.isRunning ? Color.gold : Color.mist)
                }
                Button {
                    timer.isRunning ? timer.pause() : timer.start()
                } label: {
                    Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                }
                .buttonStyle(PillStyle(variant: .onDark, small: true))
                .accessibilityLabel(timer.isRunning ? "Pause timer" : "Resume timer")
                Button("Finish") { Reading.finishTimer(timer, router: router, ctx: ctx) }
                    .buttonStyle(PillStyle(variant: .primary, small: true))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Color.band)
        }
    }
}

extension View {
    func timerBar() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { MiniTimerBar() }
    }

    func bandNavigationBar() -> some View {
        self
            .toolbarBackground(Color.band, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.serif(.title2)).frame(maxWidth: .infinity, alignment: .leading)
    }
}
