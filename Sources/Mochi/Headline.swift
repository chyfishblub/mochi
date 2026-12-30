import Foundation

/// What Mochi's one bubble says. Kept free of views so it can be tested alone.
enum Headline: Equatable {
    /// A check-in, a finished session, or a question after sleep.
    case ask
    /// The session in progress.
    case focus
    case alert(UUID)
    case allClear

    enum Session { case none, running, paused }

    /// A fresh focus question, then a calendar event, then Claude waiting or stuck, then the running session, then whatever
    /// arrived (or was nagged about) most recently. A paused session gives way to new alerts.
    /// Alerts that arrived while the user was already in that app come last.
    /// A question left unanswered for a while (`stale`) steps back behind both.
    static func pick(_ items: [AttentionItem], session: Session = .none, asking: Bool = false, stale: Bool = false) -> Headline {
        func latest(_ list: [AttentionItem]) -> Headline? {
            list.max { ($0.lastNagAt ?? $0.arrivedAt) < ($1.lastNagAt ?? $1.arrivedAt) }.map { .alert($0.id) }
        }
        if asking, !stale { return .ask }
        let fresh = items.filter { !$0.quiet }
        if let event = latest(fresh.filter { $0.source == .calendar }) { return event }
        if let urgent = latest(fresh.filter(\.isUrgent)) { return urgent }
        if asking { return .ask }
        if session == .running { return .focus }
        if let new = latest(fresh) { return new }
        if session == .paused { return .focus }
        return latest(items) ?? .allClear
    }
}

extension AttentionItem {
    /// Claude is waiting for an answer or has hit a problem.
    var isUrgent: Bool { source == .claude && (kind == .waiting || kind == .failed) }
}
