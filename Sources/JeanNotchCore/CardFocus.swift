/// Which card (question, approval, plan) the notch opens. One at a time, so the notch
/// stays short when many sessions wait; the other waiting rows stay one line each.
public enum CardFocus: Equatable, Sendable {
    /// The first card in board order.
    case automatic
    /// The card the user opened. Once answered, the first card opens instead.
    case chosen(String)
    /// The user closed the open card.
    case closed

    /// `ids`: sessions with a card, in board order.
    public func openCard(among ids: [String]) -> String? {
        switch self {
        case .closed: nil
        case .chosen(let id) where ids.contains(id): id
        case .automatic, .chosen: ids.first
        }
    }

    /// A click on a row's card toggle closes the open card, or opens another one.
    public static func toggle(_ id: String, open: String?) -> CardFocus {
        open == id ? .closed : .chosen(id)
    }
}
