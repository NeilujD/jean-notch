import Foundation
import Testing
@testable import JeanNotchCore

// Samples follow Jean's `get_session` response: `Session` (chat/types.rs) with `messages`,
// each a `ChatMessage` with `tool_calls`. The tool `input` keeps the CLI's camelCase keys.

private let askInput = #"{"questions":[{"question":"Which color?","header":"Color","multiSelect":false,"options":[{"label":"Red","description":"Warm"},{"label":"Blue"}]}]}"#

private func detail(messages: String, answered: String = "[]") throws -> SessionDetail {
    let json = #"{"type":"response","id":"1","data":{"id":"s1","answered_questions":\#(answered),"messages":\#(messages)}}"#
    return try ServerMessage.decodeData(SessionDetail.self, from: Data(json.utf8))
}

private func asking(input: String = askInput, content: String = "Two colors fit.") -> String {
    #"""
    [{"id":"m1","role":"user","content":"Pick a color","tool_calls":[]},
     {"id":"m2","role":"assistant","content":"\#(content)","tool_calls":[
        {"id":"t0","name":"Read","input":{"file_path":"/a"},"output":"x"},
        {"id":"t1","name":"AskUserQuestion","input":\#(input)}]}]
    """#
}

@Test func readsThePendingQuestionOfTheLastAssistantMessage() throws {
    let pending = try #require(try detail(messages: asking()).pendingQuestion)
    #expect(pending.id == "t1")
    #expect(pending.situation == "Two colors fit.")
    #expect(pending.questions.count == 1)
    #expect(pending.questions[0].question == "Which color?")
    #expect(pending.questions[0].multiSelect == false)
    #expect(pending.questions[0].options.map(\.label) == ["Red", "Blue"])
    #expect(pending.questions[0].options[0].description == "Warm")
}

@Test func readsQuestionsSentAsAJSONString() throws {
    let input = #"{"questions":"[{\"question\":\"Which color?\",\"multiple\":true,\"options\":[{\"label\":\"Red\"}]}]"}"#
    let pending = try #require(try detail(messages: asking(input: input)).pendingQuestion)
    #expect(pending.questions[0].question == "Which color?")
    #expect(pending.questions[0].multiSelect)
}

@Test func noPendingQuestionOnceAnsweredOrFollowedByAUserMessage() throws {
    #expect(try detail(messages: asking(), answered: #"["t1"]"#).pendingQuestion == nil)

    let followed = asking().dropLast() + #","# + #"{"id":"m3","role":"user","content":"Red","tool_calls":[]}]"#
    #expect(try detail(messages: String(followed)).pendingQuestion == nil)

    let noQuestion = #"[{"id":"m1","role":"assistant","content":"Done","tool_calls":[{"id":"t0","name":"Read","input":{}}]}]"#
    #expect(try detail(messages: noQuestion).pendingQuestion == nil)
    #expect(try detail(messages: "[]").pendingQuestion == nil)
}

@Test func answerTextMatchesJeansFormat() throws {
    let input = #"{"questions":[{"question":"Which color?","multiSelect":false,"options":[{"label":"Red"},{"label":"Blue"}]},{"question":"Which sizes?","multiSelect":true,"options":[{"label":"S"},{"label":"M"},{"label":"L"}]}]}"#
    let pending = try #require(try detail(messages: asking(input: input)).pendingQuestion)

    #expect(pending.answerText(for: [0: [1], 1: [2, 0]]) == """
    For "Which color?", I selected:
    - Blue

    For "Which sizes?", I selected:
    - S
    - L
    """)
    #expect(pending.isAnswered(by: [0: [1], 1: [2, 0]]))
    #expect(!pending.isAnswered(by: [0: [1]]))
    #expect(!pending.isAnswered(by: [0: [1], 1: []]))
}

@Test func situationPrefersTheRecapAndKeepsTheEndOfALongText() {
    #expect(PendingQuestion.situation(from: "Intro\n\n## Recap\n\nTests pass. One choice is open.\n") == "Tests pass. One choice is open.")
    #expect(PendingQuestion.situation(from: "  Short lead-in.\n") == "Short lead-in.")

    let long = (1...40).map { "Line number \($0) of the text." }.joined(separator: "\n")
    let tail = PendingQuestion.situation(from: long, limit: 100)
    #expect(tail.hasPrefix("…Line number "))
    #expect(tail.hasSuffix("Line number 40 of the text."))
    #expect(tail.count <= 101)
}

// The message below is what a Claude session wrote on Jean 1.0.16 when it had no question tool.
private let recapQuestion = """
Two colors are possible for the test banner.

## Recap

The banner has no color yet. **Both** colors pass the contrast check.

Question: Which color do you want for the test banner?

Reply with a number:
1. Red (warm and loud)
2. `Blue` (calm and quiet)
"""

private func textDetail(_ content: String) throws -> SessionDetail {
    let message = try JSONSerialization.data(withJSONObject: [["id": "m9", "role": "assistant", "content": content]])
    return try detail(messages: String(decoding: message, as: UTF8.self))
}

@Test func readsAQuestionAskedAsTextAndAnswersLikeJeansButtons() throws {
    let pending = try #require(try textDetail(recapQuestion).pendingQuestion)
    #expect(pending.id == "m9")
    #expect(pending.questions.count == 1)
    #expect(pending.questions[0].question == "Question: Which color do you want for the test banner?")
    #expect(pending.questions[0].options.map(\.label) == ["Red (warm and loud)", "Blue (calm and quiet)"])
    #expect(pending.situation == "The banner has no color yet. **Both** colors pass the contrast check.")
    #expect(pending.answerText(for: [0: [1]]) == "2. Blue (calm and quiet)")
    #expect(!pending.isAnswered(by: [:]))
}

@Test func inlineQuestionsFollowJeansParserRules() {
    #expect(InlineQuestions("Steps:\n1. Build\n2. Test") == nil)
    #expect(InlineQuestions("Pick?\nReply with a number:\n1. Only one") == nil)
    #expect(InlineQuestions("Pick?\nReply with a number:\n1. Same\n2. Same") == nil)
    #expect(InlineQuestions("Pick?\nReply with a number:\n1. A\n3. C") == nil)
    #expect(InlineQuestions("Reply with a number later.\n\nSteps:\n1. Read\n2. Write") == nil)
    let nine = (1...9).map { "\($0). O\($0)" }.joined(separator: "\n")
    #expect(InlineQuestions("Pick?\nReply with a number:\n" + nine) == nil)

    let cueAfter = InlineQuestions("Intro.\n\nWhich one?\n1) A\n   more about A\n2) B\n\nReply with one option.")
    #expect(cueAfter?.questions.map(\.question) == ["Which one?"])
    #expect(cueAfter?.questions.first?.options.map(\.label) == ["A", "B"])
    #expect(cueAfter?.questions.first?.multiSelect == false)
    #expect(cueAfter?.rest == "Intro.")

    #expect(InlineQuestions("Reply with a number:\n1. A\n2. B")?.questions.first?.question == "Choose an option")

    // The first list's cue is the second list's first item: no question line is left for it.
    let sharedCue = InlineQuestions("A?\n1. X\n2. Y\n1. Reply with a number\n2. Z\nReply with a number.")
    #expect(sharedCue?.questions.map(\.question) == ["A?", "Choose an option"])

    let cueTwice = InlineQuestions("Reply with a number. Reply with the option you like: which?\n1. Red\n2. Blue")
    #expect(cueTwice?.questions.first?.question == "Reply with the option you like: which?")
}

// Ported from Jean v1.0.19 src/components/chat/inline-question-utils.test.ts.

@Test func jeanReadsAQuestionInTheRecapAndRemovesTheList() throws {
    let text = [
        "## Recap", "", "Excalidraw has Select and Hand tools.", "", "Which mode do you want?", "",
        "Reply with a number:", "", "1. Select + Hand buttons (**my recommendation**)", "",
        "2. Strict `Excalidraw` modes", "3. Do not add modes", "", "- Waiting for your choice.",
    ].joined(separator: "\n")
    let asked = try #require(InlineQuestions(text))
    #expect(asked.questions == [.init(question: "Which mode do you want?", options: [
        .init(label: "Select + Hand buttons (my recommendation)"),
        .init(label: "Strict Excalidraw modes"),
        .init(label: "Do not add modes"),
    ])])
    #expect(asked.rest == "## Recap\n\nExcalidraw has Select and Hand tools.\n\n- Waiting for your choice.")
}

@Test func jeanAcceptsTheCueAfterTheListAndOnTheQuestionLine() throws {
    let after = try #require(InlineQuestions("Steps:\n1. Read\n2. Test\n\nHow next?\n1. Open a PR\n2. Keep working\n\nReply with the number."))
    #expect(after.questions.map(\.question) == ["How next?"])
    #expect(after.questions[0].options.map(\.label) == ["Open a PR", "Keep working"])

    let sameLine = try #require(InlineQuestions("Which one? Reply with a number:\n1. A\n2. B"))
    #expect(sameLine.questions == [.init(question: "Which one?", options: [.init(label: "A"), .init(label: "B")])])
    #expect(sameLine.rest == "")
}

private let twoQuestions = [
    "Two choices left.", "",
    "Q1: Keep the full command text?", "Reply with a number:", "1. Hash only", "2. Full text", "",
    "Q2: Which timeouts?", "Reply with one or more numbers:", "1. Local", "2. Remote", "3. None",
].joined(separator: "\n")

@Test func jeanReadsEveryQuestionAndItsPickMode() throws {
    let asked = try #require(InlineQuestions(twoQuestions))
    #expect(asked.questions.map(\.question) == ["Q1: Keep the full command text?", "Q2: Which timeouts?"])
    #expect(asked.questions.map { $0.options.map(\.label) } == [["Hash only", "Full text"], ["Local", "Remote", "None"]])
    #expect(asked.questions.map(\.multiSelect) == [false, true])
    #expect(asked.rest == "Two choices left.")
}

@Test func multiSelectCuesFollowJean() {
    func multiple(_ cue: String) -> Bool? { InlineQuestions("Pick?\n\(cue)\n1. A\n2. B")?.questions.first?.multiSelect }
    #expect(multiple("Reply with one or more numbers:") == true)
    #expect(multiple("Reply with any options.") == true)
    #expect(multiple("Reply with the numbers you want:") == true)
    #expect(multiple("Reply with one option:") == false)
    #expect(multiple("Reply with a number.") == false)
}

@Test func jeanAnswersEachQuestionWithItsPicksInOrder() throws {
    let pending = try #require(try textDetail(twoQuestions).pendingQuestion)
    #expect(pending.situation == "Two choices left.")
    #expect(pending.answerText(for: [0: [1], 1: [1, 0]])
        == "Q1: Keep the full command text?\n2. Full text\n\nQ2: Which timeouts?\n1. Local\n2. Remote")
    // Send needs one pick; a question without a pick is sent as not answered.
    #expect(pending.answerText(for: [1: [2]]) == "Q1: Keep the full command text?\nNo answer\n\nQ2: Which timeouts?\n3. None")
    #expect(pending.isAnswered(by: [1: [2]]))
    #expect(!pending.isAnswered(by: [0: [], 1: []]))
}

@Test func jeanSendsTheNumberAndTheOptionText() throws {
    let pending = try #require(try textDetail("Q?\nReply with one or more numbers:\n1. Alpha\n2. Beta\n3. Gamma").pendingQuestion)
    #expect(pending.questions[0].multiSelect)
    #expect(pending.answerText(for: [0: [1]]) == "2. Beta")
    #expect(pending.answerText(for: [0: [2, 0]]) == "1. Alpha\n3. Gamma")
}

@Test func readsTheTextBlocksWhenContentIsEmpty() throws {
    let messages = #"[{"id":"m1","role":"assistant","content":"","content_blocks":[{"type":"text","text":"\n\n    1. A\n2. B\nReply with a number."},{"type":"tool_use","tool_call_id":"t"}]}]"#
    let pending = try #require(try detail(messages: messages).pendingQuestion)
    #expect(pending.questions[0].options.map(\.label) == ["A", "B"])
}

@Test func savedAnswersKeepEarlierAnswersAndUseJeansShape() throws {
    let pending = try #require(try detail(messages: asking()).pendingQuestion)
    let session = Data(#"{"type":"response","id":"1","data":{"answered_questions":["old"],"submitted_answers":{"old":[{"questionIndex":0,"selectedOptions":[2],"customText":"x"}]}}}"#.utf8)

    let saved = pending.savedAnswers(for: [0: [1]], sessionResponse: session)
    #expect(saved.answered == ["old", "t1"])

    let json = try JSONSerialization.jsonObject(with: JSONSerialization.data(withJSONObject: saved.submitted)) as? [String: [[String: Any]]]
    #expect(json?["old"]?.first?["customText"] as? String == "x")
    #expect(json?["t1"]?.first?["questionIndex"] as? Int == 0)
    #expect(json?["t1"]?.first?["selectedOptions"] as? [Int] == [1])

    let empty = pending.savedAnswers(for: [0: [0]], sessionResponse: Data(#"{"type":"response","id":"1","data":{}}"#.utf8))
    #expect(empty.answered == ["t1"])
    #expect(empty.submitted.keys.sorted() == ["t1"])
}

// MARK: - OpenCode questions

@Test func openCodeAnswerArgsListPickedLabelsPerQuestion() {
    let question = PendingQuestion(id: "call_1", situation: "", questions: [
        .init(question: "Which color?", options: [.init(label: "Red"), .init(label: "Blue")]),
        .init(question: "Which sizes?", multiSelect: true, options: [.init(label: "S"), .init(label: "M"), .init(label: "L")]),
    ], form: .openCode)

    #expect(!question.isAnswered(by: [0: [1]]))
    #expect(question.isAnswered(by: [0: [1], 1: [2, 0]]))
    #expect(question.openCodeAnswers(for: [0: [1], 1: [2, 0, 9]]) == [["Blue"], ["S", "L"]])

    let args = question.openCodeAnswerArgs(for: [0: [0], 1: [1]], worktreeId: "w1", worktreePath: "/tmp/p")
    #expect(Set(args.keys) == ["worktreeId", "worktreePath", "toolCallId", "answers"])
    #expect(args["worktreeId"] as? String == "w1")
    #expect(args["worktreePath"] as? String == "/tmp/p")
    #expect(args["toolCallId"] as? String == "call_1")
    #expect(args["answers"] as? [[String]] == [["Red"], ["M"]])
}
