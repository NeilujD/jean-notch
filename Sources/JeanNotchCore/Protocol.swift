import Foundation

// Wire shapes from Jean's jean-core/src/http_server (websocket.rs, mod.rs)
// and chat/types.rs (`AllSessionsResponse`, `Session`).

public struct SessionRef: Equatable, Sendable {
    public let sessionId: String
    public let worktreeId: String

    public init(sessionId: String, worktreeId: String) {
        self.sessionId = sessionId
        self.worktreeId = worktreeId
    }
}

public enum WaitKind: String, Equatable, Sendable {
    case question, plan, permission, secret
}

/// The Jean events JeanNotch reacts to. Everything else is dropped at parse time.
public enum JeanEvent: Equatable, Sendable {
    case sending(SessionRef)
    case done(SessionRef, waitingForPlan: Bool)
    case failed(SessionRef)
    case cancelled(SessionRef)
    /// Claude ended the run with denied tools; the user must approve and resend.
    case permissionDenied(SessionRef)
    /// A Claude Supervised run waits mid-run for the user to allow or deny these tool uses.
    case permissionRequest(SessionRef, [PermissionRequest])
    /// Codex/OpenCode/Devin ask mid-run; the run resumes once answered.
    case approvalRequest(SessionRef, WaitKind)
    case toolUse(SessionRef, name: String)
    /// OpenCode's `question` tool asks mid-run. The run stays open, blocked until
    /// `answer_opencode_question` answers this tool call.
    case openCodeQuestion(SessionRef, PendingQuestion)
    /// The agent called Jean MCP's `request_secret`: the run ends, and Jean asks the user for
    /// the secret. `label` names it (for example "OpenAI API key"); never a secret value.
    case secretRequest(SessionRef, label: String?)
    /// Jean's desktop app polls each worktree's PR every 5 minutes and broadcasts the result.
    case prStatus(PrStatus)
    case structureChanged
    /// Jean's unread sessions may have changed (a session was opened or marked read).
    case unreadChanged
    case resync
    /// A run environment (dev server) started or stopped. The payload names no worktree.
    case terminalStarted
    case terminalStopped

    static func make(name: String, payload: EventPayload?) -> JeanEvent? {
        switch name {
        case "ws:resync": return .resync
        case "terminal:started": return .terminalStarted
        case "terminal:stopped": return .terminalStopped
        case "session-renamed", "worktree:created", "worktree:deleted":
            return .structureChanged
        case "cache:invalidate":
            let keys = Set(payload?.keys ?? [])
            if !keys.isDisjoint(with: ["sessions", "projects"]) { return .structureChanged }
            return keys.contains("unread-sessions") ? .unreadChanged : nil
        case "pr:status-update":
            return payload?.prStatus.map(JeanEvent.prStatus)
        default: break
        }
        guard let ref = payload?.ref else { return nil }
        switch name {
        case "chat:sending": return .sending(ref)
        case "chat:done": return .done(ref, waitingForPlan: payload?.waitingForPlan ?? false)
        case "chat:error": return .failed(ref)
        case "chat:cancelled": return .cancelled(ref)
        case "chat:permission_denied":
            let live = payload?.denials?.compactMap(\.request) ?? []
            return live.isEmpty ? .permissionDenied(ref) : .permissionRequest(ref, live)
        case "chat:codex_user_input_request", "chat:codex_mcp_elicitation_request":
            return .approvalRequest(ref, .question)
        case "chat:codex_permission_request", "chat:opencode_permission_request",
             "chat:codex_command_approval_request", "chat:codex_dynamic_tool_call_request":
            return .approvalRequest(ref, .permission)
        case "chat:tool_use":
            guard let toolName = payload?.name else { return nil }
            if jeanMcpToolName(toolName) == "request_secret" {
                return .secretRequest(ref, label: payload?.input?.label)
            }
            // OpenCode's question tool keeps its lowercase name (`normalize_opencode_tool` in
            // Jean's chat/opencode.rs). Without questions in the input there is nothing to show.
            if toolName == "question", let id = payload?.id, let questions = payload?.input?.questions, !questions.isEmpty {
                return .openCodeQuestion(ref, PendingQuestion(id: id, situation: "", questions: questions, form: .openCode))
            }
            return .toolUse(ref, name: toolName)
        default: return nil
        }
    }

    /// Port of Jean's `extractJeanMcpBareToolName` (src/components/chat/tool-call-utils.ts):
    /// the tool name without the prefix the agent gives Jean's MCP server
    /// (`mcp__jean__x`, `mcp:jean:x`, `jean_x`), or nil for a tool of another server.
    static func jeanMcpToolName(_ name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespaces)
        for (prefix, separator) in [("mcp__", "__"), ("mcp:", ":")] where name.hasPrefix(prefix) {
            let rest = name.dropFirst(prefix.count)
            guard let sep = rest.range(of: separator), rest[..<sep.lowerBound].hasPrefix("jean") else { return nil }
            let tool = rest[sep.upperBound...]
            return tool.isEmpty ? nil : String(tool)
        }
        for prefix in ["jean-dev_", "jean_"] where name.hasPrefix(prefix) && name.count > prefix.count {
            return String(name.dropFirst(prefix.count))
        }
        return nil
    }
}

/// Union of the payload fields JeanNotch reads. Each field decodes leniently so
/// one odd field never drops the whole event.
struct EventPayload: Decodable {
    let sessionId: String?
    let worktreeId: String?
    let waitingForPlan: Bool?
    /// The tool call id of `chat:tool_use`.
    let id: String?
    let name: String?
    /// The tool input of `chat:tool_use`: a secret request's label, a question tool's questions.
    let input: ToolInput?
    let keys: [String]?
    let denials: [Denial]?
    let prNumber: Int?
    let state: String?
    let reviewDecision: String?
    let checkStatus: String?

    var ref: SessionRef? {
        guard let sessionId, let worktreeId else { return nil }
        return SessionRef(sessionId: sessionId, worktreeId: worktreeId)
    }

    var prStatus: PrStatus? {
        guard let worktreeId, let state else { return nil }
        return PrStatus(
            worktreeId: worktreeId, number: prNumber, state: state,
            reviewDecision: reviewDecision, checkStatus: checkStatus
        )
    }

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id", worktreeId = "worktree_id"
        case waitingForPlan = "waiting_for_plan", id, name, input, keys, denials
        case prNumber = "pr_number", state, reviewDecision = "review_decision", checkStatus = "check_status"
    }

    struct ToolInput: Decodable {
        let label: String?
        let questions: [PendingQuestion.Question]

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let label = (try? c.decodeIfPresent(String.self, forKey: .label))?.trimmingCharacters(in: .whitespacesAndNewlines)
            self.label = label?.isEmpty == false ? label : nil
            questions = PendingQuestion.questions(in: c, forKey: .questions)
        }

        enum CodingKeys: String, CodingKey { case label, questions }
    }

    /// `PermissionDenial` in Jean's chat/types.rs. Only a live request has an `rpc_id`.
    struct Denial: Decodable {
        let toolName: String?
        let toolUseId: String?
        let toolInput: JSONValue?
        let rpcId: UInt64?

        enum CodingKeys: String, CodingKey {
            case toolName = "tool_name", toolUseId = "tool_use_id", toolInput = "tool_input", rpcId = "rpc_id"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            toolName = try? c.decodeIfPresent(String.self, forKey: .toolName)
            toolUseId = try? c.decodeIfPresent(String.self, forKey: .toolUseId)
            toolInput = try? c.decodeIfPresent(JSONValue.self, forKey: .toolInput)
            rpcId = try? c.decodeIfPresent(UInt64.self, forKey: .rpcId)
        }

        var request: PermissionRequest? {
            guard let rpcId else { return nil }
            return PermissionRequest(
                rpcId: rpcId,
                toolName: toolName ?? "a tool",
                toolUseId: toolUseId ?? "",
                input: toolInput?.displayText ?? ""
            )
        }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try? c.decodeIfPresent(String.self, forKey: .sessionId)
        worktreeId = try? c.decodeIfPresent(String.self, forKey: .worktreeId)
        waitingForPlan = try? c.decodeIfPresent(Bool.self, forKey: .waitingForPlan)
        id = try? c.decodeIfPresent(String.self, forKey: .id)
        name = try? c.decodeIfPresent(String.self, forKey: .name)
        input = try? c.decodeIfPresent(ToolInput.self, forKey: .input)
        keys = try? c.decodeIfPresent([String].self, forKey: .keys)
        prNumber = try? c.decodeIfPresent(Int.self, forKey: .prNumber)
        state = try? c.decodeIfPresent(String.self, forKey: .state)
        reviewDecision = try? c.decodeIfPresent(String.self, forKey: .reviewDecision)
        checkStatus = try? c.decodeIfPresent(String.self, forKey: .checkStatus)
        denials = try? c.decodeIfPresent([Denial].self, forKey: .denials)
    }
}

/// A Claude tool use that waits for the user's answer (Supervised mode).
public struct PermissionRequest: Equatable, Sendable {
    /// Jean's id for the answer channel; `respond_claude_permission` needs it.
    public let rpcId: UInt64
    public let toolName: String
    public let toolUseId: String
    /// The tool input as text: the command of a shell tool, else one `key: value` line per field.
    public let input: String

    /// Arguments of `respond_claude_permission` (jean-core/src/http_server/dispatch.rs).
    public func answerArgs(sessionId: String, approved: Bool) -> [String: any Sendable] {
        ["sessionId": sessionId, "rpcId": rpcId, "approved": approved]
    }
}

/// Any JSON value, to show a tool input that has no fixed shape.
indirect enum JSONValue: Decodable, Equatable, Sendable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let value = try? c.decode(Bool.self) { self = .bool(value) }
        else if let value = try? c.decode(Double.self) { self = .number(value) }
        else if let value = try? c.decode(String.self) { self = .string(value) }
        else if let value = try? c.decode([JSONValue].self) { self = .array(value) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    /// The `command` of a shell tool when the other fields only describe it, else one
    /// `key: value` line per field, sorted by key. An approval prompt never hides a field that acts.
    var displayText: String {
        guard case .object(let fields) = self else { return inline }
        if case .string(let command)? = fields["command"],
           Set(fields.keys).isSubset(of: ["command", "description", "timeout"]) {
            return command
        }
        return fields.keys.sorted().map { "\($0): \(fields[$0]!.inline)" }.joined(separator: "\n")
    }

    private var inline: String {
        switch self {
        case .null: "null"
        case .bool(let value): "\(value)"
        case .number(let value): value.rounded() == value && abs(value) < 1e15 ? "\(Int(value))" : "\(value)"
        case .string(let value): value
        case .array(let values): "[" + values.map(\.inline).joined(separator: ", ") + "]"
        case .object(let fields): "{" + fields.keys.sorted().map { "\($0): \(fields[$0]!.inline)" }.joined(separator: ", ") + "}"
        }
    }
}

public enum ServerMessage: Equatable, Sendable {
    /// `nil` when the event is not one JeanNotch cares about.
    case event(JeanEvent?)
    case heartbeat
    case response(id: String, raw: Data)
    case error(id: String, message: String)
    case unknown

    public static func parse(_ data: Data) throws -> ServerMessage {
        struct Envelope: Decodable {
            let type: String?
            let event: String?
            let id: String?
            let error: String?
            let payload: EventPayload?
        }
        let envelope = try JSONDecoder().decode(Envelope.self, from: data)
        switch envelope.type {
        case "event":
            guard let name = envelope.event else { return .unknown }
            return .event(JeanEvent.make(name: name, payload: envelope.payload))
        case "heartbeat": return .heartbeat
        case "response": return .response(id: envelope.id ?? "", raw: data)
        case "error": return .error(id: envelope.id ?? "", message: envelope.error ?? "unknown error")
        default: return .unknown
        }
    }

    /// Decodes the `data` field of a `response` message.
    public static func decodeData<T: Decodable>(_ type: T.Type, from raw: Data) throws -> T {
        try snakeCaseDecoder.decode(DataEnvelope<T>.self, from: raw).data
    }
}

private struct DataEnvelope<T: Decodable>: Decodable { let data: T }

let snakeCaseDecoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}()

// MARK: - list_all_sessions

public struct AllSessionsResponse: Decodable, Equatable, Sendable {
    public let entries: [Entry]

    public struct Entry: Decodable, Equatable, Sendable {
        /// Absent only in old snapshots.
        public let projectId: String?
        public let projectName: String
        public let worktreeId: String
        public let worktreeName: String
        public let worktreePath: String
        public let sessions: [Session]
    }

    public struct Session: Decodable, Equatable, Sendable {
        public let id: String
        public let name: String
        public let updatedAt: UInt64?
        public let archivedAt: UInt64?
        /// `RunStatus`: running, completed, cancelled, crashed, resumable.
        public let lastRunStatus: String?
        public let waitingForInput: Bool
        /// "question" (AskUserQuestion) or "plan" (ExitPlanMode).
        public let waitingForInputType: String?
        /// True when any `pending_*` approval list on the session is non-empty.
        public let hasPendingApproval: Bool
        /// The session that started this one through Jean MCP; nil for a session the user started.
        public let delegatedBy: DelegatedBy?

        enum CodingKeys: String, CodingKey {
            case id, name, updatedAt, archivedAt, lastRunStatus, waitingForInput, waitingForInputType, delegatedBy
            case pendingPermissionDenials, pendingCodexPermissionRequests, pendingOpencodePermissionRequests
            case pendingCodexCommandApprovalRequests, pendingCodexUserInputRequests
            case pendingCodexMcpElicitationRequests, pendingCodexDynamicToolCallRequests
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            name = try c.decode(String.self, forKey: .name)
            updatedAt = try c.decodeIfPresent(UInt64.self, forKey: .updatedAt)
            archivedAt = try c.decodeIfPresent(UInt64.self, forKey: .archivedAt)
            lastRunStatus = try c.decodeIfPresent(String.self, forKey: .lastRunStatus)
            waitingForInput = try c.decodeIfPresent(Bool.self, forKey: .waitingForInput) ?? false
            waitingForInputType = try c.decodeIfPresent(String.self, forKey: .waitingForInputType)
            delegatedBy = try? c.decodeIfPresent(DelegatedBy.self, forKey: .delegatedBy)
            let pendingKeys: [CodingKeys] = [
                .pendingPermissionDenials, .pendingCodexPermissionRequests, .pendingOpencodePermissionRequests,
                .pendingCodexCommandApprovalRequests, .pendingCodexUserInputRequests,
                .pendingCodexMcpElicitationRequests, .pendingCodexDynamicToolCallRequests,
            ]
            hasPendingApproval = pendingKeys.contains { key in
                ((try? c.decodeIfPresent([Opaque].self, forKey: key)) ?? nil)?.isEmpty == false
            }
        }
    }

    /// Jean's `SessionDelegatedBy`: the lead session that sent this one work.
    public struct DelegatedBy: Decodable, Equatable, Sendable {
        public let originSessionId: String
        public let originWorktreeId: String
        /// The lead's name; nil when Jean cannot read the lead (deleted).
        public let originName: String?

        public init(originSessionId: String, originWorktreeId: String, originName: String? = nil) {
            self.originSessionId = originSessionId
            self.originWorktreeId = originWorktreeId
            self.originName = originName
        }
    }

    /// Matches any JSON value; used only to count array elements.
    struct Opaque: Decodable {
        init(from decoder: Decoder) throws {}
    }
}

// MARK: - Unread sessions

/// Jean's unread sessions: `list_unread_sessions` answers in the `list_all_sessions` shape.
public enum UnreadSessions {
    public static let listCommand = "list_unread_sessions"
    public static let markReadCommand = "set_sessions_last_opened_bulk"

    public static func ids(from raw: Data) throws -> Set<String> {
        let response = try ServerMessage.decodeData(AllSessionsResponse.self, from: raw)
        return Set(response.entries.flatMap { $0.sessions.map(\.id) })
    }

    /// Jean stamps each session as opened now, so it leaves Jean's unread list.
    public static func markReadArgs(_ ids: Set<String>) -> [String: any Sendable] {
        ["sessionIds": ids.sorted()]
    }
}

// MARK: - get_session_debug_info

/// Token usage of one run, or summed over a session's runs.
/// Jean writes a run's usage when the run ends, so the counts move on `chat:done`.
public struct TokenUsage: Decodable, Equatable, Sendable {
    public let inputTokens: UInt64
    public let outputTokens: UInt64
    public let cacheReadInputTokens: UInt64
    public let cacheCreationInputTokens: UInt64

    public init(input: UInt64, output: UInt64, cacheRead: UInt64 = 0, cacheCreation: UInt64 = 0) {
        inputTokens = input
        outputTokens = output
        cacheReadInputTokens = cacheRead
        cacheCreationInputTokens = cacheCreation
    }

    /// Every token the model processed. Cache reads are most of it: each turn re-reads the context.
    public var total: UInt64 {
        inputTokens + outputTokens + cacheReadInputTokens + cacheCreationInputTokens
    }

    /// Prompt size of a run: fresh input plus cache reads and writes, so what fills the
    /// model's context window (Jean's `contextTokenCount`).
    public var context: UInt64 {
        inputTokens + cacheReadInputTokens + cacheCreationInputTokens
    }

    /// "950", "12k", "3.2M", "42M".
    public static func format(_ tokens: UInt64) -> String {
        func short(_ value: Double, _ unit: String) -> String {
            value < 10 ? String(format: "%.1f%@", (value * 10).rounded(.down) / 10, unit) : "\(Int(value))\(unit)"
        }
        switch tokens {
        case ..<1_000: return "\(tokens)"
        case ..<1_000_000: return short(Double(tokens) / 1_000, "k")
        default: return short(Double(tokens) / 1_000_000, "M")
        }
    }
}

public struct SessionDebugInfo: Decodable, Equatable, Sendable {
    /// Summed over all runs (`total_usage`).
    public let totalUsage: TokenUsage
    /// The last run that reported usage, as Jean's `Session.latest_usage`.
    /// `run_log_files` lists the runs in order, so no extra call is needed.
    public let latestUsage: TokenUsage?

    public init(totalUsage: TokenUsage, latestUsage: TokenUsage? = nil) {
        self.totalUsage = totalUsage
        self.latestUsage = latestUsage
    }

    enum CodingKeys: String, CodingKey { case totalUsage, runLogFiles }

    private struct RunLogFile: Decodable { let usage: TokenUsage? }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        totalUsage = try c.decode(TokenUsage.self, forKey: .totalUsage)
        let runs = try c.decodeIfPresent([RunLogFile].self, forKey: .runLogFiles) ?? []
        latestUsage = runs.last { $0.usage != nil }?.usage
    }
}
