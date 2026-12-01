import Foundation

public enum SessionStatus: Equatable, Sendable {
    case idle, running, waiting(WaitKind), done, failed
}

public struct SessionState: Equatable, Sendable, Identifiable {
    public let id: String
    public var name: String
    public var projectName: String
    /// Empty when unknown (a session seen only in an event so far).
    public var projectId = ""
    public var worktreeId: String
    public var worktreeName: String
    public var worktreePath: String
    public var status: SessionStatus
    /// Jean counts the session as unread: it has news the user has not opened in Jean yet.
    public var unread = false
    public var changedAt: Date
    /// A wait that must survive the following `chat:done` (Claude's
    /// AskUserQuestion/ExitPlanMode or denied tools end the run).
    var pendingWait: WaitKind?
    /// The wait comes from a question in the last message's text (`markAsking`).
    /// Jean's snapshot has no flag for it, so `load` must keep it.
    var asksInText = false
    /// What a `.waiting(.secret)` session asks for, from `request_secret`'s `input.label`.
    public internal(set) var secretLabel: String?
    /// The session that started this one through Jean MCP, from the snapshot.
    public internal(set) var delegatedBy: AllSessionsResponse.DelegatedBy?
    /// The OpenCode question the open run waits on. Jean's snapshot shows that run as running
    /// (it sets no `waiting_for_input`), so `load` must keep it.
    public internal(set) var openCodeQuestion: PendingQuestion?

    /// Lower is more urgent; nil means hidden.
    public var urgency: Int? {
        switch status {
        case .waiting: unread ? 0 : nil
        case .failed: unread ? 1 : nil
        case .running: 2
        case .done: unread ? 3 : nil
        case .idle: nil
        }
    }
}

public struct WorktreeGroup: Equatable, Identifiable, Sendable {
    public var id: String { worktreeId }
    public let worktreeId: String
    public let projectName: String
    public let worktreeName: String
    public let clusters: [SessionCluster]

    /// Session rows in display order.
    public var sessions: [SessionState] { clusters.flatMap(\.sessions) }

    /// The first `limit` session rows in board order, keeping their groups and clusters.
    public static func limit(_ groups: [WorktreeGroup], to limit: Int) -> [WorktreeGroup] {
        var left = limit
        return groups.compactMap { group in
            var clusters: [SessionCluster] = []
            for cluster in group.clusters where left > 0 {
                var kept = cluster
                if cluster.lead != nil { left -= 1 }
                kept.subSessions = Array(cluster.subSessions.prefix(left))
                left -= kept.subSessions.count
                clusters.append(kept)
            }
            guard !clusters.isEmpty else { return nil }
            return WorktreeGroup(
                worktreeId: group.worktreeId, projectName: group.projectName,
                worktreeName: group.worktreeName, clusters: clusters
            )
        }
    }
}

/// A lead session and the visible sessions it started through Jean MCP (one indent level).
/// A session that started nothing is a cluster with no sub-sessions.
public struct SessionCluster: Equatable, Identifiable, Sendable {
    public let id: String
    /// The lead row; nil when the lead is hidden (idle and read): the view shows "↳ leadName".
    public let lead: SessionState?
    public let leadName: String
    /// The lead itself was started from another worktree: its row shows "↳ name" as a caption.
    public let externalLeadName: String?
    /// Visible sub-sessions, most urgent first, indented under the lead.
    public internal(set) var subSessions: [SessionState]

    public var sessions: [SessionState] { (lead.map { [$0] } ?? []) + subSessions }
}

public enum Urgency: Equatable, Sendable {
    case waiting, failed, done
}

/// Pure session-status reducer. No I/O, so tests drive it directly.
public struct SessionBoard: Equatable, Sendable {
    public private(set) var sessions: [String: SessionState] = [:]
    /// Badge of each worktree's PR, by worktree id: from Jean's cached PR state, or from a
    /// later `pr:status-update`, which wins until the cached state changes.
    public private(set) var prBadges: [String: PrBadge] = [:]
    /// The cached PR state each badge was last seeded from.
    private var prCache: [String: PrStatus] = [:]

    public init() {}

    public struct ApplyResult: Equatable, Sendable {
        /// Session that just moved into waiting/done/failed.
        public var alert: SessionState?
        /// Event named a session the board does not know; refetch the snapshot.
        public var needsSnapshot = false
    }

    // MARK: Snapshot

    /// Replaces the board with `snapshot`, keeping live knowledge the snapshot can't carry:
    /// unread flags (`loadUnread` sets them), sticky waits, and anything changed after
    /// `requestedAt` (events that raced the in-flight request).
    public mutating func load(_ snapshot: AllSessionsResponse, requestedAt: Date) {
        var next: [String: SessionState] = [:]
        for entry in snapshot.entries {
            for dto in entry.sessions where dto.archivedAt == nil {
                var state = SessionState(
                    id: dto.id,
                    name: dto.name,
                    projectName: entry.projectName,
                    projectId: entry.projectId ?? "",
                    worktreeId: entry.worktreeId,
                    worktreeName: entry.worktreeName,
                    worktreePath: entry.worktreePath,
                    status: Self.status(of: dto),
                    changedAt: dto.updatedAt.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? requestedAt
                )
                state.delegatedBy = dto.delegatedBy
                if let old = sessions[dto.id] {
                    state.unread = old.unread
                    let snapshotIsQuiet = state.status == .idle || state.status == .failed || state.status == .done
                    // Jean's snapshot has no flag for a secret request: the run just completed.
                    let waitsForSecret = old.status == .waiting(.secret) && old.unread
                    let asksInOpenRun = old.openCodeQuestion != nil && state.status == .running
                    if old.changedAt >= requestedAt || ((old.asksInText || waitsForSecret) && snapshotIsQuiet) || asksInOpenRun {
                        state.status = old.status
                        state.changedAt = old.changedAt
                        state.pendingWait = old.pendingWait
                        state.asksInText = old.asksInText
                        state.secretLabel = old.secretLabel
                        state.openCodeQuestion = old.openCodeQuestion
                    } else if old.status == state.status {
                        state.changedAt = old.changedAt
                    }
                }
                next[dto.id] = state
            }
        }
        sessions = next
    }

    static func status(of dto: AllSessionsResponse.Session) -> SessionStatus {
        if dto.waitingForInput {
            return .waiting(dto.waitingForInputType == "plan" ? .plan : .question)
        }
        if dto.hasPendingApproval { return .waiting(.permission) }
        switch dto.lastRunStatus {
        case "running", "resumable": return .running
        case "completed": return .done
        case "crashed": return .failed
        default: return .idle
        }
    }

    // MARK: Events

    public mutating func apply(_ event: JeanEvent, now: Date) -> ApplyResult {
        let ref: SessionRef
        switch event {
        case .structureChanged, .resync:
            return ApplyResult(needsSnapshot: true)
        case .prStatus(let status):
            // No alert: a PR change never expands the notch or plays a sound.
            prBadges[status.worktreeId] = PrBadge(status)
            return ApplyResult()
        case .unreadChanged, .terminalStarted, .terminalStopped:
            return ApplyResult()
        case .sending(let r), .done(let r, _), .failed(let r), .cancelled(let r),
             .permissionDenied(let r), .permissionRequest(let r, _), .approvalRequest(let r, _), .toolUse(let r, _),
             .secretRequest(let r, _), .openCodeQuestion(let r, _):
            ref = r
        }

        var result = ApplyResult()
        var state = sessions[ref.sessionId] ?? {
            result.needsSnapshot = true
            return placeholder(for: ref, now: now)
        }()
        let before = state.status
        // A run ended with a result: news even when a stale snapshot already showed that status.
        var runEnded = false
        // Any later event of the session ends an OpenCode question: the run went on or ended.
        state.openCodeQuestion = nil

        switch event {
        case .sending:
            state.status = .running
            state.pendingWait = nil
        case .done(_, let waitingForPlan):
            if waitingForPlan {
                state.status = .waiting(.plan)
            } else if let wait = state.pendingWait {
                state.status = .waiting(wait)
            } else {
                state.status = .done
                runEnded = true
            }
            state.pendingWait = nil
        case .failed:
            state.status = .failed
            runEnded = true
            state.pendingWait = nil
        case .cancelled:
            state.status = .idle
            state.pendingWait = nil
        case .permissionDenied:
            state.status = .waiting(.permission)
            state.pendingWait = .permission
        case .approvalRequest(_, let kind):
            state.status = .waiting(kind)
        case .permissionRequest:
            // Mid-run, unlike `permissionDenied`: the run continues once answered.
            state.status = .waiting(.permission)
        case .toolUse(_, let name):
            if let blocking = Self.blockingTools[name] {
                state.status = .waiting(blocking)
                state.pendingWait = blocking
            } else if state.pendingWait == nil {
                // A tool ran: any mid-run approval was answered.
                state.status = .running
            }
        case .openCodeQuestion(_, let question):
            // No `pendingWait`: the question is asked inside the open run, so its end ends the wait.
            state.status = .waiting(.question)
            state.openCodeQuestion = question
        case .secretRequest(_, let label):
            // Like a blocking tool: the wait survives the `chat:done` that ends the run.
            state.status = .waiting(.secret)
            state.pendingWait = .secret
            state.secretLabel = label
        case .structureChanged, .unreadChanged, .resync, .prStatus, .terminalStarted, .terminalStopped:
            break
        }

        if state.status != .waiting(.question) { state.asksInText = false }
        if state.status != .waiting(.secret) { state.secretLabel = nil }
        if state.status != before || runEnded {
            state.changedAt = now
            switch state.status {
            case .waiting, .done, .failed:
                // Jean marks it unread too, unless the user has it open; the next `loadUnread` says.
                state.unread = true
                result.alert = state
            case .idle, .running: break
            }
        }
        sessions[ref.sessionId] = state
        return result
    }

    /// Claude tools that stop the run until the user answers (claude.rs kills the process).
    static let blockingTools: [String: WaitKind] = ["AskUserQuestion": .question, "ExitPlanMode": .plan]

    private func placeholder(for ref: SessionRef, now: Date) -> SessionState {
        let sibling = sessions.values.first { $0.worktreeId == ref.worktreeId }
        return SessionState(
            id: ref.sessionId,
            name: "New session",
            projectName: sibling?.projectName ?? "",
            projectId: sibling?.projectId ?? "",
            worktreeId: ref.worktreeId,
            worktreeName: sibling?.worktreeName ?? "",
            worktreePath: sibling?.worktreePath ?? "",
            status: .idle,
            changedAt: now
        )
    }

    /// Seeds badges from Jean's cached PR states (`list_worktrees`), by worktree id.
    /// Only a changed entry replaces a badge, so a live event stays until Jean saves a newer state.
    public mutating func loadPrCache(_ cache: [String: PrStatus]) {
        for id in Set(cache.keys).union(prCache.keys) where cache[id] != prCache[id] {
            prBadges[id] = cache[id].flatMap(PrBadge.init)
        }
        prCache = cache
    }

    // MARK: Questions asked as text

    /// Moves a finished session to waiting: its last message ends with a question.
    /// The wait stays until the session's next run, or until `clearAsking`.
    public mutating func markAsking(_ sessionId: String) {
        guard sessions[sessionId]?.status == .done else { return }
        sessions[sessionId]?.status = .waiting(.question)
        sessions[sessionId]?.asksInText = true
    }

    /// Undoes `markAsking`: the session is a finished session again, read or not as before.
    public mutating func clearAsking(_ sessionId: String) {
        guard sessions[sessionId]?.asksInText == true else { return }
        sessions[sessionId]?.status = .done
        sessions[sessionId]?.asksInText = false
    }

    // MARK: Mid-run wait answered

    /// The user answered a live permission request: the run that waited on it goes on.
    public mutating func markResumed(_ sessionId: String) {
        guard sessions[sessionId]?.status == .waiting(.permission),
              sessions[sessionId]?.pendingWait == nil
        else { return }
        sessions[sessionId]?.status = .running
    }

    /// The user answered this OpenCode question: the run that waited on it goes on.
    /// Jean sends no event for that, so nothing else ends the wait before the run's next tool use.
    public mutating func markAnswered(_ sessionId: String, questionId: String) {
        guard sessions[sessionId]?.openCodeQuestion?.id == questionId else { return }
        sessions[sessionId]?.status = .running
        sessions[sessionId]?.openCodeQuestion = nil
    }

    // MARK: Unread (Jean's state)

    /// Sets the unread flags from Jean's `list_unread_sessions` ids. A session changed after
    /// `requestedAt` keeps its flag: the event raced the request.
    public mutating func loadUnread(_ ids: Set<String>, requestedAt: Date) {
        for (id, state) in sessions where state.changedAt < requestedAt {
            setUnread(id, ids.contains(id))
        }
    }

    /// Clears the flag before Jean confirms: a row click or Mark All Read asks Jean to do the same.
    public mutating func markRead(_ ids: some Sequence<String>) {
        for id in ids { setUnread(id, false) }
    }

    /// Jean asks for the secret in its window, so once the user opened the session the wait is over.
    private mutating func setUnread(_ id: String, _ unread: Bool) {
        sessions[id]?.unread = unread
        if !unread, sessions[id]?.status == .waiting(.secret), sessions[id]?.pendingWait == nil {
            sessions[id]?.status = .done
            sessions[id]?.secretLabel = nil
        }
    }

    public var unreadIds: Set<String> {
        Set(sessions.values.filter(\.unread).map(\.id))
    }

    // MARK: Views of the board

    /// Visible sessions grouped by worktree, then by lead session. Groups and clusters sort by
    /// urgency, then recency, of their first row; sub-sessions sort the same way under their lead.
    public var visibleGroups: [WorktreeGroup] {
        groups(of: sessions.values.filter { $0.urgency != nil })
    }

    /// How many recent sessions the notch shows.
    public static let recentLimit = 8

    /// The `limit` hidden sessions (idle or read) that changed last, grouped like `visibleGroups`.
    public func recentGroups(limit: Int = recentLimit) -> [WorktreeGroup] {
        let hidden = sessions.values.filter { $0.urgency == nil }.sorted(by: Self.moreUrgent)
        return groups(of: hidden.prefix(limit))
    }

    /// `picked` grouped by worktree, then by lead session. A lead not in `picked` shows as "↳ leadName".
    private func groups(of picked: some Collection<SessionState>) -> [WorktreeGroup] {
        let ids = Set(picked.map(\.id))
        let byWorktree = Dictionary(grouping: picked, by: \.worktreeId)
        let groups = byWorktree.map { worktreeId, members in
            let byLead = Dictionary(grouping: members) { lead(of: $0) }
            let clusters = byLead.map { leadId, rows in
                // `lead(of:)` returns a session on the board.
                let lead = sessions[leadId]!
                let shown = ids.contains(leadId)
                return SessionCluster(
                    id: leadId,
                    lead: shown ? lead : nil,
                    leadName: lead.name,
                    externalLeadName: shown ? externalLeadName(of: lead) : nil,
                    subSessions: rows.filter { $0.id != leadId }.sorted(by: Self.moreUrgent)
                )
            }
            .sorted { Self.moreUrgent($0.sessions[0], $1.sessions[0]) }
            return WorktreeGroup(
                worktreeId: worktreeId,
                projectName: members[0].projectName,
                worktreeName: members[0].worktreeName,
                clusters: clusters
            )
        }
        return groups.sorted { Self.moreUrgent($0.sessions[0], $1.sessions[0]) }
    }

    /// Id of the topmost session in the same worktree that started `session`, directly or
    /// through another sub-session (Jean nests up to 2 levels; the notch indents one).
    /// `session.id` when no such session is on the board.
    private func lead(of session: SessionState) -> String {
        var top = session
        var seen: Set<String> = [session.id]
        while let id = top.delegatedBy?.originSessionId, let parent = sessions[id],
              parent.worktreeId == session.worktreeId {
            // A loop has no top: show the session on its own.
            guard seen.insert(id).inserted else { return session.id }
            top = parent
        }
        return top.id
    }

    /// Name of the session in another worktree (or no longer on the board) that started `lead`.
    private func externalLeadName(of lead: SessionState) -> String? {
        guard let link = lead.delegatedBy else { return nil }
        guard let origin = sessions[link.originSessionId] else { return link.originName }
        return origin.worktreeId == lead.worktreeId ? nil : origin.name
    }

    static func moreUrgent(_ a: SessionState, _ b: SessionState) -> Bool {
        let (ua, ub) = (a.urgency ?? .max, b.urgency ?? .max)
        if ua != ub { return ua < ub }
        if a.changedAt != b.changedAt { return a.changedAt > b.changedAt }
        return a.id < b.id
    }

    public var runningCount: Int {
        sessions.values.count { $0.status == .running }
    }

    public var mostUrgent: Urgency? {
        let unread = sessions.values.filter(\.unread)
        if unread.contains(where: { if case .waiting = $0.status { true } else { false } }) { return .waiting }
        if unread.contains(where: { $0.status == .failed }) { return .failed }
        if unread.contains(where: { $0.status == .done }) { return .done }
        return nil
    }
}
