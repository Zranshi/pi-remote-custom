import Foundation
import Security

enum ToolStatus: Equatable {
    case running
    case completed
    case failed
    case denied
    case cancelled
}

enum ToolKind: Equatable {
    case bash
    case read
    case diff
    case explore
    case other
}

struct ToolCall: Identifiable, Equatable {
    let id: String
    var name: String
    var command: String
    var detail: String?
    var output: String
    var status: ToolStatus

    init(
        id: String = UUID().uuidString,
        name: String,
        command: String = "",
        detail: String? = nil,
        output: String = "",
        status: ToolStatus = .completed
    ) {
        self.id = id
        self.name = name
        self.command = command
        self.detail = detail
        self.output = output
        self.status = status
    }

    var normalizedName: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if n == "shell" || n == "powershell" { return "bash" }
        if n == "read_file" { return "read" }
        if n == "multi_edit" { return "edit" }
        if n == "write_file" { return "write" }
        return n.isEmpty ? "tool" : n
    }

    var kind: ToolKind {
        switch normalizedName {
        case "bash": return .bash
        case "read": return .read
        case "edit", "write": return .diff
        case "grep", "find", "ls", "glob": return .explore
        default: return .other
        }
    }

    var displayDetail: String {
        if let detail, !detail.isEmpty { return detail }
        if !command.isEmpty { return command }
        return name
    }

    var pathDetail: String {
        if let detail, !detail.isEmpty { return detail }
        let path = command.trimmingCharacters(in: .whitespacesAndNewlines)
        if path.isEmpty { return name }
        return (path as NSString).lastPathComponent
    }

    var exploreVerb: String {
        switch normalizedName {
        case "grep": return "Search"
        case "ls": return "List"
        default: return "Find"
        }
    }

    var exploreSummary: String {
        guard status == .completed else { return "" }
        let lines = output.split(separator: "\n").filter { !$0.isEmpty }.count
        switch normalizedName {
        case "grep": return lines == 1 ? "1 match" : "\(lines) matches"
        case "ls": return lines == 1 ? "1 item" : "\(lines) items"
        default: return lines == 1 ? "1 file" : "\(lines) files"
        }
    }

    var diffVerb: String {
        let write = normalizedName == "write"
        if status == .running { return write ? "Writing" : "Editing" }
        return write ? "Wrote" : "Edited"
    }

    var trailingText: String? {
        switch status {
        case .failed: return "Failed"
        case .denied: return "Denied"
        case .cancelled: return "Cancelled"
        default: return nil
        }
    }
}

struct ProcessSegment: Identifiable, Equatable {
    enum Content: Equatable {
        case text(String)
        case tools([ToolCall])
    }

    let id: String
    var content: Content

    init(id: String = UUID().uuidString, text: String) {
        self.id = id
        self.content = .text(text)
    }

    init(id: String = UUID().uuidString, tools: [ToolCall]) {
        self.id = id
        self.content = .tools(tools)
    }
}

struct ToolGroupInfo {
    let calls: Int
    let counts: [(name: String, count: Int)]
    let failed: Int
    let running: Int

    init(tools: [ToolCall]) {
        calls = tools.count
        var order: [String] = []
        var map: [String: Int] = [:]
        for tool in tools {
            let name = tool.normalizedName
            if map[name] == nil { order.append(name) }
            map[name, default: 0] += 1
        }
        counts = order.map { ($0, map[$0] ?? 0) }
        failed = tools.filter { $0.status == .failed }.count
        running = tools.filter { $0.status == .running }.count
    }

    var detail: String {
        var parts: [String] = ["\(calls) \(calls == 1 ? "call" : "calls")"]
        for each in counts {
            parts.append("\(each.name)×\(each.count)")
        }
        if failed > 0 { parts.append("\(failed) failed") }
        return parts.joined(separator: " · ")
    }
}

struct ChatMessage: Identifiable, Equatable {
    enum Role: Equatable {
        case user
        case assistant
    }

    let id: String
    let role: Role
    var text: String
    var process: [ProcessSegment]
    var durationText: String?
    var isRunning: Bool

    init(
        id: String = UUID().uuidString,
        role: Role,
        text: String,
        process: [ProcessSegment] = [],
        durationText: String? = nil,
        isRunning: Bool = false
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.process = process
        self.durationText = durationText
        self.isRunning = isRunning
    }
}

// MARK: - Bridge DTOs (shared with ui/src/pi/nativeBridge.tsx)

struct BridgePayload: Codable {
    let authed: Bool
    let status: String
    let authError: String
    let trying: Bool
    let everConnected: Bool
    let online: Bool
    let busy: Bool
    let roomDown: Bool
    let roomId: String
    let serverName: String
    let model: String
    let thinkingLevel: String
    let rooms: [BridgeRoom]
    let turns: [BridgeTurn]
    let dialogs: [BridgeDialog]
    let activeDialogId: String
    let roomCryptoStatus: String
    let decryptFailureCount: Int
    let notice: String
    let viewerIdentity: BridgeViewerIdentity
}

struct BridgeViewerIdentity: Codable {
    let available: Bool
    let hasIdentity: Bool
    let registered: Bool
    let hasAck: Bool
    let admin: Bool
    let lastError: String
    let viewerId: String
    let keyFp: String
    let ackFp: String
    let accountId: String
    let backedUp: Bool
    let backedUpAt: Double?
    let keyMismatch: [String]
}

struct BridgeDialog: Codable {
    let dialogId: String
    let kind: String
    let title: String
    let options: [String]
    let optionsTotal: Int?
    let minSelect: Int
    let maxSelect: Int
    let message: String
    let placeholder: String
    let prefill: String
    let timeout: Int?
    let startedAt: Double?
    let answerable: Bool
    let sealedBlocked: String?
    let isApproval: Bool
    let approvalQuestion: String
    let approvalCommand: String
}

struct BridgeRoom: Codable {
    let id: String
    let title: String
    let subtitle: String
    let online: Bool
    let busy: Bool
}

struct BridgeTurn: Codable {
    let id: String
    let user: BridgeUser?
    let assistant: BridgeAssistant?
}

struct BridgeUser: Codable {
    let text: String
    let failed: String?
    let status: String?
}

struct BridgeAssistant: Codable {
    let text: String
    let isRunning: Bool
    let durationMs: Int?
    let segments: [BridgeSegment]
}

struct BridgeSegment: Codable {
    let kind: String
    let text: String?
    let tools: [BridgeTool]?
}

struct BridgeTool: Codable {
    let id: String
    let name: String
    let command: String
    let detail: String
    let output: String
    let status: String
    let errorText: String?
}

struct ChatDialog: Identifiable, Equatable {
    let dialogId: String
    let kind: String
    let title: String
    let options: [String]
    let optionsTotal: Int?
    let minSelect: Int
    let maxSelect: Int
    let message: String
    let placeholder: String
    let prefill: String
    let timeout: Int?
    let startedAt: Double
    let answerable: Bool
    let sealedBlocked: String?
    let isApproval: Bool
    let approvalQuestion: String
    let approvalCommand: String

    var id: String { dialogId }
}

struct ChatModelOption: Identifiable, Equatable {
    let key: String
    let provider: String
    let modelId: String
    let name: String
    let spec: String
    let current: Bool
    let thinkingLevels: [String]

    var id: String { key }
    var displayName: String { spec.isEmpty ? name : "\(name) · \(spec)" }
}

struct ChatToolOption: Identifiable, Equatable {
    let name: String
    let description: String
    var enabled: Bool

    var id: String { name }
}

struct ChatViewerRow: Identifiable, Equatable {
    let viewerId: String
    let name: String
    let keyFp: String
    let admin: Bool
    let createdAt: Double?
    let revoked: Bool
    let revokedAt: Double?

    var id: String { viewerId }
}

struct PiBackupError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct BackupExportResult: Equatable {
    let json: String
    let filename: String
    let ackFp: String
    let createdAt: Double
}

// MARK: - Keychain

enum PiKeychain {
    private static let service = "com.yifan.piremote.native"

    static func set(_ account: String, _ value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Store

/// Native UI state backed by the hidden WKWebView JS engine (Scheme A).
final class RelayChatStore: ObservableObject {
    private static let urlKey = "pi.native.relayURL"
    private static let tokenKey = "pi.native.viewerToken"
    private static let adminTokenKey = "pi.native.adminToken"
    static let defaultRelayURL = "wss://62.234.157.52:8443/"

    @Published var messages: [ChatMessage] = []
    @Published var rooms: [SidebarRoom] = []
    @Published var draft: String = ""
    @Published var isStreaming: Bool = false
    @Published var authed: Bool = false
    @Published var status: String = "Not connected"
    @Published var authError: String = ""
    @Published var trying: Bool = false
    @Published var everConnected: Bool = false
    @Published var online: Bool = false
    @Published var roomDown: Bool = false
    @Published var roomCryptoStatus: String = ""
    @Published var decryptFailureCount: Int = 0
    @Published var notice: String = ""
    @Published var dialogs: [ChatDialog] = []
    @Published var dialogError: String = ""
    @Published var identityAvailable: Bool = false
    @Published var identityRegistered: Bool = false
    @Published var identityHasAck: Bool = false
    @Published var identityLastError: String = ""
    @Published var identityAdmin: Bool = false
    @Published var viewerId: String = ""
    @Published var keyFp: String = ""
    @Published var ackFp: String = ""
    @Published var accountId: String = ""
    @Published var backedUp: Bool = false
    @Published var backedUpAt: Double?
    @Published var keyMismatch: [String] = []
    @Published var roomId: String = ""
    @Published var serverName: String = ""
    @Published var model: String = ""
    @Published var thinkingLevel: String = ""
    @Published var engineReady: Bool = false
    @Published var connectionError: String = ""
    @Published var hasSavedConnection: Bool = false
    @Published var hasSavedAdminToken: Bool = false
    @Published var savedRelayURL: String = RelayChatStore.defaultRelayURL

    // Native Settings state
    @Published var models: [ChatModelOption] = []
    @Published var thinkingOptions: [String] = []
    @Published var tools: [ChatToolOption] = []
    @Published var approvalScope: String = "workspace"
    @Published var approvalAllowlist: [String] = []
    @Published var settingsLoading: Bool = false
    @Published var settingsError: String = ""
    @Published var settingsNotice: String = ""
    @Published var viewers: [ChatViewerRow] = []
    @Published var viewersLoading: Bool = false
    @Published var viewersError: String = ""
    @Published var identityBusy: Bool = false

    private var savedToken: String = ""
    private var savedAdminToken: String = ""
    private var identitySetupAttempted: Bool = false
    weak var engine: RelayEngineController?

    init() {
        savedRelayURL = UserDefaults.standard.string(forKey: Self.urlKey) ?? Self.defaultRelayURL
        savedToken = PiKeychain.get(Self.tokenKey) ?? ""
        savedAdminToken = PiKeychain.get(Self.adminTokenKey) ?? ""
        hasSavedAdminToken = !savedAdminToken.isEmpty
        hasSavedConnection = !savedRelayURL.isEmpty && !savedToken.isEmpty
    }

    func clearSavedAdminToken() {
        savedAdminToken = ""
        hasSavedAdminToken = false
        PiKeychain.delete(Self.adminTokenKey)
    }

    func enableIdentityWithSavedAdmin(completion: @escaping (Bool, String?) -> Void) {
        guard !savedAdminToken.isEmpty else {
            completion(false, "No saved admin token")
            return
        }
        enableIdentity(adminToken: savedAdminToken, completion: completion)
    }

    func engineDidBecomeReady() {
        engineReady = true
        if hasSavedConnection {
            engine?.connect(url: savedRelayURL, token: savedToken)
        }
    }

    func connect(url: String, token: String, adminToken: String = "") {
        let cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAdmin = adminToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanURL.isEmpty else {
            connectionError = "Enter relay URL"
            return
        }
        if cleanToken.isEmpty && savedToken.isEmpty {
            connectionError = "Enter viewer token"
            return
        }
        let effectiveToken = cleanToken.isEmpty ? savedToken : cleanToken
        savedRelayURL = cleanURL
        savedToken = effectiveToken
        if !cleanAdmin.isEmpty {
            savedAdminToken = cleanAdmin
            hasSavedAdminToken = true
            PiKeychain.set(Self.adminTokenKey, cleanAdmin)
        }
        hasSavedConnection = true
        identitySetupAttempted = false
        UserDefaults.standard.set(cleanURL, forKey: Self.urlKey)
        PiKeychain.set(Self.tokenKey, effectiveToken)
        connectionError = ""
        engine?.connect(url: cleanURL, token: effectiveToken)
    }

    func selectRoom(_ id: String) {
        guard !id.isEmpty else { return }
        roomId = id
        engine?.selectRoom(id)
    }

    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming else { return }
        draft = ""
        engine?.send(text)
    }

    func stop() {
        engine?.abort()
    }

    func reconnect() {
        engine?.reconnect()
    }

    func loadEarlier() {
        engine?.loadEarlier()
    }

    // MARK: - Dialog answering

    func answerDialog(_ dialog: ChatDialog, action: String, value: String? = nil, values: [String]? = nil, note: String? = nil) {
        dialogError = ""
        var answer: [String: Any] = ["action": action]
        if let value { answer["value"] = value }
        if let values { answer["values"] = values }
        if let note, !note.isEmpty { answer["note"] = note }
        engine?.dialogAnswer(dialogId: dialog.dialogId, answer: answer)
    }

    // MARK: - Settings RPC

    private static func dictionary(_ value: Any?) -> [String: Any] {
        value as? [String: Any] ?? [:]
    }

    private static func array(_ value: Any?) -> [Any] {
        value as? [Any] ?? []
    }

    private static func double(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let value = value as? Double { return value }
        return nil
    }

    private static func stringArray(_ value: Any?) -> [String] {
        (value as? [Any] ?? []).compactMap { $0 as? String }
    }

    func loadSettings(completion: (() -> Void)? = nil) {
        guard authed, !roomId.isEmpty else {
            settingsLoading = false
            settingsError = "Connect to a session first"
            completion?()
            return
        }
        settingsLoading = true
        settingsError = ""
        engine?.rpc(method: "loadSettings", args: [:]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.settingsLoading = false
                switch result {
                case .success(let raw):
                    let data = Self.dictionary(raw)
                    self.models = Self.array(data["models"]).compactMap { item in
                        let row = Self.dictionary(item)
                        let key = row["key"] as? String ?? ""
                        guard !key.isEmpty else { return nil }
                        let provider = row["provider"] as? String ?? ""
                        let modelId = row["modelId"] as? String ?? ""
                        return ChatModelOption(
                            key: key,
                            provider: provider,
                            modelId: modelId,
                            name: row["name"] as? String ?? modelId,
                            spec: row["spec"] as? String ?? "",
                            current: row["current"] as? Bool ?? false,
                            thinkingLevels: Self.stringArray(row["thinkingLevels"])
                        )
                    }
                    self.thinkingOptions = Self.stringArray(data["thinkingOptions"])
                    self.tools = Self.array(data["tools"]).compactMap { item in
                        let row = Self.dictionary(item)
                        guard let name = row["name"] as? String, !name.isEmpty else { return nil }
                        return ChatToolOption(
                            name: name,
                            description: row["description"] as? String ?? "",
                            enabled: row["enabled"] as? Bool ?? false
                        )
                    }
                    if let approval = data["approval"] as? [String: Any] {
                        self.approvalScope = approval["scope"] as? String ?? "workspace"
                        self.approvalAllowlist = Self.stringArray(approval["allowlist"])
                    }
                    let errors = data["errors"] as? [String: String] ?? [:]
                    let messages = errors.values.filter { !$0.isEmpty }
                    self.settingsError = messages.joined(separator: " · ")
                case .failure(let error):
                    self.settingsError = error.localizedDescription
                }
                completion?()
            }
        }
    }

    func refreshViewers(completion: (() -> Void)? = nil) {
        guard authed else {
            viewersError = "Not connected"
            completion?()
            return
        }
        viewersLoading = true
        viewersError = ""
        engine?.rpc(method: "listViewers", args: [:]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.viewersLoading = false
                switch result {
                case .success(let raw):
                    let data = Self.dictionary(raw)
                    self.viewers = Self.array(data["viewers"]).compactMap { item in
                        let row = Self.dictionary(item)
                        let viewerId = row["viewerId"] as? String ?? ""
                        guard !viewerId.isEmpty else { return nil }
                        return ChatViewerRow(
                            viewerId: viewerId,
                            name: row["name"] as? String ?? viewerId,
                            keyFp: row["keyFp"] as? String ?? "",
                            admin: row["admin"] as? Bool ?? false,
                            createdAt: Self.double(row["createdAt"]),
                            revoked: row["revoked"] as? Bool ?? false,
                            revokedAt: Self.double(row["revokedAt"])
                        )
                    }
                case .failure(let error):
                    self.viewersError = error.localizedDescription
                }
                completion?()
            }
        }
    }

    func setModel(_ option: ChatModelOption) {
        settingsError = ""
        engine?.rpc(method: "setModel", args: ["provider": option.provider, "modelId": option.modelId]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                if case .failure(let error) = result {
                    self.settingsError = error.localizedDescription
                } else {
                    self.settingsNotice = "Model switched to \(option.name)"
                    self.loadSettings()
                }
            }
        }
    }

    func setThinking(_ level: String) {
        settingsError = ""
        engine?.rpc(method: "setThinking", args: ["level": level]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                if case .failure(let error) = result {
                    self.settingsError = error.localizedDescription
                } else {
                    self.settingsNotice = "Thinking set to \(level)"
                }
            }
        }
    }

    func setTools(_ names: [String]) {
        settingsError = ""
        engine?.rpc(method: "setTools", args: ["tools": names]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                if case .failure(let error) = result {
                    self.settingsError = error.localizedDescription
                } else {
                    self.settingsNotice = "Available tools updated"
                    self.loadSettings()
                }
            }
        }
    }

    func saveApprovalPolicy(scope: String, allowlist: [String]) {
        settingsError = ""
        engine?.rpc(method: "setApprovalPolicy", args: ["scope": scope, "allowlist": allowlist]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                if case .failure(let error) = result {
                    self.settingsError = error.localizedDescription
                } else {
                    self.approvalScope = scope
                    self.approvalAllowlist = allowlist
                    self.settingsNotice = "Approval policy updated"
                    self.loadSettings()
                }
            }
        }
    }

    func enableIdentity(adminToken: String, completion: @escaping (Bool, String?) -> Void) {
        identityBusy = true
        identityLastError = ""
        let trimmed = adminToken.trimmingCharacters(in: .whitespacesAndNewlines)
        engine?.rpc(method: "enableIdentity", args: ["adminToken": trimmed]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.identityBusy = false
                switch result {
                case .success:
                    if !trimmed.isEmpty {
                        self.savedAdminToken = trimmed
                        self.hasSavedAdminToken = true
                        PiKeychain.set(Self.adminTokenKey, trimmed)
                    }
                    completion(true, nil)
                case .failure(let error):
                    self.identityLastError = error.localizedDescription
                    completion(false, error.localizedDescription)
                }
            }
        }
    }

    func disableIdentity(completion: @escaping (Bool, String?) -> Void) {
        identityBusy = true
        engine?.rpc(method: "disableIdentity", args: [:]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.identityBusy = false
                switch result {
                case .success:
                    completion(true, nil)
                case .failure(let error):
                    completion(false, error.localizedDescription)
                }
            }
        }
    }

    func retryIdentityAuth() {
        engine?.rpc(method: "retryIdentity", args: [:]) { _ in }
    }

    func exportBackup(passphrase: String, completion: @escaping (Result<BackupExportResult, PiBackupError>) -> Void) {
        engine?.rpc(method: "exportBackup", args: ["passphrase": passphrase]) { result in
            DispatchQueue.main.async {
                switch result {
                case .success(let raw):
                    let data = Self.dictionary(raw)
                    let json = data["json"] as? String ?? ""
                    let filename = data["filename"] as? String ?? "pi-remote-identity-backup.json"
                    if json.isEmpty {
                        completion(.failure(PiBackupError(message: "Engine returned an empty backup package")))
                    } else {
                        completion(.success(BackupExportResult(
                            json: json,
                            filename: filename,
                            ackFp: data["ackFp"] as? String ?? "",
                            createdAt: Self.double(data["createdAt"]) ?? Date().timeIntervalSince1970 * 1000
                        )))
                    }
                case .failure(let error):
                    completion(.failure(PiBackupError(message: error.localizedDescription)))
                }
            }
        }
    }

    func importBackup(json: String, passphrase: String, completion: @escaping (Result<Void, PiBackupError>) -> Void) {
        engine?.rpc(method: "importBackup", args: ["json": json, "passphrase": passphrase]) { result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    completion(.success(()))
                case .failure(let error):
                    completion(.failure(PiBackupError(message: error.localizedDescription)))
                }
            }
        }
    }

    func revokeViewer(_ viewer: ChatViewerRow, completion: @escaping (Bool, String?) -> Void) {
        viewersError = ""
        engine?.rpc(method: "revokeViewer", args: ["viewerId": viewer.viewerId]) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success:
                    self.refreshViewers()
                    completion(true, nil)
                case .failure(let error):
                    self.viewersError = error.localizedDescription
                    completion(false, error.localizedDescription)
                }
            }
        }
    }

    func apply(json: String) {
        guard let data = json.data(using: .utf8) else { return }
        do {
            let payload = try JSONDecoder().decode(BridgePayload.self, from: data)
            apply(payload)
        } catch {
            connectionError = "Engine state decode failed"
        }
    }

    private func apply(_ payload: BridgePayload) {
        authed = payload.authed
        status = payload.status
        authError = payload.authError
        trying = payload.trying
        everConnected = payload.everConnected
        online = payload.online
        isStreaming = payload.busy
        roomDown = payload.roomDown
        roomCryptoStatus = payload.roomCryptoStatus
        decryptFailureCount = payload.decryptFailureCount
        notice = payload.notice
        dialogs = payload.dialogs.map { dialog in
            ChatDialog(
                dialogId: dialog.dialogId,
                kind: dialog.kind,
                title: dialog.title,
                options: dialog.options,
                optionsTotal: dialog.optionsTotal,
                minSelect: dialog.minSelect,
                maxSelect: dialog.maxSelect,
                message: dialog.message,
                placeholder: dialog.placeholder,
                prefill: dialog.prefill,
                timeout: dialog.timeout,
                startedAt: dialog.startedAt ?? 0,
                answerable: dialog.answerable,
                sealedBlocked: dialog.sealedBlocked,
                isApproval: dialog.isApproval,
                approvalQuestion: dialog.approvalQuestion,
                approvalCommand: dialog.approvalCommand
            )
        }
        if dialogs.isEmpty { dialogError = "" }
        identityAvailable = payload.viewerIdentity.available
        identityRegistered = payload.viewerIdentity.registered
        identityHasAck = payload.viewerIdentity.hasAck
        identityLastError = payload.viewerIdentity.lastError
        identityAdmin = payload.viewerIdentity.admin
        viewerId = payload.viewerIdentity.viewerId
        keyFp = payload.viewerIdentity.keyFp
        ackFp = payload.viewerIdentity.ackFp
        accountId = payload.viewerIdentity.accountId
        backedUp = payload.viewerIdentity.backedUp
        backedUpAt = payload.viewerIdentity.backedUpAt
        keyMismatch = payload.viewerIdentity.keyMismatch
        roomId = payload.roomId
        serverName = payload.serverName
        model = payload.model
        thinkingLevel = payload.thinkingLevel
        if !payload.authError.isEmpty {
            connectionError = payload.authError
        }
        if payload.authed && !payload.viewerIdentity.registered && !identitySetupAttempted && !savedAdminToken.isEmpty {
            identitySetupAttempted = true
            engine?.enableIdentity(adminToken: savedAdminToken)
        }

        rooms = payload.rooms.map { room in
            SidebarRoom(
                id: room.id,
                title: room.title,
                subtitle: room.subtitle,
                active: room.id == payload.roomId
            )
        }

        var next: [ChatMessage] = []
        for turn in payload.turns {
            if let user = turn.user {
                next.append(ChatMessage(id: "u:\(turn.id)", role: .user, text: user.text))
            }
            if let assistant = turn.assistant {
                let process = assistant.segments.enumerated().map { index, segment -> ProcessSegment in
                    let sid = "\(turn.id):s:\(index)"
                    if segment.kind == "text" {
                        return ProcessSegment(id: sid, text: segment.text ?? "")
                    }
                    let tools = (segment.tools ?? []).map { tool in
                        ToolCall(
                            id: tool.id,
                            name: tool.name,
                            command: tool.command,
                            detail: tool.detail.isEmpty ? nil : tool.detail,
                            output: tool.output,
                            status: Self.toolStatus(tool.status)
                        )
                    }
                    return ProcessSegment(id: sid, tools: tools)
                }
                let duration = assistant.isRunning ? nil : assistant.durationMs.map { Self.formatDuration($0) }
                if !process.isEmpty || !assistant.text.isEmpty || assistant.isRunning || duration != nil {
                    next.append(ChatMessage(
                        id: "a:\(turn.id)",
                        role: .assistant,
                        text: assistant.text,
                        process: process,
                        durationText: duration,
                        isRunning: assistant.isRunning
                    ))
                }
            }
        }
        messages = next
    }

    private static func toolStatus(_ raw: String) -> ToolStatus {
        switch raw {
        case "running": return .running
        case "failed": return .failed
        case "denied": return .denied
        case "cancelled": return .cancelled
        default: return .completed
        }
    }

    private static func formatDuration(_ ms: Int) -> String {
        let seconds = max(0, Int((Double(ms) / 1000.0).rounded()))
        if seconds < 60 { return "\(seconds)s" }
        let minutes = seconds / 60
        let rest = seconds % 60
        return rest == 0 ? "\(minutes)m" : "\(minutes)m \(rest)s"
    }
}
