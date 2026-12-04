import Testing
@testable import JeanNotchCore

@Test func automaticOpensTheFirstCard() {
    #expect(CardFocus.automatic.openCard(among: ["a", "b"]) == "a")
    #expect(CardFocus.automatic.openCard(among: []) == nil)
}

@Test func chosenCardStaysOpenWhileItsSessionHasOne() {
    #expect(CardFocus.chosen("b").openCard(among: ["a", "b"]) == "b")
}

@Test func answeredChosenCardHandsOverToTheFirstCard() {
    #expect(CardFocus.chosen("b").openCard(among: ["a", "c"]) == "a")
}

@Test func closedOpensNoCard() {
    #expect(CardFocus.closed.openCard(among: ["a", "b"]) == nil)
}

@Test func toggleOpensAnotherCardOrClosesTheOpenOne() {
    #expect(CardFocus.toggle("b", open: "a") == .chosen("b"))
    #expect(CardFocus.toggle("a", open: "a") == .closed)
    #expect(CardFocus.toggle("a", open: nil) == .chosen("a"))
}
