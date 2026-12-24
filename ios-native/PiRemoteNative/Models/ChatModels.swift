import Foundation
import Security
import SwiftUI
import UIKit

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
    var images: [BridgeImage]

    init(
        id: String = UUID().uuidString,
        name: String,
        command: String = "",
        detail: String? = nil,
        output: String = "",
        status: ToolStatus = .completed,
        images: [BridgeImage] = []
    ) {
        self.id = id
        self.name = name
        self.command = command
        self.detail = detail
        self.output = output
        self.status = status
        self.images = images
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
    var bridgeKey: String
    var failed: String?
    var isLastAssistant: Bool
    var images: [BridgeImage]

    init(
        id: String = UUID().uuidString,
        role: Role,
        text: String,
        process: [ProcessSegment] = [],
        durationText: String? = nil,
        isRunning: Bool = false,
        bridgeKey: String = "",
        failed: String? = nil,
        isLastAssistant: Bool = false,
        images: [BridgeImage] = []
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.process = process
        self.durationText = durationText
        self.isRunning = isRunning
        self.bridgeKey = bridgeKey
        self.failed = failed
        self.isLastAssistant = isLastAssistant
        self.images = images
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
    let sessions: [BridgeSession]
    let devices: [BridgeDevice]
    let selectedDeviceId: String
    let currentTitle: String
    let currentCwd: String
    let currentDeviceId: String
    let currentDeviceName: String
    let currentDevicePlatform: String
    let currentEnc: Bool?
    let currentEncReason: String?
    let inbox: [BridgeInboxSection]
    let schedules: [BridgeSchedule]
    let usage: BridgeUsage
    let modelMeta: BridgeModelMeta?
    let history: BridgeHistory
    let canManageDevices: Bool
    let pendingImageCount: Int
    let pendingFiles: [BridgeFileRef]
    let sendMode: String
    let serverCaps: [String]
    let draft: String
    let queue: BridgeQueue
    let tasks: [BridgeTaskItem]
    let taskProgress: BridgeTaskProgress?
    let taskListUnavailable: Bool
    let subagents: [BridgeSubagent]
    let turns: [BridgeTurn]
    let dialogs: [BridgeDialog]
    let activeDialogId: String
    let roomCryptoStatus: String
    let decryptFailureCount: Int
    let notice: String
    let uiPrompt: BridgeUiPrompt?
    let viewerIdentity: BridgeViewerIdentity
}

struct BridgeUiPrompt: Codable, Equatable {
    let kind: String
    let title: String
    let startedAt: Double
}

struct BridgeFilePayload: Codable, Equatable {
    let name: String
    let mimeType: String
    let size: Double?
    let encoding: String
    let data: String
    let truncated: Bool
    let resolvedPath: String

    var isImage: Bool { encoding == "base64" && mimeType.lowercased().hasPrefix("image/") }
    var isText: Bool { encoding == "utf8" }
}

struct BridgeHostCommand: Codable, Equatable, Identifiable {
    let name: String
    let description: String
    let source: String
    let manualOnly: Bool
    var id: String { name }
}

struct BridgeMcpServer: Codable, Equatable, Identifiable {
    let name: String
    let transport: String
    let exposure: String
    let enabled: Bool
    let connected: Bool
    let toolCount: Int?
    let error: String
    var id: String { name }
}

struct BridgeExtensions: Codable, Equatable {
    let resources: [BridgeHostCommand]
    let resourcesError: String?
    let mcp: [BridgeMcpServer]
    let mcpError: String?
}

struct BridgeSettingsPrefs: Codable, Equatable {
    var startView: String
    var sidebarPersistentSearch: Bool
    var language: String
    var sendKey: String
    var autoScroll: Bool
    var autoArchive: String
    var micDevice: String
    var speechToText: Bool
    var dictationShortcut: String
    var newSessionMode: String
    var newSessionAutoTitle: Bool
    var syncDeleteSession: Bool
    var appearanceTheme: String
    var accent: String
    var fontSize: String
    var density: String
    var reducedMotion: Bool
    var contentWidth: Int
    var uiFont: String
    var monoFont: String
    var notifyWaiting: Bool
    var notifyError: Bool
    var notifyComplete: Bool
    var notifyOnlyWhenAway: Bool
    var notifySound: Bool
    var notifyBadge: Bool
    var notifySystem: Bool
    var shortcuts: [String: [String]]
    var approvalUseAllowlist: Bool
    var approvalScope: String
    var approvalUnlockHighRisk: Bool
    var approvalAllowlist: [String]
    var retention: String
    var privacyMode: Bool
    var autoConnectDevice: Bool
    var defaultDeviceId: String
    var usageMetric: String
    var usageRange: String
    var monthlyTokenBudget: Int
}

struct BridgeImage: Codable, Equatable {
    let data: String
    let mimeType: String
    let omitted: Bool
    let bytes: Int?
    let entryId: String
    let blockIndex: Int?
}

struct BridgeChangeRow: Codable, Equatable {
    let kind: String
    let n: Int?
    let text: String
    let count: Int?
    let label: String?
    let variant: String?
}

struct BridgeChangeFile: Codable, Identifiable, Equatable {
    let path: String
    let added: Int
    let removed: Int
    let isNew: Bool
    let edits: Int
    let truncated: Bool?
    let rows: [BridgeChangeRow]

    var id: String { path }
}

struct BridgeChangesView: Codable, Equatable {
    let files: [BridgeChangeFile]
    let added: Int
    let removed: Int
    let truncated: Bool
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

struct BridgeRoom: Codable, Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let online: Bool
    let busy: Bool
    let deviceId: String
    let enc: Bool?
    let encReason: String?
}

struct BridgeDevice: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let platform: String
    let online: Bool
    let paired: Bool
    let bridgeOnline: Bool
    let latencyMs: Double?
    let projects: [String]
    let roomOnly: Bool
}

struct BridgeFileRef: Codable, Identifiable, Equatable {
    let path: String
    let label: String

    var id: String { path }
}

struct BridgeSlashRow: Codable, Identifiable, Equatable {
    let key: String
    let name: String
    let desc: String

    var id: String { key }
}

struct BridgeSlashGroup: Codable, Equatable {
    let title: String
    let rows: [BridgeSlashRow]
}

struct BridgeSlashResult: Equatable {
    let handled: Bool
    let clearDraft: Bool
    let fillDraft: String?
    let action: String?
    let dialog: String?
    let notice: String?
    let level: String?
    let copyText: String?
}

struct BridgeHostInfo: Equatable {
    let title: String
    let text: String
    let clipped: Bool
    let mono: Bool
}

struct BridgeSession: Codable, Identifiable, Equatable {
    let id: String
    let deviceId: String
    let deviceName: String
    let devicePlatform: String
    let title: String
    let cwd: String
    let firstMessage: String
    let online: Bool
    let busy: Bool
    let openable: Bool
    let messageCount: Int
    let updatedAt: Double
    let enc: Bool?
    let encReason: String?
    let current: Bool
}

struct BridgeInboxRow: Codable, Identifiable, Equatable {
    let key: String
    let kind: String
    let subkind: String
    let title: String
    let detail: String
    let timeLabel: String
    let roomId: String
    let deviceId: String
    let at: Double
    let dismissible: Bool
    let confirmDialogId: String

    var id: String { key }
}

struct BridgeInboxSection: Codable, Identifiable, Equatable {
    let kind: String
    let label: String
    let rows: [BridgeInboxRow]

    var id: String { kind }
}

struct BridgeSchedule: Codable, Identifiable, Equatable {
    let id: String
    let roomId: String
    let roomTitle: String
    let displayText: String
    let hasText: Bool
    let status: String
    let state: String
    let segment: String
    let kind: String
    let nextAt: Double
    let expireAt: Double
    let at: Double?
    let intervalMs: Double?
    let maxFires: Int?
    let firedCount: Int
    let lastError: String
    let deliveryUnknown: Bool
    let dispatching: Bool
    let cancelLabel: String
    let cancelable: Bool
}

struct BridgeUsage: Codable, Equatable {
    let tokensTotal: Double?
    let tokensInput: Double?
    let tokensOutput: Double?
    let cacheRead: Double?
    let cacheWrite: Double?
    let contextTokens: Double?
    let contextWindow: Double?
    let contextPercent: Double?
    let cacheHitPercent: Int?

    static let empty = BridgeUsage(
        tokensTotal: nil,
        tokensInput: nil,
        tokensOutput: nil,
        cacheRead: nil,
        cacheWrite: nil,
        contextTokens: nil,
        contextWindow: nil,
        contextPercent: nil,
        cacheHitPercent: nil
    )
}

struct BridgeQueueItem: Codable, Identifiable, Equatable {
    let id: String
    let source: String
    let sourceLabel: String
    let segment: String
    let segmentLabel: String
    let text: String
    let status: String
    let statusLabel: String
    let at: Double
    let cid: String
    let truncated: Bool
    let textHash: String
    let error: String
}

struct BridgeOutboxItem: Codable, Identifiable, Equatable {
    let cid: String
    let text: String
    let status: String
    let at: Double?
    let handedAt: Double?
    let error: String
    let unknown: Bool

    var id: String { cid }
}

struct BridgeHostQueueItem: Codable, Equatable {
    let segment: String
    let text: String
}

struct BridgeQueue: Codable, Equatable {
    let remote: [BridgeQueueItem]
    let outbox: [BridgeOutboxItem]
    let outboxTitle: String
    let host: [BridgeHostQueueItem]
    let summary: String
    let count: Int
    let reconnecting: Bool

    static let empty = BridgeQueue(remote: [], outbox: [], outboxTitle: "Pending on this page", host: [], summary: "", count: 0, reconnecting: false)
}

struct BridgeTaskItem: Codable, Identifiable, Equatable {
    let id: String
    let content: String
    let status: String
    let activeForm: String
}

struct BridgeTaskProgress: Codable, Equatable {
    let total: Int
    let completed: Int
}

struct BridgeSubagent: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let task: String
    let status: String
    let startedAt: Double?
    let currentActivity: String
}

struct BridgeModelMeta: Codable, Equatable {
    let provider: String
    let modelId: String
    let name: String

    var displayName: String {
        if !name.isEmpty { return name }
        if !modelId.isEmpty { return modelId }
        return provider
    }
}

struct BridgeHistory: Codable, Equatable {
    let status: String
    let error: String
    let truncated: Bool
    let historyIncomplete: Bool

    static let done = BridgeHistory(status: "done", error: "", truncated: false, historyIncomplete: false)
}

struct BridgeTurn: Codable {
    let id: String
    let user: BridgeUser?
    let assistant: BridgeAssistant?
}

struct BridgeUser: Codable {
    let key: String?
    let text: String
    let failed: String?
    let status: String?
    let images: [BridgeImage]?
}

struct BridgeAssistant: Codable {
    let key: String?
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
    let images: [BridgeImage]?
}

enum PiAppTheme: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct PendingImagePreview: Identifiable, Equatable {
    let id = UUID()
    var image: UIImage?
    let mimeType: String
}

struct ForkMessageOption: Identifiable, Equatable {
    let id: String
    let text: String
}

struct BodySearchHitRow: Identifiable, Equatable {
    let session: String
    let sessionId: String
    let title: String
    let cwd: String
    let matchCount: Int
    let snippets: [String]
    let deviceId: String

    var id: String { session + "|" + sessionId }
}

struct BridgeSearchResult: Equatable {
    let query: String
    let titles: [BridgeSession]
    let body: [BodySearchHitRow]
    let bodyError: String
    let truncatedText: String
    let partialText: String
}

struct UsageTotalsModel: Equatable {
    let tokens: Double
    let messagesUser: Double
    let messagesAssistant: Double
    let sessions: Double
    let activeDays: Double
}

struct UsageModelRow: Identifiable, Equatable {
    let provider: String
    let model: String
    let tokens: Double
    var id: String { provider + "/" + model }
    var displayName: String { model.isEmpty ? provider : (provider.isEmpty ? model : "\(provider) · \(model)") }
}

struct UsageDayRow: Identifiable, Equatable {
    let date: String
    let tokens: Double
    let messages: Double
    let sessions: Double
    var id: String { date }
}

struct UsageSnapshotSummary: Equatable {
    let totals: UsageTotalsModel?
    let streakCurrent: Int
    let streakLongest: Int
    let peakDate: String
    let peakTokens: Double
    let models: [UsageModelRow]
    let days: [UsageDayRow]
    let generatedAt: Double?
    let stale: Bool
    let truncated: Bool
    let scannedFiles: Int
    let totalFiles: Int
}

struct HostDiagIssue: Identifiable, Equatable {
    let id: String
    let code: String
    let message: String
    let at: Double?
}

struct HostDiagModel: Equatable {
    let piVersion: String
    let nodeVersion: String
    let platform: String
    let arch: String
    let extensionVersion: String
    let attachActive: Bool?
    let attachExpiresAt: Double?
    let attachDeviceId: String
    let tapState: String
    let tapCaptures: Int?
    let tapOpen: Int?
    let recentErrors: [HostDiagIssue]
    let logTail: String
}

struct HostDiagResult: Equatable {
    let available: Bool
    let message: String
    let diag: HostDiagModel?
}

struct TreeFlatNode: Identifiable, Equatable {
    let id: String
    let label: String
    let depth: Int
    let current: Bool
    let entryType: String
    let role: String
    let bookmarked: Bool
}

struct ExportSessionResult: Equatable {
    let text: String
    let truncated: Bool
    let chars: Int?
    let bytes: Int?
}

struct PairCodeResult: Equatable {
    let code: String
    let displayCode: String
    let expiresAt: Double
    let pairRef: String
    let unixCommand: String
    let windowsCommand: String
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
    private static let themeKey = "pi.native.theme"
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
    @Published var uiPrompt: BridgeUiPrompt?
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

    // Live Pi-Remote feature state (sidebar sessions, devices, inbox, schedules, usage, history)
    @Published var devices: [BridgeDevice] = []
    @Published var sessions: [BridgeSession] = []
    @Published var selectedDeviceId: String = ""
    @Published var currentTitle: String = ""
    @Published var currentCwd: String = ""
    @Published var currentDeviceId: String = ""
    @Published var currentDeviceName: String = ""
    @Published var currentDevicePlatform: String = ""
    @Published var currentEnc: Bool?
    @Published var currentEncReason: String?
    @Published var inboxSections: [BridgeInboxSection] = []
    @Published var schedules: [BridgeSchedule] = []
    @Published var usage: BridgeUsage = .empty
    @Published var modelMeta: BridgeModelMeta?
    @Published var history: BridgeHistory = .done
    @Published var canManageDevices: Bool = false
    @Published var pendingImageCount: Int = 0
    @Published var pendingImagePreviews: [PendingImagePreview] = []
    @Published var pendingFiles: [BridgeFileRef] = []
    @Published var sendMode: String = "steer"
    @Published var serverCaps: [String] = []
    @Published var toastMessage: String?
    @Published var theme: PiAppTheme = .system
    @Published var queue: BridgeQueue = .empty
    @Published var tasks: [BridgeTaskItem] = []
    @Published var taskProgress: BridgeTaskProgress?
    @Published var taskListUnavailable: Bool = false
    @Published var subagents: [BridgeSubagent] = []
    @Published var imageCache: [String: UIImage] = [:]
    @Published var changesView: BridgeChangesView?
    @Published var changesLoading: Bool = false
    @Published var changesError: String = ""
    @Published var changesLoadedRoomId: String = ""
    @Published var shellLog: String = ""
    @Published var shellStatus: String = "idle"
    @Published var shellShell: String = ""
    @Published var shellCwd: String = ""
    @Published var shellEncrypted: Bool = false
    @Published var shellError: String = ""
    @Published var settingsPrefs: BridgeSettingsPrefs?
    @Published var settingsPrefsLoading: Bool = false
    @Published var settingsPrefsError: String = ""
    @Published var extensionsInfo: BridgeExtensions?
    @Published var extensionsLoading: Bool = false
    @Published var extensionsError: String = ""
    @Published var fileCandidates: [BridgeFileRef] = []

    private var shellId: String = ""
    private var shellRoomId: String = ""
    private var toastToken: Int = 0
    private var draftOwnerRoomId: String = ""
    private var lastDraftFromEngine: String = ""
    private var draftSyncWork: DispatchWorkItem?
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
        if let raw = UserDefaults.standard.string(forKey: Self.themeKey), let saved = PiAppTheme(rawValue: raw) {
            theme = saved
        }
    }

    func setTheme(_ next: PiAppTheme) {
        theme = next
        UserDefaults.standard.set(next.rawValue, forKey: Self.themeKey)
    }

    func flash(_ message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        toastToken += 1
        let token = toastToken
        toastMessage = trimmed
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            guard let self, self.toastToken == token else { return }
            self.toastMessage = nil
        }
    }

    func clearToast() {
        toastToken += 1
        toastMessage = nil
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
        guard !text.isEmpty || pendingImageCount > 0 || !pendingFiles.isEmpty, !isStreaming else { return }
        draft = ""
        lastDraftFromEngine = ""
        draftSyncWork?.cancel()
        engine?.send(text)
    }

    func sendQuick(_ text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !isStreaming else { return }
        engine?.send(value)
    }

    func appendToDraft(_ text: String) {
        let quoted = text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .prefix(12)
            .map { "> \($0)" }
            .joined(separator: "\n")
        guard !quoted.isEmpty else { return }
        let existing = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = existing.isEmpty ? "\(quoted)\n\n" : "\(existing)\n\n\(quoted)\n\n"
    }

    func syncDraftToEngine() {
        guard draft != lastDraftFromEngine else { return }
        let value = draft
        lastDraftFromEngine = value
        draftSyncWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.engine?.setDraft(value)
        }
        draftSyncWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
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

    // MARK: - Live feature actions

    private func runRPC(
        _ method: String,
        args: [String: Any] = [:],
        successToast: String? = nil,
        completion: ((Result<Any?, Error>) -> Void)? = nil
    ) {
        engine?.rpc(method: method, args: args) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                if case .success = result, let toast = successToast { self.flash(toast) }
                completion?(result)
            }
        }
    }

    func openSession(_ row: BridgeSession) {
        runRPC("openSession", args: ["roomId": row.id, "deviceId": row.deviceId]) { [weak self] result in
            if case .failure(let error) = result { self?.flash(error.localizedDescription) }
        }
    }

    func openRoom(_ roomId: String, deviceId: String = "") {
        guard !roomId.isEmpty else { return }
        var args: [String: Any] = ["roomId": roomId]
        if !deviceId.isEmpty { args["deviceId"] = deviceId }
        runRPC("openSession", args: args) { [weak self] result in
            if case .failure(let error) = result { self?.flash(error.localizedDescription) }
        }
    }

    func selectDevice(_ id: String) {
        guard !id.isEmpty else { return }
        runRPC("selectDevice", args: ["deviceId": id]) { [weak self] result in
            if case .failure(let error) = result { self?.flash(error.localizedDescription) }
        }
    }

    func refreshSessions() {
        engine?.refreshSessions()
    }

    func openInboxRow(_ row: BridgeInboxRow) {
        runRPC("openInboxRow", args: ["key": row.key]) { [weak self] result in
            if case .failure(let error) = result { self?.flash(error.localizedDescription) }
        }
    }

    func dismissInboxRow(_ row: BridgeInboxRow) {
        engine?.rpc(method: "dismissInbox", args: ["key": row.key, "at": row.at]) { _ in }
    }

    func answerDialogInRoom(roomId: String, dialogId: String, action: String, completion: @escaping (Bool, String?) -> Void) {
        runRPC("answerDialogTo", args: ["roomId": roomId, "dialogId": dialogId, "action": action]) { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func renameSession(_ name: String, completion: @escaping (Bool, String?) -> Void) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion(false, "Enter a session name")
            return
        }
        runRPC("renameSession", args: ["name": trimmed], successToast: "Session name changed") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func cloneSession(completion: @escaping (Bool, String?) -> Void) {
        runRPC("cloneSession", successToast: "Current branch copied. A new session will appear in the list") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, "Clone failed: \(error.localizedDescription)")
            }
        }
    }

    func compactSession(instructions: String, completion: @escaping (String?, String?) -> Void) {
        let custom = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        runRPC("compactSession", args: custom.isEmpty ? [:] : ["customInstructions": custom]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let text = data["text"] as? String ?? ""
                completion(text.isEmpty ? "Context compacted" : text, nil)
            case .failure(let error):
                completion(nil, "Compaction failed: \(error.localizedDescription)")
            }
        }
    }

    func regenerate(completion: @escaping (Bool, String?) -> Void) {
        runRPC("regenerate", successToast: "Answering again") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, "Regenerate answer failed: \(error.localizedDescription)")
            }
        }
    }

    func forkReply(key: String, completion: @escaping (Bool, String?) -> Void) {
        guard !key.isEmpty else {
            completion(false, "Could not locate this turn in the session tree")
            return
        }
        runRPC("forkReply", args: ["key": key], successToast: "Branched from this message") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, "Branching failed: \(error.localizedDescription)")
            }
        }
    }

    func loadForkMessages(completion: @escaping ([ForkMessageOption], String?) -> Void) {
        runRPC("getForkMessages") { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let messages = (data["messages"] as? [[String: Any]] ?? []).compactMap { item -> ForkMessageOption? in
                    guard let id = item["id"] as? String, !id.isEmpty else { return nil }
                    return ForkMessageOption(id: id, text: item["text"] as? String ?? "User message")
                }
                completion(messages, nil)
            case .failure(let error):
                completion([], error.localizedDescription)
            }
        }
    }

    func forkMessage(_ entryId: String, completion: @escaping (Bool, String?) -> Void) {
        runRPC("forkMessage", args: ["entryId": entryId], successToast: "Branched from this message. A new session will appear in the list") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, "Branching failed: \(error.localizedDescription)")
            }
        }
    }

    func retryUser(key: String, text: String) {
        runRPC("retryUser", args: ["key": key, "text": text]) { [weak self] result in
            if case .failure(let error) = result { self?.flash(error.localizedDescription) }
        }
    }

    func cancelSchedule(_ id: String, completion: @escaping (Bool, String?) -> Void) {
        runRPC("cancelSchedule", args: ["scheduleId": id], successToast: "Scheduled message canceled") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func fetchScheduleText(_ id: String, completion: @escaping (String?, String?) -> Void) {
        runRPC("fetchScheduleText", args: ["id": id]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                completion(data["text"] as? String, nil)
            case .failure(let error):
                completion(nil, error.localizedDescription)
            }
        }
    }

    func createSchedule(
        text: String,
        kind: String,
        at: Double?,
        minutes: String,
        maxFires: String,
        expireHours: String,
        completion: @escaping (Bool, String?) -> Void
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion(false, "Enter the content to schedule first")
            return
        }
        if kind == "once" {
            guard let at, at > Date().timeIntervalSince1970 * 1000 else {
                completion(false, "Select a time in the future")
                return
            }
        } else {
            let m = Double(minutes.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
            guard m >= 1 else {
                completion(false, "Interval must be at least 1 minute")
                return
            }
        }
        var args: [String: Any] = ["text": trimmed, "kind": kind, "segment": sendMode == "follow_up" ? "follow_up" : "steer"]
        if kind == "once", let at { args["at"] = at } else if let m = Double(minutes.trimmingCharacters(in: .whitespacesAndNewlines)) { args["minutes"] = m }
        if let count = Int(maxFires.trimmingCharacters(in: .whitespacesAndNewlines)), count > 0 { args["maxFires"] = count }
        if let hours = Double(expireHours.trimmingCharacters(in: .whitespacesAndNewlines)), hours > 0 { args["expireHours"] = hours }
        runRPC("createSchedule", args: args, successToast: "Scheduled message created") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func search(_ query: String, completion: @escaping (BridgeSearchResult?, String?) -> Void) {
        runRPC("search", args: ["query": query]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let titles = (data["titles"] as? [[String: Any]] ?? []).compactMap { item -> BridgeSession? in
                    guard let id = item["id"] as? String, !id.isEmpty else { return nil }
                    return BridgeSession(
                        id: id,
                        deviceId: item["deviceId"] as? String ?? "",
                        deviceName: item["deviceName"] as? String ?? "",
                        devicePlatform: item["devicePlatform"] as? String ?? "",
                        title: item["title"] as? String ?? id,
                        cwd: item["cwd"] as? String ?? "",
                        firstMessage: item["firstMessage"] as? String ?? "",
                        online: item["online"] as? Bool ?? false,
                        busy: item["busy"] as? Bool ?? false,
                        openable: item["openable"] as? Bool ?? false,
                        messageCount: item["messageCount"] as? Int ?? 0,
                        updatedAt: Self.double(item["updatedAt"]) ?? 0,
                        enc: item["enc"] as? Bool,
                        encReason: item["encReason"] as? String,
                        current: item["current"] as? Bool ?? false
                    )
                }
                let bodyDict = data["body"] as? [String: Any] ?? [:]
                let body = (bodyDict["results"] as? [[String: Any]] ?? []).compactMap { item -> BodySearchHitRow? in
                    let session = item["session"] as? String ?? ""
                    let sessionId = item["id"] as? String ?? ""
                    guard !session.isEmpty || !sessionId.isEmpty else { return nil }
                    return BodySearchHitRow(
                        session: session,
                        sessionId: sessionId,
                        title: item["title"] as? String ?? session,
                        cwd: item["cwd"] as? String ?? "",
                        matchCount: item["matchCount"] as? Int ?? 0,
                        snippets: (item["snippets"] as? [String]) ?? [],
                        deviceId: self.selectedDeviceId
                    )
                }
                completion(BridgeSearchResult(
                    query: data["query"] as? String ?? query,
                    titles: titles,
                    body: body,
                    bodyError: bodyDict["error"] as? String ?? "",
                    truncatedText: bodyDict["truncatedText"] as? String ?? "",
                    partialText: bodyDict["partialText"] as? String ?? ""
                ), nil)
            case .failure(let error):
                completion(nil, error.localizedDescription)
            }
        }
    }

    func openSearchHit(_ hit: BodySearchHitRow) {
        runRPC("openSearchHit", args: [
            "id": hit.sessionId,
            "session": hit.session,
            "title": hit.title,
            "cwd": hit.cwd,
            "deviceId": hit.deviceId
        ]) { [weak self] result in
            if case .failure(let error) = result { self?.flash(error.localizedDescription) }
        }
    }

    func createSession(deviceId: String, cwd: String, completion: @escaping (Bool, String?) -> Void) {
        runRPC("newSession", args: ["deviceId": deviceId, "cwd": cwd]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                if data["ok"] as? Bool == true {
                    if data["alreadyRunning"] as? Bool == true {
                        completion(true, "A session was already running in this folder; opened it instead")
                    } else {
                        completion(true, nil)
                    }
                } else {
                    completion(false, data["error"] as? String ?? "Failed to start")
                }
            case .failure(let error):
                completion(false, error.localizedDescription)
            }
        }
    }

    func loadUsage(force: Bool = false, completion: @escaping (UsageSnapshotSummary?, String?) -> Void) {
        runRPC("loadUsage", args: ["force": force]) { result in
            switch result {
            case .failure(let error):
                completion(nil, error.localizedDescription)
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                guard data["available"] as? Bool == true, let snapshot = data["snapshot"] as? [String: Any] else {
                    let reason = data["reason"] as? String ?? "no_data"
                    completion(nil, Self.usageReasonText(reason))
                    return
                }
                let summary = snapshot["summary"] as? [String: Any] ?? [:]
                let totalsDict = summary["totals"] as? [String: Any] ?? [:]
                let totals = UsageTotalsModel(
                    tokens: Self.double(totalsDict["tokens"]) ?? 0,
                    messagesUser: Self.double(totalsDict["messagesUser"]) ?? 0,
                    messagesAssistant: Self.double(totalsDict["messagesAssistant"]) ?? 0,
                    sessions: Self.double(totalsDict["sessions"]) ?? 0,
                    activeDays: Self.double(totalsDict["activeDays"]) ?? 0
                )
                let streaks = summary["streaks"] as? [String: Any] ?? [:]
                let peaks = summary["peaks"] as? [String: Any] ?? [:]
                let peakTokens = peaks["tokens"] as? [String: Any] ?? [:]
                let models = (summary["models"] as? [[String: Any]] ?? []).map { row in
                    UsageModelRow(
                        provider: row["provider"] as? String ?? "",
                        model: row["model"] as? String ?? "",
                        tokens: Self.double(row["tokens"]) ?? 0
                    )
                }
                let days = (snapshot["days"] as? [[String: Any]] ?? []).map { row -> UsageDayRow in
                    let tokens = row["tokens"] as? [String: Any] ?? [:]
                    let messages = row["messages"] as? [String: Any] ?? [:]
                    return UsageDayRow(
                        date: row["date"] as? String ?? "",
                        tokens: Self.double(tokens["total"]) ?? 0,
                        messages: Self.double(messages["user"]) ?? 0,
                        sessions: Self.double(row["sessions"]) ?? 0
                    )
                }
                let coverage = snapshot["coverage"] as? [String: Any] ?? [:]
                completion(UsageSnapshotSummary(
                    totals: totalsDict.isEmpty ? nil : totals,
                    streakCurrent: streaks["current"] as? Int ?? 0,
                    streakLongest: streaks["longest"] as? Int ?? 0,
                    peakDate: peakTokens["date"] as? String ?? "",
                    peakTokens: Self.double(peakTokens["value"]) ?? 0,
                    models: models,
                    days: days,
                    generatedAt: Self.double(snapshot["generatedAt"]),
                    stale: data["stale"] as? Bool ?? false,
                    truncated: coverage["truncated"] as? Bool ?? false,
                    scannedFiles: coverage["parsedFiles"] as? Int ?? 0,
                    totalFiles: coverage["files"] as? Int ?? 0
                ), nil)
            }
        }
    }

    private static func usageReasonText(_ reason: String) -> String {
        switch reason {
        case "unsupported": return "Usage activity data unavailable: the current extension / relay does not support usage.activity.v1."
        case "device_offline": return "Device offline; no cached usage data is available."
        case "timeout": return "Timed out reading local usage data. Please try again."
        case "stale": return "Data may not be up to date."
        default: return "No usage activity yet. It will appear here once you start chatting with pi."
        }
    }

    func loadSessionInfo(completion: @escaping (String?, String?) -> Void) {
        runRPC("loadSessionInfo") { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                completion(data["branch"] as? String, data["modelLine"] as? String)
            case .failure:
                completion(nil, nil)
            }
        }
    }

    func addImageData(_ data: Data, mimeType: String, completion: @escaping (Bool, String?) -> Void) {
        let base64 = data.base64EncodedString()
        let image = UIImage(data: data)
        runRPC("addImages", args: ["images": [["data": base64, "mimeType": mimeType]]]) { [weak self] result in
            switch result {
            case .success:
                if let self {
                    self.pendingImagePreviews.append(PendingImagePreview(image: image, mimeType: mimeType))
                }
                completion(true, nil)
            case .failure(let error):
                completion(false, error.localizedDescription)
            }
        }
    }

    func removeImage(at index: Int) {
        guard index >= 0, index < pendingImagePreviews.count else { return }
        pendingImagePreviews.remove(at: index)
        engine?.rpc(method: "removeImage", args: ["index": index]) { _ in }
    }

    func clearImages() {
        pendingImagePreviews.removeAll()
        engine?.rpc(method: "clearImages", args: [:]) { _ in }
    }

    func loadMentionCandidates(query: String = "", completion: @escaping ([BridgeFileRef], String?) -> Void) {
        runRPC("mentionCandidates", args: ["query": query]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let files = (data["files"] as? [[String: Any]] ?? []).compactMap { item -> BridgeFileRef? in
                    guard let path = item["path"] as? String, !path.isEmpty else { return nil }
                    return BridgeFileRef(path: path, label: item["label"] as? String ?? path)
                }
                completion(files, nil)
            case .failure(let error):
                completion([], error.localizedDescription)
            }
        }
    }

    func addPendingFile(_ path: String, completion: @escaping (Bool, String?) -> Void) {
        let clean = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { completion(false, "File reference path is empty"); return }
        runRPC("addPendingFiles", args: ["files": [["path": clean]]]) { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func removePendingFile(_ path: String) {
        guard !path.isEmpty else { return }
        engine?.rpc(method: "removePendingFile", args: ["path": path]) { _ in }
    }

    func clearPendingFiles() {
        engine?.rpc(method: "clearPendingFiles", args: [:]) { _ in }
    }

    // MARK: - Slash commands / text files / host info

    private func parseSlashResult(_ raw: Any?) -> BridgeSlashResult {
        let data = raw as? [String: Any] ?? [:]
        return BridgeSlashResult(
            handled: data["handled"] as? Bool ?? false,
            clearDraft: data["clearDraft"] as? Bool ?? false,
            fillDraft: data["fillDraft"] as? String,
            action: data["action"] as? String,
            dialog: data["dialog"] as? String,
            notice: data["notice"] as? String,
            level: data["level"] as? String,
            copyText: data["copyText"] as? String
        )
    }

    func loadSlashCandidates(query: String, refresh: Bool = false, completion: @escaping ([BridgeSlashGroup]) -> Void) {
        var args: [String: Any] = ["query": query]
        if refresh { args["refresh"] = true }
        runRPC("slashCandidates", args: args) { result in
            guard case .success(let raw) = result else {
                completion([])
                return
            }
            let data = raw as? [String: Any] ?? [:]
            let groups = (data["groups"] as? [[String: Any]] ?? []).compactMap { group -> BridgeSlashGroup? in
                let rows = (group["rows"] as? [[String: Any]] ?? []).compactMap { item -> BridgeSlashRow? in
                    guard let key = item["key"] as? String, let name = item["name"] as? String else { return nil }
                    return BridgeSlashRow(key: key, name: name, desc: item["desc"] as? String ?? "")
                }
                guard !rows.isEmpty else { return nil }
                return BridgeSlashGroup(title: group["title"] as? String ?? "", rows: rows)
            }
            completion(groups)
        }
    }

    func runSlashRow(_ row: BridgeSlashRow, draft: String, completion: @escaping (BridgeSlashResult?, String?) -> Void) {
        runRPC("runSlashRow", args: ["key": row.key, "draft": draft]) { result in
            switch result {
            case .success(let raw):
                completion(self.parseSlashResult(raw), nil)
            case .failure(let error):
                completion(nil, error.localizedDescription)
            }
        }
    }

    func runSlashInput(_ text: String, completion: @escaping (BridgeSlashResult?, String?) -> Void) {
        runRPC("runSlash", args: ["text": text]) { result in
            switch result {
            case .success(let raw):
                completion(self.parseSlashResult(raw), nil)
            case .failure(let error):
                completion(nil, error.localizedDescription)
            }
        }
    }

    func insertTextFile(name: String, data: Data, completion: @escaping (Bool, String?, String?) -> Void) {
        let safeName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !safeName.isEmpty else {
            completion(false, "Could not read file", nil)
            return
        }
        if data.count > 64 * 1024 {
            completion(false, "\(safeName) exceeds 64 KB and wasn’t inserted", nil)
            return
        }
        runRPC("insertTextFile", args: ["name": safeName, "dataBase64": data.base64EncodedString()]) { result in
            switch result {
            case .success(let raw):
                let dict = raw as? [String: Any] ?? [:]
                if dict["truncated"] as? Bool == true {
                    let omitted = dict["omittedChars"] as? Int ?? 0
                    completion(true, nil, "\(safeName) is too long; truncated \(omitted) characters")
                } else {
                    completion(true, nil, nil)
                }
            case .failure(let error):
                completion(false, error.localizedDescription, nil)
            }
        }
    }

    func readHostInfo(kind: String, pageId: String = "", completion: @escaping (BridgeHostInfo?, String?) -> Void) {
        var args: [String: Any] = ["kind": kind]
        if !pageId.isEmpty { args["pageId"] = pageId }
        runRPC("readHostInfo", args: args) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let info = BridgeHostInfo(
                    title: data["title"] as? String ?? "",
                    text: data["text"] as? String ?? "",
                    clipped: data["clipped"] as? Bool ?? false,
                    mono: data["mono"] as? Bool ?? false
                )
                completion(info, nil)
            case .failure(let error):
                completion(nil, error.localizedDescription)
            }
        }
    }

    // MARK: - Changes pane

    func loadChanges(force: Bool = false) {
        guard !roomId.isEmpty else {
            changesView = nil
            changesLoading = false
            changesError = ""
            return
        }
        if !force && changesLoadedRoomId == roomId && changesView != nil { return }
        let targetRoom = roomId
        changesLoading = true
        changesError = ""
        runRPC("readChanges") { [weak self] result in
            guard let self else { return }
            guard self.roomId == targetRoom else { return }
            self.changesLoading = false
            switch result {
            case .success(let raw):
                let dict = raw as? [String: Any] ?? [:]
                guard let viewRaw = dict["view"] as? [String: Any] else {
                    self.changesView = nil
                    self.changesLoadedRoomId = targetRoom
                    return
                }
                let files = (viewRaw["files"] as? [[String: Any]] ?? []).compactMap { item -> BridgeChangeFile? in
                    guard let path = item["path"] as? String, !path.isEmpty else { return nil }
                    let rows = (item["rows"] as? [[String: Any]] ?? []).map { row in
                        BridgeChangeRow(
                            kind: row["kind"] as? String ?? "context",
                            n: row["n"] as? Int,
                            text: row["text"] as? String ?? "",
                            count: row["count"] as? Int,
                            label: row["label"] as? String ?? "",
                            variant: row["variant"] as? String ?? ""
                        )
                    }
                    return BridgeChangeFile(
                        path: path,
                        added: item["added"] as? Int ?? 0,
                        removed: item["removed"] as? Int ?? 0,
                        isNew: item["isNew"] as? Bool ?? false,
                        edits: item["edits"] as? Int ?? 0,
                        truncated: item["truncated"] as? Bool,
                        rows: rows
                    )
                }
                self.changesView = BridgeChangesView(
                    files: files,
                    added: viewRaw["added"] as? Int ?? 0,
                    removed: viewRaw["removed"] as? Int ?? 0,
                    truncated: viewRaw["truncated"] as? Bool ?? false
                )
                self.changesLoadedRoomId = targetRoom
            case .failure(let error):
                self.changesError = error.localizedDescription
            }
        }
    }

    // MARK: - Transcript images

    func imageCacheKey(_ image: BridgeImage) -> String {
        "\(image.entryId):\(image.blockIndex ?? -1)"
    }

    func fetchOriginalImage(_ image: BridgeImage, completion: @escaping (Bool, String?) -> Void) {
        guard !image.entryId.isEmpty, let index = image.blockIndex, index >= 0 else {
            completion(false, "This image can't be loaded on this device")
            return
        }
        runRPC("getImage", args: ["entryId": image.entryId, "blockIndex": index]) { result in
            switch result {
            case .success(let raw):
                let dict = raw as? [String: Any] ?? [:]
                if dict["ok"] as? Bool == false {
                    completion(false, dict["error"] as? String ?? "Failed to load original image")
                    return
                }
                guard let mime = dict["mimeType"] as? String, !mime.isEmpty,
                      let base64 = dict["data"] as? String, !base64.isEmpty,
                      let bytes = Data(base64Encoded: base64), let decoded = UIImage(data: bytes) else {
                    completion(false, "The original image data is empty or in an invalid format")
                    return
                }
                self.imageCache[self.imageCacheKey(image)] = decoded
                completion(true, nil)
            case .failure(let error):
                completion(false, error.localizedDescription)
            }
        }
    }

    // MARK: - Queue / tasks / drafts

    func refreshQueue() {
        runRPC("refreshRemoteQueue") { [weak self] result in
            if case .failure(let error) = result { self?.flash(error.localizedDescription) }
        }
    }

    func queueSendNow(_ item: BridgeQueueItem, interrupt: Bool = true, completion: @escaping (Bool, String?) -> Void) {
        runRPC("queueSendNow", args: ["id": item.id, "interrupt": interrupt]) { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func queueEdit(_ id: String, text: String, baseHash: String?, completion: @escaping (Bool, String?) -> Void) {
        var args: [String: Any] = ["id": id, "text": text]
        if let baseHash, !baseHash.isEmpty { args["baseHash"] = baseHash }
        runRPC("queueEdit", args: args, successToast: "Queued message updated") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func queueCancel(_ id: String, completion: @escaping (Bool, String?) -> Void) {
        runRPC("queueCancel", args: ["id": id], successToast: "Queued message canceled") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func fetchQueueFullText(_ id: String, completion: @escaping (String?, String?, String?) -> Void) {
        runRPC("queueFetchFullText", args: ["id": id]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                completion(data["text"] as? String, data["textHash"] as? String, nil)
            case .failure(let error):
                completion(nil, nil, error.localizedDescription)
            }
        }
    }

    func outboxRetry(_ item: BridgeOutboxItem, reviewed: Bool, completion: @escaping (Bool, String?) -> Void) {
        runRPC("outboxRetry", args: ["cid": item.cid, "reviewed": reviewed]) { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func outboxCancel(_ item: BridgeOutboxItem, completion: @escaping (Bool, String?) -> Void) {
        runRPC("outboxCancel", args: ["cid": item.cid]) { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    // MARK: - Session row actions

    func renameSession(_ row: BridgeSession, name: String, completion: @escaping (Bool, String?) -> Void) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion(false, "Enter a session name")
            return
        }
        runRPC("renameSession", args: ["name": trimmed, "sessionId": row.id, "deviceId": row.deviceId], successToast: "Session name changed") { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func exportSession(_ row: BridgeSession, format: String, completion: @escaping (ExportSessionResult?, String?) -> Void) {
        exportSession(sessionId: row.id, deviceId: row.deviceId, format: format, completion: completion)
    }

    func exportSession(sessionId: String, deviceId: String, format: String, completion: @escaping (ExportSessionResult?, String?) -> Void) {
        runRPC("exportSession", args: ["sessionId": sessionId, "deviceId": deviceId, "format": format]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                completion(ExportSessionResult(
                    text: data["text"] as? String ?? "",
                    truncated: data["truncated"] as? Bool ?? false,
                    chars: data["chars"] as? Int,
                    bytes: data["bytes"] as? Int
                ), nil)
            case .failure(let error):
                completion(nil, error.localizedDescription)
            }
        }
    }

    func deleteSession(_ row: BridgeSession, completion: @escaping (Bool, String?) -> Void) {
        runRPC("deleteSession", args: ["sessionId": row.id, "deviceId": row.deviceId]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let status = data["status"] as? String ?? "deleted"
                let method = data["method"] as? String
                if status == "already_deleted" {
                    completion(true, "The file was already gone. Server copies have been cleared")
                } else if method == "trash" {
                    completion(true, "Moved to the trash")
                } else {
                    completion(true, "Deleted from the device")
                }
            case .failure(let error):
                completion(false, "Delete failed: \(error.localizedDescription)")
            }
        }
    }

    func forkSessionFile(_ row: BridgeSession, completion: @escaping (Bool, String?) -> Void) {
        runRPC("forkSessionFile", args: ["sessionId": row.id, "deviceId": row.deviceId]) { result in
            switch result {
            case .success: completion(true, "Branched into a new session")
            case .failure(let error): completion(false, "Branching failed: \(error.localizedDescription)")
            }
        }
    }

    func loadTree(filter: String, query: String, completion: @escaping ([TreeFlatNode], Int, String?) -> Void) {
        runRPC("getTree", args: ["filter": filter, "query": query]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let nodes = (data["nodes"] as? [[String: Any]] ?? []).compactMap { item -> TreeFlatNode? in
                    guard let id = item["id"] as? String, !id.isEmpty else { return nil }
                    return TreeFlatNode(
                        id: id,
                        label: item["label"] as? String ?? "Node",
                        depth: item["depth"] as? Int ?? 0,
                        current: item["current"] as? Bool ?? false,
                        entryType: item["entryType"] as? String ?? "",
                        role: item["role"] as? String ?? "",
                        bookmarked: item["bookmarked"] as? Bool ?? false
                    )
                }
                completion(nodes, data["total"] as? Int ?? nodes.count, nil)
            case .failure(let error):
                completion([], 0, error.localizedDescription)
            }
        }
    }

    func navigateTree(_ nodeId: String, summarize: Bool, completion: @escaping (Bool, String?) -> Void) {
        runRPC("navigateTree", args: ["targetId": nodeId, "summarize": summarize]) { [weak self] result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let notice = data["notice"] as? String ?? "Jumped to the selected node"
                self?.flash(notice)
                completion(true, nil)
            case .failure(let error):
                completion(false, "Jump failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Devices / pairing / diagnostics

    func saveAdminToken(_ token: String) {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        savedAdminToken = trimmed
        hasSavedAdminToken = true
        PiKeychain.set(Self.adminTokenKey, trimmed)
        flash("Admin token saved")
    }

    func createPairCode(replacePairRef: String = "", completion: @escaping (PairCodeResult?, String?) -> Void) {
        guard !savedAdminToken.isEmpty else {
            completion(nil, "An admin token is required to generate pairing codes or revoke devices")
            return
        }
        var args: [String: Any] = ["adminToken": savedAdminToken]
        if !replacePairRef.isEmpty { args["replacePairRef"] = replacePairRef }
        runRPC("createPairCode", args: args) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let code = data["code"] as? String ?? ""
                let commands = data["commands"] as? [[String: Any]] ?? []
                let unix = commands.first(where: { ($0["platform"] as? String) == "unix" })?["command"] as? String ?? ""
                let windows = commands.first(where: { ($0["platform"] as? String) == "windows" })?["command"] as? String ?? ""
                guard !code.isEmpty else {
                    completion(nil, "The server did not provide a pairing code")
                    return
                }
                completion(PairCodeResult(
                    code: code,
                    displayCode: data["displayCode"] as? String ?? code,
                    expiresAt: Self.double(data["expiresAt"]) ?? 0,
                    pairRef: data["pairRef"] as? String ?? "",
                    unixCommand: unix,
                    windowsCommand: windows
                ), nil)
            case .failure(let error):
                completion(nil, error.localizedDescription)
            }
        }
    }

    func revokeDevice(_ deviceId: String, completion: @escaping (Bool, String?) -> Void) {
        guard !savedAdminToken.isEmpty else {
            completion(false, "An admin token is required to generate pairing codes or revoke devices")
            return
        }
        runRPC("revokeDevice", args: ["deviceId": deviceId, "adminToken": savedAdminToken]) { result in
            switch result {
            case .success: completion(true, nil)
            case .failure(let error): completion(false, error.localizedDescription)
            }
        }
    }

    func loadHostDiag(deviceId: String, completion: @escaping (HostDiagResult?, String?) -> Void) {
        runRPC("loadHostDiag", args: ["deviceId": deviceId]) { result in
            switch result {
            case .success(let raw):
                let data = raw as? [String: Any] ?? [:]
                let available = data["available"] as? Bool ?? false
                let message = data["message"] as? String ?? ""
                guard available, let d = data["diag"] as? [String: Any] else {
                    completion(HostDiagResult(available: false, message: message, diag: nil), nil)
                    return
                }
                let errors = (d["recentErrors"] as? [[String: Any]] ?? []).enumerated().map { index, item in
                    HostDiagIssue(
                        id: "\(index)-\(item["at"] as? Double ?? 0)-\(item["code"] as? String ?? "")",
                        code: item["code"] as? String ?? "",
                        message: item["message"] as? String ?? "",
                        at: Self.double(item["at"])
                    )
                }
                let diag = HostDiagModel(
                    piVersion: d["piVersion"] as? String ?? "",
                    nodeVersion: d["nodeVersion"] as? String ?? "",
                    platform: d["platform"] as? String ?? "",
                    arch: d["arch"] as? String ?? "",
                    extensionVersion: d["extensionVersion"] as? String ?? "",
                    attachActive: d["attachActive"] as? Bool,
                    attachExpiresAt: Self.double(d["attachExpiresAt"]),
                    attachDeviceId: d["attachDeviceId"] as? String ?? "",
                    tapState: d["tapState"] as? String ?? "",
                    tapCaptures: d["tapCaptures"] as? Int,
                    tapOpen: d["tapOpen"] as? Int,
                    recentErrors: errors,
                    logTail: d["logTail"] as? String ?? ""
                )
                completion(HostDiagResult(available: true, message: "", diag: diag), nil)
            case .failure(let error):
                completion(nil, error.localizedDescription)
            }
        }
    }

    // MARK: - Shell, files, settings prefs, extensions

    private func decodeRPC<T: Decodable>(_ type: T.Type, from value: Any) -> T? {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: []),
              let decoded = try? JSONDecoder().decode(T.self, from: data) else { return nil }
        return decoded
    }

    private func sanitizeShellOutput(_ text: String) -> String {
        var value = text.replacingOccurrences(of: "\r\n", with: "\n")
        value = value.replacingOccurrences(of: "\u{001B}\\][^\u{0007}\u{001B}]*(?:\u{0007}|\u{001B}\\\\)", with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: "\u{001B}\\[[0-9;?]*[ -/]*[@-~]", with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: "\u{001B}[@-_]", with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: "\r", with: "")
        return value
    }

    private func appendShellLog(_ text: String) {
        guard !text.isEmpty else { return }
        let combined = shellLog + sanitizeShellOutput(text)
        if combined.count > 160_000 {
            shellLog = String(combined.suffix(160_000))
        } else {
            shellLog = combined
        }
    }

    func clearShellLog() {
        shellLog = ""
    }

    func openShell(reset: Bool = false) {
        guard !roomId.isEmpty else { flash("Select a session first"); return }
        if !reset && (shellStatus == "running" || shellStatus == "connecting") && shellRoomId == roomId {
            return
        }
        shellRoomId = roomId
        shellStatus = "connecting"
        shellError = ""
        if reset {
            shellLog = ""
            shellShell = ""
            shellCwd = ""
            shellEncrypted = false
        }
        runRPC("shellOpen", args: ["cols": 80, "rows": 24, "reset": reset]) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let value):
                let dict = value as? [String: Any] ?? [:]
                guard let id = dict["shellId"] as? String, !id.isEmpty else {
                    self.shellStatus = "error"
                    self.shellError = "The shell did not start"
                    return
                }
                self.shellId = id
                self.shellShell = dict["shell"] as? String ?? "shell"
                self.shellCwd = dict["cwd"] as? String ?? ""
                self.shellEncrypted = dict["enc"] as? Bool ?? false
                self.shellStatus = "running"
            case .failure(let error):
                self.shellStatus = "error"
                self.shellError = error.localizedDescription
                self.appendShellLog("\n[\(error.localizedDescription)]\n")
            }
        }
    }

    func restartShell() {
        shellStatus = "connecting"
        shellError = ""
        openShell(reset: true)
    }

    func closeShell() {
        let current = shellId
        shellId = ""
        shellStatus = "idle"
        shellError = ""
        if !current.isEmpty {
            engine?.rpc(method: "shellClose", args: ["shellId": current]) { _ in }
        }
    }

    func sendShellInput(_ data: String) {
        guard !shellId.isEmpty, !data.isEmpty else { return }
        runRPC("shellInput", args: ["data": data]) { [weak self] result in
            if case .failure(let error) = result {
                self?.flutterMsg(error.localizedDescription)
            }
        }
    }

    private func flutterMsg(_ message: String) {
        shellError = message
        flash(message)
    }

    func resizeShell(cols: Int, rows: Int) {
        guard !shellId.isEmpty else { return }
        engine?.rpc(method: "shellResize", args: ["cols": cols, "rows": rows]) { _ in }
    }

    func handleShellEvent(_ raw: Any) {
        guard let event = raw as? [String: Any] else { return }
        let eventShellId = event["shellId"] as? String ?? ""
        guard !shellId.isEmpty, eventShellId == shellId else { return }
        let kind = event["kind"] as? String ?? ""
        if kind == "output" {
            appendShellLog(event["data"] as? String ?? "")
            return
        }
        if kind == "exit" {
            let code = event["code"] as? Int
            let signal = event["signal"] as? String
            shellStatus = "exited"
            shellId = ""
            let label: String
            if let code { label = "code \(code)" }
            else if let signal, !signal.isEmpty { label = "signal \(signal)" }
            else { label = "closed" }
            appendShellLog("\n[Process exited: \(label)]\n")
        }
    }

    func readFile(path: String, forceRefresh: Bool = false, completion: @escaping (Result<BridgeFilePayload, Error>) -> Void) {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion(.failure(PiRPCError(message: "Select a file first")))
            return
        }
        runRPC("readFile", args: ["path": trimmed, "forceRefresh": forceRefresh]) { result in
            switch result {
            case .success(let value):
                guard let payload = self.decodeRPC(BridgeFilePayload.self, from: value as Any) else {
                    completion(.failure(PiRPCError(message: "The returned file data is incomplete")))
                    return
                }
                completion(.success(payload))
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    func loadSettingsPrefs() {
        settingsPrefsLoading = true
        settingsPrefsError = ""
        runRPC("readSettingsPrefs") { [weak self] result in
            guard let self else { return }
            self.settingsPrefsLoading = false
            switch result {
            case .success(let value):
                let dict = value as? [String: Any] ?? [:]
                if let prefs = dict["prefs"], let decoded = self.decodeRPC(BridgeSettingsPrefs.self, from: prefs) {
                    self.settingsPrefs = decoded
                } else {
                    self.settingsPrefsError = "Could not read preferences"
                }
            case .failure(let error):
                self.settingsPrefsError = error.localizedDescription
            }
        }
    }

    func setSettingsPref(key: String, value: Any) {
        runRPC("setSettingsPref", args: ["key": key, "value": value]) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let raw):
                let dict = raw as? [String: Any] ?? [:]
                if let prefs = dict["prefs"], let decoded = self.decodeRPC(BridgeSettingsPrefs.self, from: prefs) {
                    self.settingsPrefs = decoded
                    if key == "appearanceTheme",
                       let nextTheme = PiAppTheme(rawValue: decoded.appearanceTheme) {
                        self.setTheme(nextTheme)
                    }
                }
            case .failure(let error):
                self.settingsPrefsError = error.localizedDescription
            }
        }
    }

    func loadFileCandidates() {
        runRPC("mentionCandidates", args: ["query": ""]) { [weak self] result in
            guard let self else { return }
            if case .success(let value) = result {
                let dict = value as? [String: Any] ?? [:]
                if let files = dict["files"],
                   let decoded = self.decodeRPC([BridgeFileRef].self, from: files) {
                    self.fileCandidates = decoded
                }
            }
        }
    }

    func loadExtensions() {
        extensionsLoading = true
        extensionsError = ""
        runRPC("readExtensions") { [weak self] result in
            guard let self else { return }
            self.extensionsLoading = false
            switch result {
            case .success(let value):
                if let decoded = self.decodeRPC(BridgeExtensions.self, from: value as Any) {
                    self.extensionsInfo = decoded
                } else {
                    self.extensionsError = "Could not read extensions"
                }
            case .failure(let error):
                self.extensionsError = error.localizedDescription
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
        uiPrompt = payload.uiPrompt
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
        if draftOwnerRoomId != payload.roomId {
            draftOwnerRoomId = payload.roomId
            draft = payload.draft
            lastDraftFromEngine = payload.draft
            draftSyncWork?.cancel()
            imageCache = [:]
            changesView = nil
            changesLoading = false
            changesError = ""
            changesLoadedRoomId = ""
            let oldShellId = shellId
            shellId = ""
            shellRoomId = ""
            shellLog = ""
            shellStatus = "idle"
            shellShell = ""
            shellCwd = ""
            shellEncrypted = false
            shellError = ""
            if !oldShellId.isEmpty {
                engine?.rpc(method: "shellClose", args: ["shellId": oldShellId]) { _ in }
            }
        }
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

        devices = payload.devices
        sessions = payload.sessions
        selectedDeviceId = payload.selectedDeviceId
        currentTitle = payload.currentTitle
        currentCwd = payload.currentCwd
        currentDeviceId = payload.currentDeviceId
        currentDeviceName = payload.currentDeviceName
        currentDevicePlatform = payload.currentDevicePlatform
        currentEnc = payload.currentEnc
        currentEncReason = payload.currentEncReason
        inboxSections = payload.inbox
        schedules = payload.schedules
        usage = payload.usage
        modelMeta = payload.modelMeta
        history = payload.history
        canManageDevices = payload.canManageDevices
        pendingImageCount = payload.pendingImageCount
        pendingFiles = payload.pendingFiles
        sendMode = payload.sendMode
        serverCaps = payload.serverCaps
        queue = payload.queue
        tasks = payload.tasks
        taskProgress = payload.taskProgress
        taskListUnavailable = payload.taskListUnavailable
        subagents = payload.subagents
        if pendingImageCount == 0 {
            if !pendingImagePreviews.isEmpty { pendingImagePreviews = [] }
        } else if pendingImagePreviews.count > pendingImageCount {
            pendingImagePreviews = Array(pendingImagePreviews.prefix(pendingImageCount))
        } else if pendingImagePreviews.count < pendingImageCount {
            let missing = pendingImageCount - pendingImagePreviews.count
            let placeholders = (0..<missing).map { _ in PendingImagePreview(image: nil, mimeType: "image/jpeg") }
            pendingImagePreviews.append(contentsOf: placeholders)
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
                next.append(ChatMessage(
                    id: "u:\(turn.id)",
                    role: .user,
                    text: user.text,
                    bridgeKey: user.key ?? turn.id,
                    failed: user.failed,
                    images: user.images ?? []
                ))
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
                            status: Self.toolStatus(tool.status),
                            images: tool.images ?? []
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
                        isRunning: assistant.isRunning,
                        bridgeKey: assistant.key ?? ""
                    ))
                }
            }
        }
        if let lastAssistant = next.lastIndex(where: { $0.role == .assistant }) {
            next[lastAssistant].isLastAssistant = true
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
