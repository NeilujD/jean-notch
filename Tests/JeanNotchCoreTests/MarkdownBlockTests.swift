import Testing
@testable import JeanNotchCore

@Test func parsesARecapWithHeadingsListsAndATable() {
    let blocks = MarkdownBlock.parse("""
    **Fake.** The fix is done.

    ### Changes

    | # | Change | Location |
    |---|:-------|---------:|
    | 1 | Keep the `ID` | `a.swift:37` |
    | 2 | Pipe \\| inside | b.swift |

    - First
      - Nested
    1. Numbered

    ---
    """)
    #expect(blocks == [
        .paragraph("**Fake.** The fix is done.", depth: 0),
        .heading("Changes"),
        .table(header: ["#", "Change", "Location"], rows: [
            ["1", "Keep the `ID`", "`a.swift:37`"],
            ["2", "Pipe | inside", "b.swift"],
        ]),
        .item(marker: "•", text: "First", depth: 0),
        .item(marker: "•", text: "Nested", depth: 1),
        .item(marker: "1.", text: "Numbered", depth: 0),
        .rule,
    ])
}

@Test func tableRowsTakeTheHeaderColumnCount() {
    let blocks = MarkdownBlock.parse("| a | b |\n|---|---|\n| 1 |\n| 1 | 2 | 3 |\nAfter")
    #expect(blocks == [
        .table(header: ["a", "b"], rows: [["1", ""], ["1", "2"]]),
        .paragraph("After", depth: 0),
    ])
}

@Test func pipeLinesWithoutASeparatorRowStayText() {
    #expect(MarkdownBlock.parse("| not | a table |\nnext") == [
        .paragraph("| not | a table |", depth: 0),
        .paragraph("next", depth: 0),
    ])
}

@Test func codeFencesKeepTheirLinesAsCode() {
    #expect(MarkdownBlock.parse("Run:\n```bash\nscripts/dev.sh run\n# not a heading\n```\nDone") == [
        .paragraph("Run:", depth: 0),
        .code(["scripts/dev.sh run", "# not a heading"]),
        .paragraph("Done", depth: 0),
    ])
}

@Test func headingsKeepAHashInsideTheText() {
    #expect(MarkdownBlock.parse("## Port to C#\n### Done ###") == [.heading("Port to C#"), .heading("Done")])
}
