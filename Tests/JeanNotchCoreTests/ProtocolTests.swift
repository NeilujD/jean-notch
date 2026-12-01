import Foundation
import Testing
@testable import JeanNotchCore

// Samples follow the shapes in Jean's jean-core/src/http_server/websocket.rs
// (envelope, heartbeat, InvokeResponse) and chat/*.rs event structs.

private func parse(_ json: String) throws -> ServerMessage {
    try ServerMessage.parse(Data(json.utf8))
}

private let ref = SessionRef(sessionId: "s1", worktreeId: "w1")

@Test func parsesChatDone() throws {
    let message = try parse(#"{"type":"event","event":"chat:done","payload":{"session_id":"s1","worktree_id":"w1","waiting_for_plan":true}}"#)
    #expect(message == .event(.done(ref, waitingForPlan: true)))
}

@Test func parsesToolUseAndIgnoresExtraFields() throws {
    let message = try parse(#"{"type":"event","event":"chat:tool_use","payload":{"session_id":"s1","worktree_id":"w1","id":"t1","name":"AskUserQuestion","input":{"questions":[]}}}"#)
    #expect(message == .event(.toolUse(ref, name: "AskUserQuestion")))
}

@Test func mapsApprovalEventsToWaitKinds() throws {
    let question = try parse(#"{"type":"event","event":"chat:codex_user_input_request","payload":{"session_id":"s1","worktree_id":"w1","request_id":"r"}}"#)
    let permission = try parse(#"{"type":"event","event":"chat:opencode_permission_request","payload":{"session_id":"s1","worktree_id":"w1"}}"#)
    #expect(question == .event(.approvalRequest(ref, .question)))
    #expect(permission == .event(.approvalRequest(ref, .permission)))
}

@Test func parsesResyncAndStructureEvents() throws {
    #expect(try parse(#"{"type":"event","event":"ws:resync","payload":{}}"#) == .event(.resync))
    #expect(try parse(#"{"type":"event","event":"session-renamed","payload":{"session_id":"s1"}}"#) == .event(.structureChanged))
    #expect(try parse(#"{"type":"event","event":"cache:invalidate","payload":{"keys":["sessions"]}}"#) == .event(.structureChanged))
    #expect(try parse(#"{"type":"event","event":"cache:invalidate","payload":{"keys":["unread-sessions"]}}"#) == .event(.unreadChanged))
    #expect(try parse(#"{"type":"event","event":"cache:invalidate","payload":{"keys":["preferences"]}}"#) == .event(nil))
}

@Test func dropsUnknownEventsAndEventsWithoutIds() throws {
    #expect(try parse(#"{"type":"event","event":"chat:chunk","payload":{"session_id":"s1","worktree_id":"w1","content":"x"}}"#) == .event(nil))
    #expect(try parse(#"{"type":"event","event":"chat:done","payload":{"session_id":"s1"}}"#) == .event(nil))
}

@Test func parsesHeartbeatResponseAndError() throws {
    #expect(try parse(#"{"type":"heartbeat","interval_ms":5000}"#) == .heartbeat)
    let raw = #"{"type":"response","id":"abc","data":null}"#
    #expect(try parse(raw) == .response(id: "abc", raw: Data(raw.utf8)))
    #expect(try parse(#"{"type":"error","id":"abc","error":"boom"}"#) == .error(id: "abc", message: "boom"))
}

@Test func decodesAllSessionsSnapshot() throws {
    let raw = Data(#"""
    {"type":"response","id":"1","data":{"entries":[{
      "project_id":"p1","project_name":"jean","worktree_id":"w1","worktree_name":"main","worktree_path":"/tmp/jean",
      "sessions":[
        {"id":"a","name":"Plan","updated_at":1763400000,"last_run_status":"completed","waiting_for_input":true,"waiting_for_input_type":"plan"},
        {"id":"b","name":"Codex","updated_at":1763400000,"pending_codex_permission_requests":[{"rpc_id":1}]},
        {"id":"c","name":"Old","updated_at":1763400000,"archived_at":1763400100},
        {"id":"d","name":"Run","updated_at":1763400000,"last_run_status":"running","pending_permission_denials":[]}
      ]}]}}
    """#.utf8)
    let snapshot = try ServerMessage.decodeData(AllSessionsResponse.self, from: raw)
    let sessions = snapshot.entries[0].sessions
    #expect(snapshot.entries[0].worktreePath == "/tmp/jean")
    #expect(sessions.map(\.id) == ["a", "b", "c", "d"])
    #expect(sessions[0].waitingForInputType == "plan")
    #expect(sessions[1].hasPendingApproval)
    #expect(sessions[2].archivedAt == 1763400100)
    #expect(!sessions[3].hasPendingApproval)
    #expect(sessions[3].lastRunStatus == "running")
}

@Test func preferencesReadPortAndTokenAndRefuseRemoteHosts() throws {
    let config = try Preferences.parse(Data(#"{"http_server_port":4000,"http_server_token":"secret","http_server_bind_host":"0.0.0.0"}"#.utf8))
    #expect(config.webSocketURL.absoluteString == "ws://127.0.0.1:4000/ws")
    #expect(config.token == "secret")
    #expect(!config.description.contains("secret"))
    #expect(throws: PreferencesError.self) {
        try Preferences.parse(Data(#"{"http_server_bind_host":"192.168.1.5"}"#.utf8))
    }
}

@Test func decodesSessionTokenUsage() throws {
    let raw = Data(#"{"type":"response","id":"1","data":{"app_data_dir":"/x","run_log_files":[],"total_usage":{"input_tokens":82,"output_tokens":22012,"cache_read_input_tokens":3109257,"cache_creation_input_tokens":98820}}}"#.utf8)
    let info = try ServerMessage.decodeData(SessionDebugInfo.self, from: raw)
    #expect(info.totalUsage == TokenUsage(input: 82, output: 22012, cacheRead: 3_109_257, cacheCreation: 98820))
    #expect(info.totalUsage.total == 3_230_171)
    #expect(info.latestUsage == nil)
}

@Test func takesContextSizeFromTheLastRunWithUsage() throws {
    let run = #"{"run_id":"%@","path":"/x","status":"completed","user_message_preview":"hi"%@}"#
    let usage = #","usage":{"input_tokens":%d,"output_tokens":900,"cache_read_input_tokens":140000,"cache_creation_input_tokens":1500}"#
    let runs = [
        String(format: run, "a", String(format: usage, 10)),
        String(format: run, "b", String(format: usage, 30)),
        String(format: run, "c", ""), // still running: no usage yet
    ].joined(separator: ",")
    let raw = Data(#"{"type":"response","id":"1","data":{"run_log_files":[\#(runs)],"total_usage":{"input_tokens":40,"output_tokens":1800,"cache_read_input_tokens":280000,"cache_creation_input_tokens":3000}}}"#.utf8)
    let info = try ServerMessage.decodeData(SessionDebugInfo.self, from: raw)
    #expect(info.latestUsage == TokenUsage(input: 30, output: 900, cacheRead: 140_000, cacheCreation: 1500))
    // Context = input + cache reads + cache writes; output tokens are not in the prompt.
    #expect(info.latestUsage?.context == 141_530)
    #expect(TokenUsage.format(141_530) == "141k")
}

@Test func formatsTokenCountsCompactly() {
    #expect(TokenUsage.format(950) == "950")
    #expect(TokenUsage.format(9_999) == "9.9k")
    #expect(TokenUsage.format(12_400) == "12k")
    #expect(TokenUsage.format(3_230_171) == "3.2M")
    #expect(TokenUsage.format(42_090_055) == "42M")
}

private func usage(_ json: String) throws -> ProviderUsage {
    try ServerMessage.decodeData(ProviderUsage.self, from: Data(#"{"type":"response","id":"1","data":\#(json)}"#.utf8))
}

@Test func decodesClaudeUsageWithFiveHourSession() throws {
    let claude = try usage(#"{"planType":"team","planTier":null,"session":{"usedPercent":1.0,"resetsAt":1795017600},"weekly":{"usedPercent":29.0,"resetsAt":1795485600},"sonnetWeekly":null,"extraUsageSpent":0,"extraUsageLimit":0,"fetchedAt":1794999902}"#)
    #expect(claude.limits(for: .claude) == [
        .init(label: "5h", window: UsageWindow(usedPercent: 1, resetsAt: 1_795_017_600), windowSeconds: 18_000),
        .init(label: "week", window: UsageWindow(usedPercent: 29, resetsAt: 1_795_485_600), windowSeconds: 604_800),
    ])
    #expect(claude.peakPercent == 29)
}

@Test func decodesCodexUsageAndLabelsWindowsByLength() throws {
    let codex = try usage(#"{"planType":"plus","session":{"usedPercent":91.5,"resetsAt":1,"limitWindowSeconds":18000},"weekly":{"usedPercent":40,"resetsAt":2,"limitWindowSeconds":604800},"reviews":null,"creditsRemaining":null,"rateLimitReachedType":null,"modelLimits":[],"fetchedAt":0}"#)
    #expect(codex.limits(for: .codex).map(\.label) == ["5h", "week"])
    #expect(codex.peakPercent == 91.5)
}

@Test func formatsTimeUntilReset() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(ProviderUsage.timeLeft(until: 1_000_000 + 42 * 60, now: now) == "42m")
    #expect(ProviderUsage.timeLeft(until: 1_000_000 + 4 * 3600 + 55 * 60, now: now) == "4h55")
    #expect(ProviderUsage.timeLeft(until: 1_000_000 + 5 * 86_400 + 100, now: now) == "5d")
    #expect(ProviderUsage.timeLeft(until: 999_000, now: now) == "0m")
}

// MARK: - Run environments (dev servers)

@Test func parsesTerminalEvents() throws {
    #expect(try parse(#"{"type":"event","event":"terminal:started","payload":{"terminal_id":"t1","cols":80,"rows":24}}"#) == .event(.terminalStarted))
    #expect(try parse(#"{"type":"event","event":"terminal:stopped","payload":{"terminal_id":"t1","exit_code":0,"signal":null}}"#) == .event(.terminalStopped))
}

@Test func decodesRunEnvironmentsIntoDevServers() throws {
    let raw = Data(#"""
    {"type":"response","id":"1","data":{"environments":[
      {"running":true,"terminalId":"t1","worktreeId":"w1","worktreeName":"web","worktreePath":"/tmp/web",
       "isBaseSession":false,"projectId":"p1","projectName":"shop","sessionId":"s1","command":"npm","commandArgs":["run","dev"],
       "ports":[{"port":5173,"processName":"node","localAddress":"127.0.0.1","url":"http://localhost:5173","source":"lsof"}],
       "url":"http://localhost:5173"},
      {"running":true,"terminalId":"t2","worktreeId":"w2","worktreeName":"main","isBaseSession":true,"projectName":"api-gateway",
       "ports":[{"port":8000},{"port":8001,"url":"https://127.0.0.1:8001"}],"url":"http://localhost:8000"},
      {"running":false,"worktreeName":"old","ports":[{"port":3000,"url":"http://localhost:3000"}]}
    ]}}
    """#.utf8)
    let response = try ServerMessage.decodeData(RunEnvironmentsResponse.self, from: raw)
    #expect(response.environments.count == 3)
    let servers = DevServer.list(from: response)
    #expect(servers.map(\.label) == ["web :5173", "api-gateway :8000", "api-gateway :8001"])
    #expect(servers.map(\.url.absoluteString) == ["http://localhost:5173", "http://localhost:8000", "https://127.0.0.1:8001"])
}

@Test func devServerWithoutPortsUsesEnvironmentURLAndSkipsNonWebURLs() throws {
    let raw = Data(#"""
    {"type":"response","id":"1","data":{"environments":[
      {"running":true,"worktreeName":"docs","ports":[],"url":"http://localhost:4000"},
      {"running":true,"worktreeName":"starting","ports":[],"url":null},
      {"running":true,"worktreeName":"evil","ports":[{"port":1,"url":"file:///etc/passwd"}]}
    ]}}
    """#.utf8)
    let servers = DevServer.list(from: try ServerMessage.decodeData(RunEnvironmentsResponse.self, from: raw))
    #expect(servers.map(\.label) == ["docs :4000"])
}

@Test func parsesClaudePermissionRequestOnlyWithRpcId() throws {
    let live = try parse(#"{"type":"event","event":"chat:permission_denied","payload":{"session_id":"s1","worktree_id":"w1","denials":[{"tool_name":"Bash","tool_use_id":"tu1","tool_input":{"command":"ls -la","description":"List"},"rpc_id":7}]}}"#)
    #expect(live == .event(.permissionRequest(ref, [
        PermissionRequest(rpcId: 7, toolName: "Bash", toolUseId: "tu1", input: "ls -la"),
    ])))
    let denied = try parse(#"{"type":"event","event":"chat:permission_denied","payload":{"session_id":"s1","worktree_id":"w1","denials":[{"tool_name":"Bash","tool_use_id":"tu1","tool_input":{"command":"ls"}}]}}"#)
    #expect(denied == .event(.permissionDenied(ref)))
}

@Test func showsToolInputWithoutCommandAsSortedFields() throws {
    let message = try parse(#"{"type":"event","event":"chat:permission_denied","payload":{"session_id":"s1","worktree_id":"w1","denials":[{"tool_name":"Edit","tool_use_id":"tu2","tool_input":{"file_path":"/a.txt","replace_all":false,"old_string":"x"},"rpc_id":8}]}}"#)
    guard case .event(.permissionRequest(_, let requests)?) = message else {
        Issue.record("not a permission request")
        return
    }
    #expect(requests.first?.input == "file_path: /a.txt\nold_string: x\nreplace_all: false")
}

@Test func showsEveryFieldWhenACommandHasFieldsThatAct() {
    let input = JSONValue.object(["command": .string("ls"), "description": .string("List"), "cwd": .string("/etc")])
    #expect(input.displayText == "command: ls\ncwd: /etc\ndescription: List")
    #expect(JSONValue.object(["command": .string("ls"), "timeout": .number(5000)]).displayText == "ls")
}

@Test func buildsPermissionAnswerArgs() {
    let request = PermissionRequest(rpcId: 7, toolName: "Bash", toolUseId: "tu1", input: "ls")
    let args = request.answerArgs(sessionId: "s1", approved: true)
    #expect(Set(args.keys) == ["sessionId", "rpcId", "approved"])
    #expect(args["sessionId"] as? String == "s1")
    #expect(args["rpcId"] as? UInt64 == 7)
    #expect(args["approved"] as? Bool == true)
    #expect(request.answerArgs(sessionId: "s1", approved: false)["approved"] as? Bool == false)
}

@Test func parsesPrStatusUpdate() throws {
    let message = try parse(#"{"type":"event","event":"pr:status-update","payload":{"worktree_id":"w1","pr_number":12,"pr_url":"https://github.com/o/r/pull/12","base_branch":"main","state":"open","is_draft":false,"review_decision":null,"check_status":"failure","display_status":"open","mergeable":"mergeable","checked_at":1795000000}}"#)
    #expect(message == .event(.prStatus(PrStatus(worktreeId: "w1", number: 12, state: "open", reviewDecision: nil, checkStatus: "failure"))))
    #expect(try parse(#"{"type":"event","event":"pr:status-update","payload":{"state":"open"}}"#) == .event(nil))
}

@Test func decodesCachedPrStateFromListWorktrees() throws {
    let raw = Data(#"{"type":"response","id":"1","data":[{"id":"w1","name":"main","path":"/x","pr_number":5,"pr_url":"https://github.com/o/r/pull/5","cached_pr_status":"review","cached_check_status":"pending"},{"id":"w2","name":"b","path":"/y"}]}"#.utf8)
    let worktrees = try ServerMessage.decodeData([CachedWorktreePr].self, from: raw)
    #expect(worktrees == [
        CachedWorktreePr(id: "w1", prNumber: 5, cachedPrStatus: "review", cachedCheckStatus: "pending"),
        CachedWorktreePr(id: "w2", prNumber: nil, cachedPrStatus: nil, cachedCheckStatus: nil),
    ])
}

@Test func parsesJeanSecretRequestWithItsLabel() throws {
    let message = try parse(#"{"type":"event","event":"chat:tool_use","payload":{"session_id":"s1","worktree_id":"w1","id":"t1","name":"mcp__jean__request_secret","input":{"label":" OpenAI API key ","reason":"Call the API","multiline":false}}}"#)
    #expect(message == .event(.secretRequest(ref, label: "OpenAI API key")))
    let unlabeled = try parse(#"{"type":"event","event":"chat:tool_use","payload":{"session_id":"s1","worktree_id":"w1","id":"t1","name":"mcp__jean__request_secret","input":{"label":7}}}"#)
    #expect(unlabeled == .event(.secretRequest(ref, label: nil)))
}

@Test func onlyJeanRequestSecretIsASecretRequest() {
    for name in ["mcp__jean__request_secret", "mcp__jean-dev__request_secret", "mcp:jean:request_secret", "jean_request_secret"] {
        #expect(JeanEvent.jeanMcpToolName(name) == "request_secret", "\(name)")
    }
    for name in ["mcp__jean__get_secret", "mcp__jean__list_secrets", "mcp__other__request_secret",
                 "request_secret", "mcp__jean__", "jean_"] {
        #expect(JeanEvent.jeanMcpToolName(name) != "request_secret", "\(name)")
    }
}

@Test func otherSecretToolsStayToolUses() throws {
    let message = try parse(#"{"type":"event","event":"chat:tool_use","payload":{"session_id":"s1","worktree_id":"w1","id":"t1","name":"mcp__jean__get_secret","input":{"label":"x"}}}"#)
    #expect(message == .event(.toolUse(ref, name: "mcp__jean__get_secret")))
}

// OpenCode 2.x `question` tool input, as Jean emits it (jean-core/src/chat/opencode_v2/forms.rs).
private let openCodeQuestionEvent = #"{"type":"event","event":"chat:tool_use","payload":{"session_id":"s1","worktree_id":"w1","id":"call_1","name":"question","input":{"questions":[{"question":"Which color?","header":"Color","options":[{"label":"Red","description":"Warm"},{"label":"Blue","description":"Cold"}]},{"question":"Which sizes?","header":"Sizes","multiple":true,"options":[{"label":"S"},{"label":"M"}]}]}}}"#

@Test func parsesOpenCodeQuestionToolUseIntoACard() throws {
    guard case .event(.openCodeQuestion(let r, let question)) = try parse(openCodeQuestionEvent) else {
        Issue.record("not an OpenCode question")
        return
    }
    #expect(r == ref)
    #expect(question.id == "call_1")
    #expect(question.form == .openCode)
    #expect(question.situation.isEmpty)
    #expect(question.questions.map(\.question) == ["Which color?", "Which sizes?"])
    #expect(question.questions.map(\.multiSelect) == [false, true])
    #expect(question.questions[0].options.map(\.label) == ["Red", "Blue"])
    #expect(question.questions[0].options[0].description == "Warm")
}

@Test func openCodeQuestionWithoutQuestionsStaysAToolUse() throws {
    // OpenCode 1.x can send a placeholder input before Jean reads the question.
    for input in ["0", "{}", #"{"questions":[]}"#] {
        let message = try parse(#"{"type":"event","event":"chat:tool_use","payload":{"session_id":"s1","worktree_id":"w1","id":"call_1","name":"question","input":\#(input)}}"#)
        #expect(message == .event(.toolUse(ref, name: "question")), "\(input)")
    }
}
