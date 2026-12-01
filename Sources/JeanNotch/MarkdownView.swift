import JeanNotchCore
import SwiftUI

/// Markdown from a session in a scroll area that is as tall as its text, up to `maxHeight`.
/// `startAtEnd` opens it on the last lines (a recap above a question); the user scrolls up for the rest.
struct MarkdownScroll: View {
    let text: String
    var maxHeight: CGFloat = 180
    var startAtEnd = false

    var body: some View {
        ScrollView {
            MarkdownView(text: text)
                .padding(8)
                .padding(startAtEnd ? .top : .bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(startAtEnd ? .bottom : .top)
        .frame(maxHeight: maxHeight)
        // Fades the edge where more text hides, over the 12-point padding.
        .mask {
            VStack(spacing: 0) {
                if startAtEnd { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 12) }
                Color.black
                if !startAtEnd { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 12) }
            }
        }
        .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.05)))
    }
}

/// Markdown blocks as SwiftUI views: headings, lists, tables, code and rules.
struct MarkdownView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(MarkdownBlock.parse(text).enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .font(.system(size: 10))
    }

    @ViewBuilder private func view(for block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let text):
            Text(Self.inline(text)).font(.system(size: 11, weight: .semibold)).padding(.top, 4)
        case .item(let marker, let text, let depth):
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(marker).foregroundStyle(.secondary)
                Text(Self.inline(text)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(depth) * 10)
        case .paragraph(let text, let depth):
            Text(Self.inline(text)).fixedSize(horizontal: false, vertical: true)
                .padding(.leading, CGFloat(depth) * 10)
        case .table(let header, let rows):
            TableView(header: header, rows: rows).padding(.vertical, 2)
        case .code(let lines):
            Text(lines.joined(separator: "\n"))
                .font(.system(size: 9, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.06)))
        case .rule:
            Rectangle().fill(.white.opacity(0.15)).frame(height: 0.5).padding(.vertical, 3)
        }
    }

    /// Bold, italic and code only. Links keep their label and lose their target: the text comes
    /// from a model, and a link in the notch must not open on a click.
    static func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard var styled = try? AttributedString(markdown: text, options: options) else {
            return AttributedString(text)
        }
        styled.link = nil
        return styled
    }
}

/// A Markdown table: a semibold header row, then the rows.
private struct TableView: View {
    let header: [String]
    let rows: [[String]]

    var body: some View {
        TableLayout(columns: header.count, spacing: 8) {
            ForEach(Array(([header] + rows).enumerated()), id: \.offset) { row, cells in
                ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                    Text(MarkdownView.inline(cell))
                        .font(.system(size: 9, weight: row == 0 ? .semibold : .regular))
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
    }
}

/// Cells in row order. Each column gets its text width; when the columns are wider than the
/// space, the widest ones shrink to equal shares and their text wraps. No horizontal scroll.
private struct TableLayout: Layout {
    let columns: Int
    let spacing: CGFloat
    private let rowGap: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = columnWidths(proposal, subviews)
        let heights = rowHeights(widths, subviews)
        return CGSize(
            width: widths.reduce(0, +) + spacing * CGFloat(max(widths.count - 1, 0)),
            height: heights.reduce(0, +) + rowGap * CGFloat(max(heights.count - 1, 0))
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = columnWidths(ProposedViewSize(width: bounds.width, height: nil), subviews)
        let heights = rowHeights(widths, subviews)
        var y = bounds.minY
        for (row, height) in heights.enumerated() {
            var x = bounds.minX
            for column in widths.indices {
                let index = row * columns + column
                guard index < subviews.count else { break }
                subviews[index].place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                                      proposal: ProposedViewSize(width: widths[column], height: height))
                x += widths[column] + spacing
            }
            y += height + rowGap
        }
    }

    private func columnWidths(_ proposal: ProposedViewSize, _ subviews: Subviews) -> [CGFloat] {
        guard columns > 0 else { return [] }
        var ideal = Array(repeating: CGFloat(0), count: columns)
        for (index, cell) in subviews.enumerated() {
            ideal[index % columns] = max(ideal[index % columns], ceil(cell.sizeThatFits(.unspecified).width))
        }
        guard let width = proposal.width, width.isFinite else { return ideal }
        // Water-fill: columns narrower than an equal share keep their width, the others share the rest.
        var space = max(width - spacing * CGFloat(columns - 1), 0)
        var open = Set(ideal.indices)
        while let narrow = open.filter({ ideal[$0] <= space / CGFloat(open.count) }).first {
            space -= ideal[narrow]
            open.remove(narrow)
        }
        var widths = ideal
        for column in open { widths[column] = floor(space / CGFloat(open.count)) }
        return widths
    }

    private func rowHeights(_ widths: [CGFloat], _ subviews: Subviews) -> [CGFloat] {
        guard columns > 0 else { return [] }
        let rows = (subviews.count + columns - 1) / columns
        return (0..<rows).map { row in
            widths.indices.reduce(CGFloat(0)) { height, column in
                let index = row * columns + column
                guard index < subviews.count else { return height }
                return max(height, subviews[index].sizeThatFits(ProposedViewSize(width: widths[column], height: nil)).height)
            }
        }
    }
}
