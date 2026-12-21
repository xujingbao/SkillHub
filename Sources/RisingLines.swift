import AppKit
import SwiftUI

/// 关于页的意义。一句一行，太长就在逗号处断开，再匀速慢慢上移，可鼠标上下拖动。
struct RisingLines: View {
    var paragraphs: [String]

    @State private var blockHeight: CGFloat = 0
    @State private var started: Date?
    @State private var drag: CGFloat = 0
    @State private var pausedAt: Date?

    private static let spacing: CGFloat = 16
    private static let speed: CGFloat = 10
    private static let viewport: CGFloat = 148
    private static let fontSize: CGFloat = 13

    var body: some View {
        GeometryReader { geo in
            let rows = Self.rows(from: paragraphs, width: geo.size.width)
            Color.clear
                .overlay(alignment: .top) {
                    TimelineView(.animation) { timeline in
                        let period = blockHeight + Self.spacing
                        let y = shownOffset(at: timeline.date, period: period)
                        VStack(alignment: .center, spacing: Self.spacing) {
                            column(rows)
                            column(rows)
                        }
                        .frame(maxWidth: .infinity)
                        .offset(y: y)
                    }
                }
                .clipped()
                .mask(fade)
                .background {
                    column(rows)
                        .fixedSize(horizontal: false, vertical: true)
                        .hidden()
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(key: BlockHeightKey.self, value: proxy.size.height)
                            }
                        }
                }
        }
        .frame(height: Self.viewport)
        .contentShape(Rectangle())
        .gesture(dragGesture)
        .onContinuousHover { phase in
            if case .active = phase, pausedAt == nil {
                NSCursor.openHand.set()
            } else if case .ended = phase {
                NSCursor.arrow.set()
            }
        }
        .onPreferenceChange(BlockHeightKey.self) { blockHeight = $0 }
        .onAppear { started = Date() }
        .font(.system(size: Self.fontSize))
        .foregroundStyle(.secondary)
        .lineSpacing(4)
        .accessibilityLabel(paragraphs.joined())
    }

    private func column(_ rows: [String]) -> some View {
        VStack(alignment: .center, spacing: Self.spacing) {
            Color.clear.frame(height: max(0, Self.viewport / 2 - Self.spacing))
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                Text(row)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var fade: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.14),
                .init(color: .black, location: 0.86),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                if pausedAt == nil { pausedAt = Date() }
                drag = value.translation.height
                NSCursor.closedHand.set()
            }
            .onEnded { _ in
                finishDrag()
                NSCursor.openHand.set()
            }
    }

    private func shownOffset(at date: Date, period: CGFloat) -> CGFloat {
        wrap(offset(at: pausedAt ?? date, period: period) + drag, period: period)
    }

    private func finishDrag() {
        let period = blockHeight + Self.spacing
        let visual = shownOffset(at: Date(), period: period)
        if period > 1 {
            var traveled = (-visual).truncatingRemainder(dividingBy: period)
            if traveled < 0 { traveled += period }
            started = Date().addingTimeInterval(-Double(traveled / Self.speed))
        }
        pausedAt = nil
        drag = 0
    }

    private func offset(at date: Date, period: CGFloat) -> CGFloat {
        guard period > 1, let started else { return 0 }
        let elapsed = date.timeIntervalSince(started)
        let traveled = CGFloat(max(0, elapsed)) * Self.speed
        return -traveled.truncatingRemainder(dividingBy: period)
    }

    private func wrap(_ value: CGFloat, period: CGFloat) -> CGFloat {
        guard period > 1 else { return 0 }
        var wrapped = value.truncatingRemainder(dividingBy: period)
        if wrapped > 0 { wrapped -= period }
        return wrapped
    }

    private static func rows(from paragraphs: [String], width: CGFloat) -> [String] {
        let limit = max(140, width * 0.76)
        return paragraphs.flatMap { paragraph in
            sentences(in: paragraph).flatMap { wrap($0, limit: limit) }
        }
    }

    private static func sentences(in paragraph: String) -> [String] {
        var sentences: [String] = []
        var current = ""
        for character in paragraph {
            current.append(character)
            if "。！？.!?".contains(character) {
                let sentence = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !sentence.isEmpty {
                    sentences.append(sentence)
                }
                current = ""
            }
        }
        let tail = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty {
            sentences.append(tail)
        }
        return sentences
    }

    private static func wrap(_ sentence: String, limit: CGFloat) -> [String] {
        if fits(sentence, limit: limit) { return [sentence] }
        let parts = clauses(in: sentence)
        if parts.count <= 1 { return [sentence] }
        var lines: [String] = []
        var line = ""
        for part in parts {
            let next = line + part
            if line.isEmpty || fits(next, limit: limit) {
                line = next
            } else {
                lines.append(line.trimmingCharacters(in: .whitespaces))
                line = part
            }
        }
        if !line.isEmpty {
            lines.append(line.trimmingCharacters(in: .whitespaces))
        }
        return lines
    }

    private static func clauses(in sentence: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        for character in sentence {
            if "「『（《(".contains(character) { depth += 1 }
            current.append(character)
            if "」』）》)".contains(character) { depth = max(0, depth - 1) }
            if depth == 0, "，：,:;—".contains(character) {
                parts.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            parts.append(current)
        }
        return parts
    }

    private static func fits(_ text: String, limit: CGFloat) -> Bool {
        let font = NSFont.systemFont(ofSize: fontSize)
        let size = (text as NSString).size(withAttributes: [.font: font])
        return size.width <= limit
    }
}

private struct BlockHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
