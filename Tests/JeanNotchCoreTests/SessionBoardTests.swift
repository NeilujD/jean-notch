import Foundation
import Testing
@testable import JeanNotchCore

private let t0 = Date(timeIntervalSince1970: 1_763_400_000)

private func snapshot(_ sessions: [(id: String, json: String)], worktree: String = "w1") throws -> AllSessionsResponse {
    let list = sessions.map { #"{"id":"\#($0.id)","name":"\#($0.id)","updated_at":1763400000\#($0.json)}"# }
    let json = #"""
    {"entries":[{"project_id":"p","project_name":"proj","worktree_id":"\#(worktree)","worktree_name":"main","worktree_path":"/tmp/p","sessions":[\#(list.joined(separator: ","))]}]}
    """#
    return try snakeCaseDecoder.decode(AllSessionsResponse.self, from: Data(json.utf8))
}

private func ref(_ id: String) -> SessionRef { SessionRef(sessionId: id, worktreeId: "w1") }

private func board(_ ids: String...) throws -> SessionBoard {
    var board = SessionBoard()
    board.load(try snapshot(ids.map { ($0, "") }), requestedAt: t0)
    return board
}

@Test func snapshotMapsStatusesAndSkipsArchived() throws {
    var board = SessionBoard()
    board.load(try snapshot([
        ("q", #","waiting_for_input":true,"waiting_for_input_type":"question""#),
        ("r", #","last_run_status":"running""#),
        ("x", #","last_run_status":"crashed""#),
        ("p", #","pending_permission_denials":[{"tool_name":"Bash"}]"#),
        ("d", #","last_run_status":"completed""#),
        ("i", #","last_run_status":"cancelled""#),
        ("a", #","archived_at":1"#),
    ]), requestedAt: t0)
    #expect(board.sessions["q"]?.status == .waiting(.question))
    #expect(board.sessions["r"]?.status == .running)
    #expect(board.sessions["x"]?.status == .failed)
    #expect(board.sessions["p"]?.status == .waiting(.permission))
    #expect(board.sessions["d"]?.status == .done)
    #expect(board.sessions["i"]?.status == .idle)
    #expect(board.sessions["a"] == nil)
}

@Test func runThenDoneAlertsAndStaysUnreadUntilRead() throws {
    var board = try board("s")
    #expect(board.apply(.sending(ref("s")), now: t0).alert == nil)
    #expect(board.sessions["s"]?.status == .running)
    #expect(board.runningCount == 1)

    let result = board.apply(.done(ref("s"), waitingForPlan: false), now: t0)
    #expect(result.alert?.status == .done)
    #expect(board.sessions["s"]?.unread == true)
    #expect(board.mostUrgent == .done)
    #expect(board.visibleGroups.count == 1)

    board.markRead(["s"])
    #expect(board.mostUrgent == nil)
    #expect(board.visibleGroups.isEmpty)
}

@Test func doneWithPlanWaits() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    let result = board.apply(.done(ref("s"), waitingForPlan: true), now: t0)
    #expect(result.alert?.status == .waiting(.plan))
}

@Test func claudeBlockingToolSurvivesDone() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    let ask = board.apply(.toolUse(ref("s"), name: "AskUserQuestion"), now: t0)
    #expect(ask.alert?.status == .waiting(.question))
    // Same status: no second alert, and done keeps the wait.
    #expect(board.apply(.done(ref("s"), waitingForPlan: false), now: t0).alert == nil)
    #expect(board.sessions["s"]?.status == .waiting(.question))
    // Next send clears it.
    _ = board.apply(.sending(ref("s")), now: t0)
    #expect(board.sessions["s"]?.status == .running)
}

@Test func permissionDeniedSurvivesDone() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    _ = board.apply(.permissionDenied(ref("s")), now: t0)
    _ = board.apply(.done(ref("s"), waitingForPlan: false), now: t0)
    #expect(board.sessions["s"]?.status == .waiting(.permission))
}

@Test func midRunApprovalResumesOnNextTool() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    _ = board.apply(.approvalRequest(ref("s"), .permission), now: t0)
    #expect(board.mostUrgent == .waiting)
    _ = board.apply(.toolUse(ref("s"), name: "Bash"), now: t0)
    #expect(board.sessions["s"]?.status == .running)
}

@Test func errorAndCancel() throws {
    var board = try board("a", "b")
    _ = board.apply(.sending(ref("a")), now: t0)
    #expect(board.apply(.failed(ref("a")), now: t0).alert?.status == .failed)
    #expect(board.mostUrgent == .failed)
    _ = board.apply(.sending(ref("b")), now: t0)
    #expect(board.apply(.cancelled(ref("b")), now: t0).alert == nil)
    #expect(board.sessions["b"]?.status == .idle)
}

@Test func unknownSessionAsksForSnapshot() throws {
    var board = try board("s")
    let result = board.apply(.sending(ref("new")), now: t0)
    #expect(result.needsSnapshot)
    #expect(board.sessions["new"]?.status == .running)
    #expect(board.sessions["new"]?.projectName == "proj")
    #expect(board.apply(.resync, now: t0).needsSnapshot)
}

@Test func sortsByUrgencyThenRecency() throws {
    var board = try board("run", "done", "fail", "wait", "idle")
    _ = board.apply(.sending(ref("done")), now: t0)
    _ = board.apply(.done(ref("done"), waitingForPlan: false), now: t0.addingTimeInterval(4))
    _ = board.apply(.sending(ref("run")), now: t0.addingTimeInterval(5))
    _ = board.apply(.sending(ref("fail")), now: t0)
    _ = board.apply(.failed(ref("fail")), now: t0.addingTimeInterval(1))
    _ = board.apply(.approvalRequest(ref("wait"), .question), now: t0)
    #expect(board.visibleGroups.first?.sessions.map(\.id) == ["wait", "fail", "run", "done"])
}

@Test func groupsSortByTheirMostUrgentSession() throws {
    var board = SessionBoard()
    var entries = try snapshot([("a", "")], worktree: "w1").entries
    entries += try snapshot([("b", "")], worktree: "w2").entries
    board.load(AllSessionsResponse(entries: entries), requestedAt: t0)
    _ = board.apply(.sending(SessionRef(sessionId: "a", worktreeId: "w1")), now: t0)
    _ = board.apply(.approvalRequest(SessionRef(sessionId: "b", worktreeId: "w2"), .plan), now: t0)
    #expect(board.visibleGroups.map(\.worktreeId) == ["w2", "w1"])
}

@Test func snapshotKeepsUnreadFlagAndNewerLiveState() throws {
    var board = try board("done", "live")
    _ = board.apply(.sending(ref("done")), now: t0)
    _ = board.apply(.done(ref("done"), waitingForPlan: false), now: t0)
    // An event that raced the in-flight snapshot request.
    let requestedAt = t0.addingTimeInterval(10)
    _ = board.apply(.sending(ref("live")), now: t0.addingTimeInterval(11))

    board.load(try snapshot([("done", #","last_run_status":"completed""#), ("live", "")]), requestedAt: requestedAt)
    #expect(board.sessions["done"]?.status == .done)
    #expect(board.sessions["done"]?.unread == true)
    #expect(board.sessions["live"]?.status == .running)
}

@Test func snapshotOverridesStaleLiveState() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    board.load(try snapshot([("s", #","last_run_status":"completed""#)]), requestedAt: t0.addingTimeInterval(60))
    #expect(board.sessions["s"]?.status == .done)
    #expect(board.runningCount == 0)
}

@Test func textQuestionWaitSurvivesSnapshotsUntilTheNextRun() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    _ = board.apply(.done(ref("s"), waitingForPlan: false), now: t0)
    board.markAsking("s")
    #expect(board.sessions["s"]?.status == .waiting(.question))
    #expect(board.mostUrgent == .waiting)

    board.load(try snapshot([("s", #","last_run_status":"completed""#)]), requestedAt: t0.addingTimeInterval(60))
    #expect(board.sessions["s"]?.status == .waiting(.question))

    _ = board.apply(.sending(ref("s")), now: t0.addingTimeInterval(61))
    _ = board.apply(.done(ref("s"), waitingForPlan: false), now: t0.addingTimeInterval(62))
    board.load(try snapshot([("s", #","last_run_status":"completed""#)]), requestedAt: t0.addingTimeInterval(120))
    #expect(board.sessions["s"]?.status == .done)
}

@Test func clearAskingEndsOnlyATextQuestionWait() throws {
    var board = try board("text", "tool", "idle")
    for id in ["text", "tool"] { _ = board.apply(.sending(ref(id)), now: t0) }
    _ = board.apply(.done(ref("text"), waitingForPlan: false), now: t0)
    _ = board.apply(.toolUse(ref("tool"), name: "AskUserQuestion"), now: t0)
    for id in ["text", "tool", "idle"] { board.markAsking(id) }
    #expect(board.sessions["idle"]?.status == .idle)

    for id in ["text", "tool"] { board.clearAsking(id) }
    #expect(board.sessions["text"]?.status == .done)
    #expect(board.sessions["text"]?.unread == true)
    #expect(board.sessions["tool"]?.status == .waiting(.question))
}

@Test func planWaitComesFromTheSnapshotOrExitPlanModeAndEndsOnTheNextRun() throws {
    var board = SessionBoard()
    board.load(try snapshot([
        ("snap", #","last_run_status":"completed","waiting_for_input":true,"waiting_for_input_type":"plan""#),
        ("live", ""),
    ]), requestedAt: t0)
    #expect(board.sessions["snap"]?.status == .waiting(.plan))

    _ = board.apply(.sending(ref("live")), now: t0)
    #expect(board.apply(.toolUse(ref("live"), name: "ExitPlanMode"), now: t0).alert?.status == .waiting(.plan))
    _ = board.apply(.done(ref("live"), waitingForPlan: false), now: t0)
    #expect(board.sessions["live"]?.status == .waiting(.plan))

    // Approved in Jean's window: the snapshot clears the wait, and the approval starts a run.
    board.load(try snapshot([("snap", #","last_run_status":"completed""#), ("live", "")]), requestedAt: t0.addingTimeInterval(60))
    #expect(board.sessions["snap"]?.status == .done)
    _ = board.apply(.sending(ref("live")), now: t0.addingTimeInterval(61))
    #expect(board.sessions["live"]?.status == .running)
}

@Test func livePermissionRequestWaitsMidRunAndResumes() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    let request = PermissionRequest(rpcId: 1, toolName: "Bash", toolUseId: "tu", input: "ls")
    let result = board.apply(.permissionRequest(ref("s"), [request]), now: t0)
    #expect(result.alert?.status == .waiting(.permission))
    #expect(board.mostUrgent == .waiting)

    board.markResumed("s")
    #expect(board.sessions["s"]?.status == .running)

    // Unlike an after-the-fact denial, the wait does not outlive the run.
    _ = board.apply(.permissionRequest(ref("s"), [request]), now: t0)
    _ = board.apply(.done(ref("s"), waitingForPlan: false), now: t0)
    #expect(board.sessions["s"]?.status == .done)
}

@Test func resumeLeavesAfterTheFactDenialWaiting() throws {
    var board = try board("s")
    _ = board.apply(.permissionDenied(ref("s")), now: t0)
    board.markResumed("s")
    #expect(board.sessions["s"]?.status == .waiting(.permission))
}

private func pr(_ state: String, check: String? = nil, review: String? = nil) -> PrStatus {
    PrStatus(worktreeId: "w1", number: 12, state: state, reviewDecision: review, checkStatus: check)
}

@Test func mapsEachPrStateToOneBadge() {
    #expect(PrBadge(pr("merged", check: "failure"))?.kind == .merged)
    #expect(PrBadge(pr("open", check: "failure", review: "changes_requested"))?.kind == .ciFailing)
    #expect(PrBadge(pr("open", check: "error"))?.kind == .ciFailing)
    #expect(PrBadge(pr("open", check: "pending", review: "changes_requested"))?.kind == .changesRequested)
    #expect(PrBadge(pr("open", check: "pending"))?.kind == .ciRunning)
    #expect(PrBadge(pr("open", check: "success", review: "approved"))?.kind == .ready)
    #expect(PrBadge(pr("open"))?.kind == .ready)
    #expect(PrBadge(pr("closed", check: "failure")) == nil)
    #expect(PrBadge(pr("open", check: "failure"))?.label == "CI failing · #12")
    #expect(PrBadge(pr("merged"))?.label == "Merged")
}

@Test func prStatusUpdateReplacesTheWorktreeBadgeWithoutAlert() throws {
    var board = try board("a")
    let before = board.sessions
    let first = board.apply(.prStatus(pr("open", check: "pending")), now: t0)
    #expect(first == SessionBoard.ApplyResult())
    #expect(board.prBadges["w1"]?.kind == .ciRunning)
    _ = board.apply(.prStatus(pr("open", check: "success")), now: t0)
    #expect(board.prBadges["w1"]?.kind == .ready)
    _ = board.apply(.prStatus(pr("closed")), now: t0)
    #expect(board.prBadges["w1"] == nil)
    #expect(board.sessions == before)
}

private func cached(_ display: String?, check: String? = nil, number: Int? = 12) -> PrStatus? {
    CachedWorktreePr(id: "w1", prNumber: number, cachedPrStatus: display, cachedCheckStatus: check).status
}

@Test func mapsJeansCachedPrStateToABadge() {
    #expect(cached("merged", check: "failure").flatMap(PrBadge.init)?.kind == .merged)
    #expect(cached("review", check: "error").flatMap(PrBadge.init)?.kind == .ciFailing)
    #expect(cached("open", check: "pending").flatMap(PrBadge.init)?.kind == .ciRunning)
    #expect(cached("draft", check: "success").flatMap(PrBadge.init)?.kind == .ready)
    #expect(cached("review").flatMap(PrBadge.init)?.kind == .ready)
    #expect(cached("closed", check: "failure").flatMap(PrBadge.init) == nil)
    #expect(cached(nil) == nil)
    #expect(cached("open", number: nil) == nil)
}

@Test func liveEventWinsOverTheCacheUntilTheCacheChanges() throws {
    var board = try board("a")
    board.loadPrCache(["w1": cached("open", check: "success")!])
    #expect(board.prBadges["w1"]?.kind == .ready)
    _ = board.apply(.prStatus(pr("open", check: "success", review: "changes_requested")), now: t0)
    board.loadPrCache(["w1": cached("open", check: "success")!])
    #expect(board.prBadges["w1"]?.kind == .changesRequested)
    board.loadPrCache(["w1": cached("open", check: "failure")!])
    #expect(board.prBadges["w1"]?.kind == .ciFailing)
    board.loadPrCache([:])
    #expect(board.prBadges["w1"] == nil)
}

// MARK: Unread from Jean

private func unreadResponse(_ ids: String...) -> Data {
    let sessions = ids.map { #"{"id":"\#($0)","name":"\#($0)","last_run_status":"completed","last_opened_at":0}"# }
    let json = #"""
    {"type":"response","id":"1","data":{"entries":[{"project_id":"p","project_name":"proj","worktree_id":"w1","worktree_name":"main","worktree_path":"/tmp/p","sessions":[\#(sessions.joined(separator: ","))]}]}}
    """#
    return Data(json.utf8)
}

@Test func showsTheFinishedSessionsJeanCountsUnread() throws {
    var board = SessionBoard()
    board.load(try snapshot([
        ("new", #","last_run_status":"completed""#),
        ("old", #","last_run_status":"completed""#),
        ("fail", #","last_run_status":"crashed""#),
        ("ask", #","waiting_for_input":true"#),
    ]), requestedAt: t0)
    #expect(board.visibleGroups.isEmpty)

    let ids = try UnreadSessions.ids(from: unreadResponse("new", "fail", "ask"))
    board.loadUnread(ids, requestedAt: t0.addingTimeInterval(1))
    #expect(board.visibleGroups.first?.sessions.map(\.id) == ["ask", "fail", "new"])
    #expect(board.mostUrgent == .waiting)
    #expect(board.unreadIds == ["new", "fail", "ask"])
}

@Test func sessionOpenedInJeanLeavesTheNotch() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    _ = board.apply(.done(ref("s"), waitingForPlan: false), now: t0)
    // The refetch after `chat:done`: Jean has it unread.
    board.loadUnread(["s"], requestedAt: t0.addingTimeInterval(1))
    #expect(board.visibleGroups.count == 1)

    // The user opened it in Jean.
    board.loadUnread([], requestedAt: t0.addingTimeInterval(30))
    #expect(board.visibleGroups.isEmpty)
    #expect(board.mostUrgent == nil)
}

@Test func unreadRefetchThatRacedARunEndKeepsTheNewResult() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    let requestedAt = t0.addingTimeInterval(10)
    _ = board.apply(.done(ref("s"), waitingForPlan: false), now: t0.addingTimeInterval(11))
    board.loadUnread([], requestedAt: requestedAt)
    #expect(board.sessions["s"]?.unread == true)
}

@Test func markAllReadClearsEveryRow() throws {
    var board = try board("a", "b", "c")
    board.loadUnread(["a", "b"], requestedAt: t0.addingTimeInterval(1))
    _ = board.apply(.failed(ref("c")), now: t0.addingTimeInterval(2))
    #expect(board.unreadIds == ["a", "b", "c"])

    board.markRead(board.unreadIds)
    #expect(board.unreadIds.isEmpty)
    #expect(board.visibleGroups.isEmpty)
    #expect(board.mostUrgent == nil)
}

@Test func markReadArgsMatchJeansCommand() {
    let args = UnreadSessions.markReadArgs(["b", "a"])
    #expect(UnreadSessions.markReadCommand == "set_sessions_last_opened_bulk")
    #expect(Array(args.keys) == ["sessionIds"])
    #expect(args["sessionIds"] as? [String] == ["a", "b"])
}

@Test func runEndAlertsEvenAfterAStaleSnapshotShowedItDone() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    // Jean had not saved the new run yet.
    board.load(try snapshot([("s", #","last_run_status":"completed""#)]), requestedAt: t0.addingTimeInterval(1))
    #expect(board.sessions["s"]?.status == .done)
    #expect(board.apply(.done(ref("s"), waitingForPlan: false), now: t0.addingTimeInterval(2)).alert?.status == .done)
    #expect(board.sessions["s"]?.unread == true)
}

@Test func secretRequestWaitsThroughDone() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    let ask = board.apply(.secretRequest(ref("s"), label: "OpenAI API key"), now: t0)
    // A waiting alert: the waiting sound, not the done sound.
    #expect(ask.alert?.status == .waiting(.secret))
    #expect(board.apply(.done(ref("s"), waitingForPlan: false), now: t0).alert == nil)
    #expect(board.sessions["s"]?.status == .waiting(.secret))
    #expect(board.sessions["s"]?.secretLabel == "OpenAI API key")
    #expect(board.mostUrgent == .waiting)
}

@Test func nextRunEndsSecretWait() throws {
    var board = try board("s")
    _ = board.apply(.secretRequest(ref("s"), label: "Token"), now: t0)
    _ = board.apply(.done(ref("s"), waitingForPlan: false), now: t0)
    _ = board.apply(.sending(ref("s")), now: t0)
    #expect(board.sessions["s"]?.status == .running)
    #expect(board.sessions["s"]?.secretLabel == nil)
}

@Test func readingEndsSecretWait() throws {
    var board = try board("a", "b")
    for id in ["a", "b"] {
        _ = board.apply(.secretRequest(ref(id), label: "Token"), now: t0)
        _ = board.apply(.done(ref(id), waitingForPlan: false), now: t0)
    }
    board.markRead(["a"])
    #expect(board.sessions["a"]?.status == .done)
    #expect(board.sessions["a"]?.secretLabel == nil)
    board.loadUnread([], requestedAt: t0.addingTimeInterval(1))
    #expect(board.sessions["b"]?.status == .done)
}

@Test func readMidRunDoesNotEndSecretWaitEarly() throws {
    var board = try board("s")
    _ = board.apply(.secretRequest(ref("s"), label: "Token"), now: t0)
    board.markRead(["s"])
    // The run has not ended yet: done keeps the wait and plays no second alert.
    #expect(board.apply(.done(ref("s"), waitingForPlan: false), now: t0).alert == nil)
    #expect(board.sessions["s"]?.status == .waiting(.secret))
}

@Test func snapshotKeepsUnreadSecretWait() throws {
    var board = try board("s")
    _ = board.apply(.secretRequest(ref("s"), label: "Token"), now: t0)
    _ = board.apply(.done(ref("s"), waitingForPlan: false), now: t0)
    // Jean's snapshot only says the run completed.
    board.load(try snapshot([("s", #","last_run_status":"completed""#)]), requestedAt: t0.addingTimeInterval(1))
    #expect(board.sessions["s"]?.status == .waiting(.secret))
    #expect(board.sessions["s"]?.secretLabel == "Token")
}

private let openCodeQuestion = PendingQuestion(
    id: "call_1", situation: "",
    questions: [.init(question: "Which color?", options: [.init(label: "Red"), .init(label: "Blue")])],
    form: .openCode
)

@Test func openCodeQuestionWaitsUntilTheRunGoesOn() throws {
    var board = try board("s")
    _ = board.apply(.sending(ref("s")), now: t0)
    let ask = board.apply(.openCodeQuestion(ref("s"), openCodeQuestion), now: t0)
    #expect(ask.alert?.status == .waiting(.question))
    #expect(board.sessions["s"]?.openCodeQuestion == openCodeQuestion)

    // Jean's snapshot shows the open run as running: the question stays.
    board.load(try snapshot([("s", #","last_run_status":"running""#)]), requestedAt: t0.addingTimeInterval(5))
    #expect(board.sessions["s"]?.status == .waiting(.question))
    #expect(board.sessions["s"]?.openCodeQuestion == openCodeQuestion)

    // Answered in Jean's window: the run's next tool use ends the wait.
    _ = board.apply(.toolUse(ref("s"), name: "Read"), now: t0)
    #expect(board.sessions["s"]?.status == .running)
    #expect(board.sessions["s"]?.openCodeQuestion == nil)
}

@Test func openCodeQuestionEndsWithItsRun() throws {
    for end in [JeanEvent.done(ref("s"), waitingForPlan: false), .failed(ref("s")), .cancelled(ref("s"))] {
        var board = try board("s")
        _ = board.apply(.openCodeQuestion(ref("s"), openCodeQuestion), now: t0)
        _ = board.apply(end, now: t0)
        #expect(board.sessions["s"]?.openCodeQuestion == nil, "\(end)")
        #expect(board.sessions["s"]?.status != .waiting(.question), "\(end)")
    }

    // A snapshot that shows the run ended drops the question.
    var board = try board("s")
    _ = board.apply(.openCodeQuestion(ref("s"), openCodeQuestion), now: t0)
    board.load(try snapshot([("s", #","last_run_status":"completed""#)]), requestedAt: t0.addingTimeInterval(5))
    #expect(board.sessions["s"]?.status == .done)
    #expect(board.sessions["s"]?.openCodeQuestion == nil)
}

@Test func answeredOpenCodeQuestionResumesTheRun() throws {
    var board = try board("s")
    _ = board.apply(.openCodeQuestion(ref("s"), openCodeQuestion), now: t0)
    board.markAnswered("s", questionId: "other")
    #expect(board.sessions["s"]?.status == .waiting(.question))
    board.markAnswered("s", questionId: "call_1")
    #expect(board.sessions["s"]?.status == .running)
    #expect(board.sessions["s"]?.openCodeQuestion == nil)
}

// MARK: Sub-sessions

/// A session JSON entry: `lead` makes it a sub-session of that session id in `leadWorktree`.
private func sub(_ id: String, _ status: String = "running", lead: String? = nil, leadWorktree: String = "w1",
                 leadName: String? = nil, updatedAt: Int = 1763400000) -> String {
    var link = ""
    if let lead {
        let name = leadName.map { #","origin_name":"\#($0)""# } ?? ""
        link = #","delegated_by":{"origin_session_id":"\#(lead)","origin_worktree_id":"\#(leadWorktree)"\#(name)}"#
    }
    return #"{"id":"\#(id)","name":"\#(id)","updated_at":\#(updatedAt),"last_run_status":"\#(status)"\#(link)}"#
}

private func board(_ worktrees: [String: [String]]) throws -> SessionBoard {
    let entries = worktrees.sorted { $0.key < $1.key }.map { id, sessions in
        #"{"project_id":"p","project_name":"proj","worktree_id":"\#(id)","worktree_name":"\#(id)","worktree_path":"/tmp/\#(id)","sessions":[\#(sessions.joined(separator: ","))]}"#
    }
    let json = #"{"entries":[\#(entries.joined(separator: ","))]}"#
    var board = SessionBoard()
    board.load(try snakeCaseDecoder.decode(AllSessionsResponse.self, from: Data(json.utf8)), requestedAt: t0)
    return board
}

@Test func snapshotDecodesDelegatedBy() throws {
    let board = try board(["w1": [sub("a", lead: "lead", leadName: "Lead"), sub("b")]])
    #expect(board.sessions["a"]?.delegatedBy == .init(originSessionId: "lead", originWorktreeId: "w1", originName: "Lead"))
    #expect(board.sessions["b"]?.delegatedBy == nil)
}

@Test func subSessionsNestUnderTheirLeadInUrgencyOrder() throws {
    // lead2 runs; its subs are older, still listed under it. "solo" started nothing.
    var board = try board(["w1": [
        sub("lead", updatedAt: 1763400010), sub("solo", updatedAt: 1763400020),
        sub("a", lead: "lead", updatedAt: 1763400001), sub("b", "crashed", lead: "lead"),
    ]])
    board.loadUnread(["b"], requestedAt: t0.addingTimeInterval(60))
    let group = try #require(board.visibleGroups.first)
    #expect(group.clusters.map(\.id) == ["solo", "lead"])
    let lead = group.clusters[1]
    #expect(lead.lead?.id == "lead")
    #expect(lead.subSessions.map(\.id) == ["b", "a"])
    #expect(lead.externalLeadName == nil)
    #expect(group.sessions.map(\.id) == ["solo", "lead", "b", "a"])
}

@Test func sessionsWithoutLeadStayFlat() throws {
    let board = try board(["w1": [sub("x"), sub("y")]])
    let group = try #require(board.visibleGroups.first)
    #expect(group.clusters.allSatisfy { $0.subSessions.isEmpty && $0.lead?.id == $0.id })
}

@Test func hiddenLeadStillGroupsItsVisibleSubSessions() throws {
    // The lead finished and was read: hidden. Its running subs keep a "↳ lead" header.
    let board = try board(["w1": [sub("lead", "completed"), sub("a", lead: "lead"), sub("b", lead: "lead")]])
    let cluster = try #require(board.visibleGroups.first?.clusters.first)
    #expect(cluster.lead == nil)
    #expect(cluster.leadName == "lead")
    #expect(Set(cluster.subSessions.map(\.id)) == ["a", "b"])
    #expect(board.visibleGroups.first?.clusters.count == 1)
}

@Test func leadInAnotherWorktreeIsACaption() throws {
    let board = try board([
        "w1": [sub("lead")],
        "w2": [sub("a", lead: "lead", leadName: "stale name"), sub("gone", lead: "deleted", leadWorktree: "w9", leadName: "Old lead")],
    ])
    let w2 = try #require(board.visibleGroups.first { $0.worktreeId == "w2" })
    let captions = Dictionary(uniqueKeysWithValues: w2.clusters.map { ($0.id, $0.externalLeadName) })
    // The board's own name for the lead wins; Jean's name covers a lead not on the board.
    #expect(captions == ["a": "lead", "gone": "Old lead"])
    #expect(w2.clusters.allSatisfy { $0.lead != nil && $0.subSessions.isEmpty })
}

@Test func secondLevelSubSessionsIndentOnceUnderTheTopLead() throws {
    let board = try board(["w1": [sub("lead"), sub("a", lead: "lead"), sub("aa", lead: "a")]])
    let cluster = try #require(board.visibleGroups.first?.clusters.first)
    #expect(cluster.lead?.id == "lead")
    #expect(Set(cluster.subSessions.map(\.id)) == ["a", "aa"])
}

@Test func delegationCycleDoesNotHang() throws {
    let board = try board(["w1": [sub("a", lead: "b"), sub("b", lead: "a")]])
    #expect(board.visibleGroups.first?.sessions.count == 2)
}

@Test func rowLimitCountsSessionsNotHeaders() throws {
    let board = try board(["w1": [
        sub("lead", "completed"), sub("a", lead: "lead"), sub("b", lead: "lead"),
        sub("solo", updatedAt: 1763399000),
    ]])
    let shown = WorktreeGroup.limit(board.visibleGroups, to: 2)
    #expect(shown.flatMap(\.sessions).count == 2)
    #expect(shown.first?.clusters.count == 1)
    #expect(shown.first?.clusters.first?.lead == nil)
}

@Test func recentGroupsListHiddenSessionsNewestFirst() throws {
    // Visible: "run" (running) and "new" (done, unread). Hidden: the read and idle ones.
    var board = try board(["w1": [
        sub("run"), sub("new", "completed"),
        sub("old", "completed", updatedAt: 1763400001), sub("mid", "crashed", updatedAt: 1763400002),
        sub("last", "cancelled", updatedAt: 1763400003),
    ]])
    board.loadUnread(["new"], requestedAt: t0.addingTimeInterval(60))
    #expect(board.recentGroups(limit: 10).flatMap(\.sessions).map(\.id) == ["last", "mid", "old"])
    #expect(board.recentGroups(limit: 2).flatMap(\.sessions).map(\.id) == ["last", "mid"])

    board.markRead(["new"])
    #expect(board.recentGroups(limit: 10).flatMap(\.sessions).map(\.id).contains("new"))
}

@Test func recentSubSessionOfAVisibleLeadShowsTheLeadAsACaption() throws {
    let board = try board(["w1": [sub("lead"), sub("a", "completed", lead: "lead")]])
    let cluster = try #require(board.recentGroups(limit: 10).first?.clusters.first)
    #expect(cluster.lead == nil)
    #expect(cluster.leadName == "lead")
    #expect(cluster.subSessions.map(\.id) == ["a"])
}
