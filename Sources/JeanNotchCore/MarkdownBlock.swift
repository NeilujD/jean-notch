import Foundation

/// One block of the Markdown that a session writes: what the notch can draw.
/// Inline marks (bold, italic, code) stay in the text; the view styles them.
public enum MarkdownBlock: Equatable, Sendable {
    case heading(String)
    /// A list item. `marker` is "•" or the item number ("1."). `depth` counts 2-space indents.
    case item(marker: String, text: String, depth: Int)
    case paragraph(String, depth: Int)
    /// Rows have the header's column count.
    case table(header: [String], rows: [[String]])
    case code([String])
    case rule

    /// The blocks of a Markdown text. Blank lines only separate blocks.
    public static func parse(_ markdown: String) -> [MarkdownBlock] {
        let lines = markdown.components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        var index = 0
        while index < lines.count {
            let raw = lines[index]
            let line = raw.trimmingCharacters(in: .whitespaces)
            index += 1
            if line.isEmpty { continue }
            if line.hasPrefix("```") {
                var code: [String] = []
                while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[index])
                    index += 1
                }
                index += 1  // the closing fence
                if !code.isEmpty { blocks.append(.code(code)) }
                continue
            }
            if line.wholeMatch(of: /(?:-\s*){3,}|(?:\*\s*){3,}|(?:_\s*){3,}/) != nil {
                blocks.append(.rule)
                continue
            }
            if let heading = line.wholeMatch(of: /#{1,6}\s+(.+?)(?:\s+#+)?/) {
                blocks.append(.heading(String(heading.1)))
                continue
            }
            if line.hasPrefix("|"), index < lines.count, let header = Self.cells(line),
               let separator = Self.cells(lines[index]), separator.count == header.count,
               separator.allSatisfy({ $0.wholeMatch(of: /:?-+:?/) != nil }) {
                index += 1
                var rows: [[String]] = []
                while index < lines.count, let cells = Self.cells(lines[index]) {
                    let fitted = cells.count < header.count
                        ? cells + Array(repeating: "", count: header.count - cells.count)
                        : Array(cells.prefix(header.count))
                    rows.append(fitted)
                    index += 1
                }
                blocks.append(.table(header: header, rows: rows))
                continue
            }
            let depth = raw.prefix { $0 == " " }.count / 2
            if let item = line.wholeMatch(of: /([-*+]|\d{1,3}[.)])\s+(.+)/) {
                let marker = item.1.first?.isNumber == true ? String(item.1) : "•"
                blocks.append(.item(marker: marker, text: String(item.2), depth: depth))
                continue
            }
            blocks.append(.paragraph(line, depth: depth))
        }
        return blocks
    }

    /// The cells of a table row (`| a | b |`), or nil when the line is not one.
    /// `\|` stays in the cell as a pipe.
    private static func cells(_ line: String) -> [String]? {
        var row = line.trimmingCharacters(in: .whitespaces)
        guard row.hasPrefix("|"), row.count > 1 else { return nil }
        row.removeFirst()
        if row.hasSuffix("|"), !row.hasSuffix("\\|") { row.removeLast() }
        var cells: [String] = []
        var cell = ""
        var escaped = false
        for character in row {
            if escaped {
                cell.append(character == "|" ? "|" : "\\\(character)")
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == "|" {
                cells.append(cell.trimmingCharacters(in: .whitespaces))
                cell = ""
            } else {
                cell.append(character)
            }
        }
        if escaped { cell.append("\\") }
        cells.append(cell.trimmingCharacters(in: .whitespaces))
        return cells
    }
}
