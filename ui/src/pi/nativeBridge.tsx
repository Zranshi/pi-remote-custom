/**
 * Hidden WKWebView engine for Pi Native (SwiftUI UI).
 *
 * The React tree renders nothing; it only owns the existing useRelay() state machine
 * (WebSocket, protocol, reconnect, crypto, rooms, transcript) and bridges a small
 * JSON snapshot + command channel to Swift. UI rendering stays entirely native.
 */
import { useEffect, useRef } from "react"
import { createRoot } from "react-dom/client"
import { useRelay, roomTitle } from "@/relay/useRelay"
import { toolDisplayState, type Block } from "@/relay/transcript"
import { splitTurns, turnDurationOf, runningTurnOf, type Turn } from "@/components/pi/conversation/turns"
import { finalReportItemOf, turnProcessSegments } from "@/components/pi/conversation/turnFold"
import { piItemsOf } from "@/pi/model/transcriptView"
import { approvalPartsOf, dialogIsApproval } from "@/pi/model/dialogCard"
import { modelRowsOf, modelThinkingOptionsOf, thinkingSegmentsOf } from "@/pi/model/models"
import { toolNamesOf, toolRowsOf } from "@/pi/model/dialogsData"
import { createIdentityBackup, openIdentityBackup, parseIdentityBackup, serializeIdentityBackup } from "@/pi/settings/pages/identityBackup"
import { authorizedViewerRowsOf } from "@/pi/settings/pages/identityLogic"
import { viewerIdentity as viewerIdentityFacade } from "@/relay/viewerIdentity"
import type { PiAssistantItem, PiItem, PiToolBlock } from "@/components/pi/shared/types"
import { sidebarSessionsOf, openSessionRow, type PiDeviceListedSession } from "@/pi/model/sidebarSource"
import { inboxViewOf, openInboxEntry } from "@/pi/model/inboxView"
import { scheduleStatusLine, scheduleDisplayText, scheduleCancelAction, type ScheduleCreateInput, type ScheduleEntry } from "@/relay/schedule"
import { searchSessions, bodySearchPageOf, bodySearchErrorText, bodySearchTruncatedText, bodySearchPartialText, BODY_SEARCH_QUERY_MIN } from "@/shell/searchModel"
import { forkMessagesOf, exportViewOf, treeDataOf, treeJumpNotice } from "@/pi/model/dialogsData"
import { forkTurnOf, forkEntryIdForTurn } from "@/pi/model/transcriptView"
import { gitBranchOf, gitBranchText, cacheHitOf, sessionModelLine } from "@/pi/model/sessionInfo"
import { newCid } from "@/relay/protocol"
import { errorCode, formatPairCode, pairCommands } from "@/relay/devices"
import { compactionNumbersOf, compactionResultText } from "@/relay/compactionResult"
import { queueSectionsOf, queueSummary } from "@/pi/model/tray"
import { remoteQueueSegmentLabel, remoteQueueStatusLabel, remoteQueueSourceLabel } from "@/relay/remoteQueue"
import { flattenTree, filterTree, treeJumpArgs, type TreeFilterMode } from "@/chat/treeFlatten"
import { normalizeHostDiag, hostDiagErrorText } from "@/pi/model/hostDiag"
import { agentIsActive } from "@/chat/capsules/workingModel"
import { collectTranscriptFiles, viewedMentionFiles, mergeMentionCandidates, mentionLabel, filterMentionFiles, MAX_PENDING_FILES, expandMentionText } from "@/chat/composer/mention"
import { mentionPathsIn } from "@/components/pi/composer/mentionInline"
import { SLASH_BUILTINS_COPY } from "@/pi/model/slashBuiltins"
import { slashBuiltinRows } from "@/pi/model/slashMenu"
import { slashMenuGroups } from "@/pi/model/composerInput"
import { matchExactModel, matchThinkingLevel, matchResourceCommand, parseResourceCommands, parseSlashDetailed, resourceCommandText, resourceExecArgs, resourceSourceLabel, type ResourceCommand } from "@/chat/slashParse"
import { decodeTextFile, insertFileBlock, TEXT_FILE_MAX_BYTES } from "@/chat/composerTools"
import { INSPECT_PAGES, jsonTextOf, settingsOf, sessionStateRowsOf, systemPromptViewOf } from "@/pi/model/dialogsData"
import { changesViewOf } from "@/pi/model/changesView"
import { fileErrorTextOf, filePayloadOf } from "@/pi/model/filePayload"
import { filePathTarget } from "@/shell/filePreview"
import { SETTINGS_PREFS_EVENT, loadSettingsLocal, patchSettingsLocal, SETTINGS_STORAGE_KEY } from "@/pi/settings/model"
import { hostCommandsOf, mcpServersOf } from "@/pi/settings/pages/extensionsLogic"

type BridgeImage = {
  data: string
  mimeType: string
  omitted: boolean
  bytes: number | null
  entryId: string
  blockIndex: number | null
}

type BridgeTool = {
  id: string
  name: string
  command: string
  detail: string
  output: string
  status: "running" | "completed" | "failed" | "denied" | "cancelled"
  errorText: string
  images: BridgeImage[]
}

type BridgeSegment =
  | { kind: "text"; text: string }
  | { kind: "tools"; tools: BridgeTool[] }

type BridgeAssistant = {
  key: string
  text: string
  isRunning: boolean
  durationMs: number | null
  segments: BridgeSegment[]
}

type BridgeTurn = {
  id: string
  user: { key: string; text: string; failed: string | null; status: string | null; images: BridgeImage[] } | null
  assistant: BridgeAssistant | null
}

type BridgeRoom = {
  id: string
  title: string
  subtitle: string
  online: boolean
  busy: boolean
  deviceId: string
  enc: boolean | null
  encReason: string | null
}

type BridgeDevice = {
  id: string
  name: string
  platform: string
  online: boolean
  paired: boolean
  bridgeOnline: boolean
  latencyMs: number | null
  projects: string[]
  roomOnly: boolean
}

type BridgeSession = {
  id: string
  deviceId: string
  deviceName: string
  devicePlatform: string
  title: string
  cwd: string
  firstMessage: string
  online: boolean
  busy: boolean
  openable: boolean
  messageCount: number
  updatedAt: number
  enc: boolean | null
  encReason: string | null
  current: boolean
}

type BridgeInboxRow = {
  key: string
  kind: string
  subkind: string
  title: string
  detail: string
  timeLabel: string
  roomId: string
  deviceId: string
  at: number
  dismissible: boolean
  confirmDialogId: string
}

type BridgeInboxSection = {
  kind: string
  label: string
  rows: BridgeInboxRow[]
}

type BridgeSchedule = {
  id: string
  roomId: string
  roomTitle: string
  displayText: string
  hasText: boolean
  status: string
  state: string
  segment: string
  kind: string
  nextAt: number
  expireAt: number
  at: number | null
  intervalMs: number | null
  maxFires: number | null
  firedCount: number
  lastError: string
  deliveryUnknown: boolean
  dispatching: boolean
  cancelLabel: string
  cancelable: boolean
}

type BridgeUsage = {
  tokensTotal: number | null
  tokensInput: number | null
  tokensOutput: number | null
  cacheRead: number | null
  cacheWrite: number | null
  contextTokens: number | null
  contextWindow: number | null
  contextPercent: number | null
  cacheHitPercent: number | null
}

type BridgeModelMeta = {
  provider: string
  modelId: string
  name: string
}

type BridgeHistory = {
  status: string
  error: string
  truncated: boolean
  historyIncomplete: boolean
}

type BridgeQueueItem = {
  id: string
  source: string
  sourceLabel: string
  segment: string
  segmentLabel: string
  text: string
  status: string
  statusLabel: string
  at: number
  cid: string
  truncated: boolean
  textHash: string
  error: string
}

type BridgeOutboxItem = {
  cid: string
  text: string
  status: string
  at: number | null
  handedAt: number | null
  error: string
  unknown: boolean
}

type BridgeHostQueueItem = {
  segment: string
  text: string
}

type BridgeQueue = {
  remote: BridgeQueueItem[]
  outbox: BridgeOutboxItem[]
  outboxTitle: string
  host: BridgeHostQueueItem[]
  summary: string
  count: number
  reconnecting: boolean
}

type BridgeTaskItem = {
  id: string
  content: string
  status: string
  activeForm: string
}

type BridgeSubagent = {
  id: string
  name: string
  task: string
  status: string
  startedAt: number | null
  currentActivity: string
}

type BridgeDialog = {
  dialogId: string
  kind: string
  title: string
  options: string[]
  optionsTotal: number | null
  minSelect: number
  maxSelect: number
  message: string
  placeholder: string
  prefill: string
  timeout: number | null
  startedAt: number
  answerable: boolean
  sealedBlocked: string | null
  isApproval: boolean
  approvalQuestion: string
  approvalCommand: string
}

type BridgeState = {
  authed: boolean
  status: string
  authError: string
  trying: boolean
  everConnected: boolean
  online: boolean
  busy: boolean
  roomDown: boolean
  roomId: string
  serverName: string
  model: string
  thinkingLevel: string
  rooms: BridgeRoom[]
  sessions: BridgeSession[]
  devices: BridgeDevice[]
  selectedDeviceId: string
  currentTitle: string
  currentCwd: string
  currentDeviceId: string
  currentDeviceName: string
  currentDevicePlatform: string
  currentEnc: boolean | null
  currentEncReason: string | null
  inbox: BridgeInboxSection[]
  schedules: BridgeSchedule[]
  usage: BridgeUsage
  modelMeta: BridgeModelMeta | null
  history: BridgeHistory
  canManageDevices: boolean
  pendingImageCount: number
  pendingFiles: { path: string; label: string }[]
  sendMode: string
  serverCaps: string[]
  draft: string
  queue: BridgeQueue
  tasks: BridgeTaskItem[]
  taskProgress: { total: number; completed: number } | null
  taskListUnavailable: boolean
  subagents: BridgeSubagent[]
  turns: BridgeTurn[]
  dialogs: BridgeDialog[]
  activeDialogId: string
  roomCryptoStatus: string
  decryptFailureCount: number
  notice: string
  uiPrompt: { kind: string; title: string; startedAt: number } | null
  viewerIdentity: {
    available: boolean
    hasIdentity: boolean
    registered: boolean
    hasAck: boolean
    admin: boolean
    lastError: string
    viewerId: string
    keyFp: string
    ackFp: string
    accountId: string
    backedUp: boolean
    backedUpAt: number | null
    keyMismatch: string[]
  }
}

type Command =
  | { type: "connect"; url?: string; token?: string }
  | { type: "selectRoom"; roomId?: string }
  | { type: "setDraft"; text?: string }
  | { type: "send"; text?: string }
  | { type: "abort" }
  | { type: "reconnect" }
  | { type: "loadEarlier" }
  | { type: "refreshSessions" }
  | { type: "dialogAnswer"; dialogId?: string; answer?: Record<string, unknown> }
  | { type: "logout" }
  | { type: "enableIdentity"; adminToken?: string }
  | { type: "retryIdentity" }
  | { type: "rpc"; id?: string; method?: string; args?: Record<string, unknown> }

type PiNativeWindow = Window & {
  webkit?: { messageHandlers?: { piEngine?: { postMessage: (message: unknown) => void } } }
  __piNative?: { command: (command: Command) => void }
}

function post(message: unknown) {
  try {
    const w = window as PiNativeWindow
    w.webkit?.messageHandlers?.piEngine?.postMessage(message)
  } catch {
    /* engine host missing (preview / test) */
  }
}

function baseName(path: string): string {
  const clean = String(path || "").replace(/[\\/]+$/, "")
  const parts = clean.split(/[/\\]/).filter(Boolean)
  return parts[parts.length - 1] || clean
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return !!value && typeof value === "object" && !Array.isArray(value)
}

function stringField(input: Record<string, unknown>, key: string): string {
  const value = input[key]
  return typeof value === "string" ? value : ""
}

function toolStatus(block: PiToolBlock): BridgeTool["status"] {
  const display = toolDisplayState(block as Extract<Block, { kind: "tool" }>)
  if (display === "succeeded") return "completed"
  if (display === "failed") return block.outcome === "denied" ? "denied" : "failed"
  if (display === "denied") return "denied"
  if (display === "cancelled") return "cancelled"
  return "running"
}

function bridgeImages(list: unknown): BridgeImage[] {
  if (!Array.isArray(list)) return []
  const out: BridgeImage[] = []
  for (const item of list) {
    if (!isRecord(item)) continue
    if (typeof item.mimeType !== "string" || !item.mimeType) continue
    const data = typeof item.data === "string" ? item.data : ""
    const omitted = item.omitted === true
    if (!data && !omitted) continue
    const entryId = typeof item.entryId === "string" ? item.entryId : ""
    const blockIndex = typeof item.blockIndex === "number" && Number.isInteger(item.blockIndex) && item.blockIndex >= 0 ? item.blockIndex : null
    const bytes = typeof item.bytes === "number" && Number.isFinite(item.bytes) && item.bytes >= 0 ? Math.floor(item.bytes) : null
    out.push({ data, mimeType: item.mimeType, omitted, bytes, entryId, blockIndex })
  }
  return out
}

function bridgeTool(block: PiToolBlock): BridgeTool {
  const input = isRecord(block.input) ? block.input : {}
  const name = block.name || "tool"
  const lower = name.trim().toLowerCase()
  const command = stringField(input, "command") || stringField(input, "cmd")
  const path = stringField(input, "path") || stringField(input, "file_path")
  const pattern = stringField(input, "pattern") || stringField(input, "glob") || stringField(input, "name")
  const outputText = typeof block.outputText === "string" ? block.outputText : ""
  const stderr = typeof block.stderr === "string" ? block.stderr : ""
  const output = [outputText, stderr].filter(Boolean).join("\n")

  let detail = ""
  if (lower === "read" || lower === "read_file") {
    const base = baseName(path) || baseName(command) || name
    const offset = typeof input.offset === "number" ? input.offset : undefined
    const limit = typeof input.limit === "number" ? input.limit : undefined
    if (offset != null && limit != null) detail = `${base} L${offset}-${offset + limit - 1}`
    else if (outputText) {
      const lines = outputText.replace(/\n$/, "").split("\n").length
      const start = offset ?? 1
      detail = `${base} L${start}-${start + lines - 1}`
    } else detail = base
  } else if (lower === "grep" || lower === "find" || lower === "ls" || lower === "glob") {
    detail = pattern || path || command
  } else if (lower === "edit" || lower === "write" || lower === "multi_edit") {
    detail = baseName(path) || path
  } else if (lower === "bash" || lower === "shell" || lower === "powershell") {
    detail = command
  } else {
    const first = Object.values(input).find((value) => typeof value === "string")
    detail = typeof first === "string" ? first : block.argsText || ""
  }

  return {
    id: block.id,
    name,
    command: command || path || pattern || block.argsText || detail,
    detail,
    output,
    status: toolStatus(block),
    errorText: typeof block.errorText === "string" ? block.errorText : "",
    images: bridgeImages((block as { images?: unknown }).images),
  }
}

function segmentText(segment: { item: PiAssistantItem }): string {
  return segment.item.blocks
    .filter((block): block is Extract<typeof block, { kind: "text" }> => block.kind === "text" && block.text.trim().length > 0)
    .map((block) => block.text)
    .join("\n\n")
}

function bridgeAssistant(turn: Turn, turns: Turn[], index: number, running: boolean): BridgeAssistant | null {
  const hasAssistant = turn.rest.some((item) => item.kind === "assistant")
  if (!hasAssistant) return null
  const isRunning = running && runningTurnOf(turns, true) === index
  const segments: BridgeSegment[] = []
  for (const segment of turnProcessSegments(turn, isRunning)) {
    if (segment.kind === "text") {
      const text = segmentText(segment)
      if (text.trim()) segments.push({ kind: "text", text })
    } else {
      segments.push({ kind: "tools", tools: segment.tools.map((tool) => bridgeTool(tool)) })
    }
  }

  let text = ""
  let durationMs: number | null = null
  if (isRunning) {
    text = ""
  } else {
    const final = finalReportItemOf(turn)
    if (final) {
      text = final.blocks
        .filter((block): block is Extract<typeof block, { kind: "text" }> => block.kind === "text" && block.text.trim().length > 0)
        .map((block) => block.text)
        .join("\n\n")
      if (!text && typeof final.errorMessage === "string" && final.errorMessage.trim()) {
        text = final.errorMessage.trim()
      }
    }
    const ms = turnDurationOf(turns, index)
    durationMs = typeof ms === "number" && Number.isFinite(ms) ? Math.max(0, Math.round(ms)) : null
  }

  return { key: turn.rest.length ? (turn.rest[turn.rest.length - 1]?.key || "") : "", text, isRunning, durationMs, segments }
}

function buildRoom(room: (ReturnType<typeof useRelay>["rooms"])[number]): BridgeRoom {
  const cwdName = room.cwd ? (room.cwd.split(/[/\\]/).filter(Boolean).pop() || room.cwd) : ""
  const state = room.busy ? "working" : room.online ? "online" : "offline"
  return {
    id: room.id,
    title: roomTitle(room),
    subtitle: [cwdName, state].filter(Boolean).join(" · "),
    online: room.online,
    busy: room.busy,
    deviceId: typeof (room as { deviceId?: unknown }).deviceId === "string" ? String((room as { deviceId?: unknown }).deviceId) : "",
    enc: typeof room.enc === "boolean" ? room.enc : null,
    encReason: typeof room.encReason === "string" ? room.encReason : null,
  }
}

function buildSessions(relay: ReturnType<typeof useRelay>): { rows: BridgeSession[]; raw: PiDeviceListedSession[] } {
  const raw = sidebarSessionsOf(relay.devices ?? [], relay.rooms ?? [], relay.sessionsByDevice ?? {}) as PiDeviceListedSession[]
  const deviceById = new Map((relay.devices ?? []).map((device) => [device.id, device]))
  const roomById = new Map((relay.rooms ?? []).map((room) => [room.id, room]))
  const rows = raw.map((row) => {
    const device = deviceById.get(row.deviceId)
    const room = roomById.get(row.id)
    return {
      id: row.id,
      deviceId: row.deviceId,
      deviceName: device?.name || "",
      devicePlatform: device?.platform || "",
      title: row.title,
      cwd: row.cwd || room?.cwd || "",
      firstMessage: row.firstMessage || "",
      online: !!row.online,
      busy: !!row.busy,
      openable: !!row.openable,
      messageCount: typeof row.messageCount === "number" ? row.messageCount : 0,
      updatedAt: typeof row.updatedAt === "number" ? row.updatedAt : 0,
      enc: typeof row.enc === "boolean" ? row.enc : null,
      encReason: typeof row.encReason === "string" ? row.encReason : null,
      current: row.id === relay.roomId,
    }
  })
  return { rows, raw }
}

function buildInbox(relay: ReturnType<typeof useRelay>, sessions: PiDeviceListedSession[]): BridgeInboxSection[] {
  const sections = inboxViewOf({
    entries: (relay.inbox ?? []) as Parameters<typeof inboxViewOf>[0]["entries"],
    rooms: relay.rooms ?? [],
    sessions: sessions as unknown as Parameters<typeof inboxViewOf>[0]["sessions"],
    devices: relay.devices ?? [],
    now: Date.now(),
  })
  return sections.map((section) => ({
    kind: section.kind,
    label: section.label,
    rows: section.rows.map((row) => ({
      key: row.key,
      kind: row.entry.kind,
      subkind: row.entry.subkind,
      title: row.title,
      detail: row.detail,
      timeLabel: row.timeLabel,
      roomId: row.entry.roomId,
      deviceId: row.entry.deviceId || "",
      at: row.entry.at,
      dismissible: row.dismissible,
      confirmDialogId: row.confirm?.dialogId || "",
    })),
  }))
}

function buildSchedules(relay: ReturnType<typeof useRelay>, sessions: BridgeSession[]): BridgeSchedule[] {
  const now = Date.now()
  const roomById = new Map((relay.rooms ?? []).map((room) => [room.id, room]))
  const sessionById = new Map(sessions.map((row) => [row.id, row]))
  const out: BridgeSchedule[] = []
  const map = (relay.schedulesByRoom ?? {}) as Record<string, ScheduleEntry[] | undefined>
  for (const [roomId, list] of Object.entries(map)) {
    const title = roomById.get(roomId) ? roomTitle(roomById.get(roomId)!) : sessionById.get(roomId)?.title || roomId
    for (const entry of list || []) {
      const cancel = scheduleCancelAction(entry)
      out.push({
        id: entry.id,
        roomId: entry.roomId || roomId,
        roomTitle: title,
        displayText: scheduleDisplayText(entry),
        hasText: entry.hasText === true,
        status: scheduleStatusLine(entry, now),
        state: entry.state,
        segment: entry.segment,
        kind: entry.kind,
        nextAt: entry.nextAt,
        expireAt: entry.expireAt,
        at: typeof entry.at === "number" ? entry.at : null,
        intervalMs: typeof entry.intervalMs === "number" ? entry.intervalMs : null,
        maxFires: typeof entry.maxFires === "number" ? entry.maxFires : null,
        firedCount: entry.firedCount,
        lastError: entry.lastError || "",
        deliveryUnknown: entry.deliveryUnknown === true,
        dispatching: entry.dispatching === true,
        cancelLabel: cancel.text,
        cancelable: entry.state === "armed" && !(entry.kind === "once" && entry.dispatching),
      })
    }
  }
  out.sort((a, b) => a.nextAt - b.nextAt)
  return out
}

function buildQueue(relay: ReturnType<typeof useRelay>): BridgeQueue {
  const items = Array.isArray(relay.remoteQueue?.items) ? relay.remoteQueue.items : []
  const remote: BridgeQueueItem[] = items.map((item) => ({
    id: item.id,
    source: item.source,
    sourceLabel: remoteQueueSourceLabel(item.source),
    segment: item.segment,
    segmentLabel: remoteQueueSegmentLabel(item.segment),
    text: item.text,
    status: item.status,
    statusLabel: remoteQueueStatusLabel(item.status),
    at: typeof item.at === "number" ? item.at : 0,
    cid: item.cid || "",
    truncated: item.truncated === true,
    textHash: item.textHash || "",
    error: item.error || "",
  }))
  const room = (relay.rooms ?? []).find((entry) => entry.id === relay.roomId) ?? null
  const deviceId = relay.selectedDeviceId || (room && typeof (room as { deviceId?: unknown }).deviceId === "string" ? String((room as { deviceId?: string }).deviceId) : "")
  const device = (relay.devices ?? []).find((entry) => entry.id === deviceId) ?? null
  const deviceOnline = device ? !!device.online : true
  const linkOk = !!relay.authed && !!relay.browserOnline
  const sections = queueSectionsOf(items, relay.queue ?? null, relay.outbox ?? [], linkOk, deviceOnline)
  const outboxSection = sections.find((section) => section.kind === "outbox")
  const localSection = sections.find((section) => section.kind === "local")
  const outbox: BridgeOutboxItem[] = outboxSection && outboxSection.kind === "outbox"
    ? outboxSection.items.map((item) => ({
        cid: item.cid,
        text: item.text,
        status: item.status,
        at: typeof item.at === "number" ? item.at : null,
        handedAt: typeof item.handedAt === "number" ? item.handedAt : null,
        error: item.error || "",
        unknown: item.unknown === true,
      }))
    : []
  const host: BridgeHostQueueItem[] = localSection && localSection.kind === "local"
    ? localSection.items.map((item) => ({ segment: item.segment, text: item.text }))
    : []
  const armedSchedules = Object.values((relay.schedulesByRoom ?? {}) as Record<string, ScheduleEntry[] | undefined>)
    .flatMap((list) => list || [])
    .filter((entry) => entry.state === "armed").length
  const failedOutbox = outbox.filter((item) => item.status === "failed").length
  const remotePending = remote.filter((item) => item.status === "pending").length
  const pendingCount = remotePending + host.length + outbox.length + armedSchedules
  const summary = queueSummary(pendingCount, failedOutbox, armedSchedules)
  return {
    remote,
    outbox,
    outboxTitle: outboxSection && outboxSection.kind === "outbox" ? outboxSection.title : "Pending on this page",
    host,
    summary,
    count: pendingCount,
    reconnecting: linkOk && deviceOnline ? false : outbox.length > 0,
  }
}

function buildTasks(relay: ReturnType<typeof useRelay>): { tasks: BridgeTaskItem[]; progress: { total: number; completed: number } | null; unavailable: boolean } {
  const raw = Array.isArray(relay.taskList) ? relay.taskList : []
  const tasks: BridgeTaskItem[] = raw.map((item) => ({
    id: typeof item.id === "string" ? item.id : "",
    content: typeof item.content === "string" ? item.content : "",
    status: typeof item.status === "string" ? item.status : "pending",
    activeForm: typeof item.activeForm === "string" ? item.activeForm : "",
  })).filter((item) => !!item.id && !!item.content)
  const p = relay.taskProgress as { total?: unknown; completed?: unknown } | undefined
  const progress = p && typeof p.total === "number" && typeof p.completed === "number"
    ? { total: p.total, completed: p.completed }
    : null
  return { tasks, progress, unavailable: relay.taskListUnavailable === true }
}

function buildSubagents(relay: ReturnType<typeof useRelay>): BridgeSubagent[] {
  const raw = Array.isArray(relay.agentState) ? relay.agentState : []
  return raw.filter((agent) => agentIsActive(agent)).map((agent) => ({
    id: agent.id,
    name: agent.name || "subagent",
    task: agent.task || agent.description || "",
    status: agent.status,
    startedAt: typeof agent.startedAt === "number" ? agent.startedAt : null,
    currentActivity: agent.currentActivity || "",
  }))
}

function numOrNull(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? value : null
}

function buildUsage(relay: ReturnType<typeof useRelay>): BridgeUsage {
  const usage = (relay.usage ?? {}) as {
    tokens?: { input?: number; output?: number; cacheRead?: number; cacheWrite?: number; total?: number }
    contextUsage?: { tokens?: number | null; contextWindow?: number; percent?: number | null } | null
  }
  return {
    tokensTotal: numOrNull(usage.tokens?.total),
    tokensInput: numOrNull(usage.tokens?.input),
    tokensOutput: numOrNull(usage.tokens?.output),
    cacheRead: numOrNull(usage.tokens?.cacheRead),
    cacheWrite: numOrNull(usage.tokens?.cacheWrite),
    contextTokens: numOrNull(usage.contextUsage?.tokens),
    contextWindow: numOrNull(usage.contextUsage?.contextWindow),
    contextPercent: numOrNull(usage.contextUsage?.percent),
    cacheHitPercent: cacheHitOf(usage.tokens ?? null),
  }
}

function buildState(relay: ReturnType<typeof useRelay>): BridgeState {
  const rawItems = piItemsOf((relay.transcript?.items ?? []) as Parameters<typeof piItemsOf>[0]) as unknown as PiItem[]
  const turns = splitTurns(rawItems) as unknown as Turn[]
  const busy = !!relay.busy
  const activeTurn = busy ? runningTurnOf(turns, true) : -1
  const sessionData = buildSessions(relay)
  const roomById = new Map((relay.rooms ?? []).map((room) => [room.id, room]))
  const deviceById = new Map((relay.devices ?? []).map((device) => [device.id, device]))
  const currentRoom = relay.roomId ? roomById.get(relay.roomId) ?? null : null
  const currentRow = relay.roomId ? sessionData.rows.find((row) => row.id === relay.roomId) ?? null : null
  const currentDeviceId = currentRow?.deviceId || (typeof (currentRoom as { deviceId?: unknown } | null)?.deviceId === "string" ? String((currentRoom as { deviceId?: string }).deviceId) : "")
  const currentDevice = currentDeviceId ? deviceById.get(currentDeviceId) ?? null : null
  const historyRaw = relay.history && typeof relay.history === "object" ? relay.history : null
  const history = historyRaw && historyRaw.room === relay.roomId
    ? { status: historyRaw.status || "done", error: historyRaw.error || "", truncated: historyRaw.truncated === true, historyIncomplete: historyRaw.historyIncomplete === true }
    : { status: "done", error: "", truncated: false, historyIncomplete: false }
  const taskState = buildTasks(relay)
  const modelMetaRaw = relay.modelMeta && typeof relay.modelMeta === "object" ? relay.modelMeta as { provider?: unknown; modelId?: unknown; name?: unknown } : null
  const modelMeta = modelMetaRaw
    ? { provider: typeof modelMetaRaw.provider === "string" ? modelMetaRaw.provider : "", modelId: typeof modelMetaRaw.modelId === "string" ? modelMetaRaw.modelId : "", name: typeof modelMetaRaw.name === "string" ? modelMetaRaw.name : "" }
    : null

  const bridgeTurns: BridgeTurn[] = turns.map((turn, index) => {
    const user = turn.user
      ? {
          key: turn.user.key || "",
          text: turn.user.text,
          failed: typeof turn.user.failed === "string" && turn.user.failed ? turn.user.failed : null,
          status: typeof turn.user.status === "string" ? turn.user.status : null,
          images: bridgeImages((turn.user as { images?: unknown }).images),
        }
      : null
    const id = turn.user?.key || turn.rest[0]?.key || `turn-${index}`
    return {
      id,
      user,
      assistant: bridgeAssistant(turn, turns, index, busy && index === activeTurn),
    }
  })

  return {
    authed: !!relay.authed,
    status: relay.status || (relay.authed ? "Connected" : "Not connected"),
    authError: relay.authError || "",
    trying: !!relay.trying,
    everConnected: !!relay.everConnected,
    online: !!relay.online,
    busy,
    roomDown: !!relay.roomDown,
    roomId: relay.roomId || "",
    serverName: relay.serverName || "",
    model: typeof relay.model === "string" ? relay.model : "",
    thinkingLevel: typeof relay.thinkingLevel === "string" ? relay.thinkingLevel : "",
    rooms: (relay.rooms ?? []).map(buildRoom),
    sessions: sessionData.rows,
    devices: (relay.devices ?? []).map((device) => ({
      id: device.id,
      name: device.name || device.id,
      platform: device.platform || "",
      online: !!device.online,
      paired: !!device.paired,
      bridgeOnline: device.bridgeOnline !== false,
      latencyMs: numOrNull(device.latencyMs),
      projects: Array.isArray(device.projects) ? device.projects.filter((item): item is string => typeof item === "string") : [],
      roomOnly: device.roomOnly === true,
    })),
    selectedDeviceId: relay.selectedDeviceId || "",
    currentTitle: (currentRoom ? roomTitle(currentRoom) : currentRow?.title || ""),
    currentCwd: currentRoom?.cwd || currentRow?.cwd || "",
    currentDeviceId,
    currentDeviceName: currentDevice?.name || currentRow?.deviceName || "",
    currentDevicePlatform: currentDevice?.platform || currentRow?.devicePlatform || "",
    currentEnc: typeof currentRoom?.enc === "boolean" ? currentRoom.enc : typeof currentRow?.enc === "boolean" ? currentRow.enc : null,
    currentEncReason: typeof currentRoom?.encReason === "string" ? currentRoom.encReason : typeof currentRow?.encReason === "string" ? currentRow.encReason : null,
    inbox: buildInbox(relay, sessionData.raw),
    schedules: buildSchedules(relay, sessionData.rows),
    usage: buildUsage(relay),
    modelMeta,
    history,
    canManageDevices: relay.canManageDevices === true,
    pendingImageCount: Array.isArray(relay.pendingImages) ? relay.pendingImages.length : 0,
    pendingFiles: (Array.isArray(relay.pendingFiles) ? relay.pendingFiles : [])
      .filter((file) => file && typeof file.path === "string" && file.path)
      .map((file) => ({ path: file.path, label: typeof file.label === "string" && file.label ? file.label : mentionLabel(file.path) })),
    sendMode: typeof relay.sendMode === "string" ? relay.sendMode : "steer",
    serverCaps: Array.isArray(relay.serverCaps) ? relay.serverCaps.filter((item): item is string => typeof item === "string") : [],
    draft: typeof relay.draft === "string" ? relay.draft : "",
    queue: buildQueue(relay),
    tasks: taskState.tasks,
    taskProgress: taskState.progress,
    taskListUnavailable: taskState.unavailable,
    subagents: buildSubagents(relay),
    turns: bridgeTurns,
    dialogs: bridgeDialogs(relay),
    activeDialogId: bridgeDialogs(relay).find((dialog) => dialog.answerable)?.dialogId || bridgeDialogs(relay)[0]?.dialogId || "",
    roomCryptoStatus: relay.roomCryptoStatus || "",
    decryptFailureCount: relay.decryptFailureCount || 0,
    notice: typeof relay.notice?.text === "string" ? relay.notice.text : "",
    uiPrompt: relay.uiPrompt
      ? { kind: relay.uiPrompt.kind || "", title: relay.uiPrompt.title || "", startedAt: typeof relay.uiPrompt.startedAt === "number" ? relay.uiPrompt.startedAt : Date.now() }
      : null,
    viewerIdentity: {
      available: !!relay.viewerIdentity?.available,
      hasIdentity: !!relay.viewerIdentity?.hasIdentity,
      registered: !!relay.viewerIdentity?.registered,
      hasAck: !!relay.viewerIdentity?.hasAck,
      admin: !!relay.viewerIdentity?.admin,
      lastError: relay.viewerIdentity?.lastError || "",
      viewerId: relay.viewerIdentity?.viewerId || "",
      keyFp: relay.viewerIdentity?.keyFp || "",
      ackFp: relay.viewerIdentity?.ackFp || "",
      accountId: relay.viewerIdentity?.accountId || "",
      backedUp: !!relay.viewerIdentity?.backedUp,
      backedUpAt: typeof relay.viewerIdentity?.backedUpAt === "number" ? relay.viewerIdentity.backedUpAt : null,
      keyMismatch: Array.isArray(relay.viewerIdentity?.keyMismatch)
        ? relay.viewerIdentity.keyMismatch.filter((item): item is string => typeof item === "string")
        : [],
    },
  }
}

function errorText(error: unknown): string {
  if (error && typeof error === "object" && "message" in error && typeof (error as { message?: unknown }).message === "string") {
    return (error as { message: string }).message
  }
  return error instanceof Error ? error.message : String(error)
}

function bridgeDialogs(relay: ReturnType<typeof useRelay>): BridgeDialog[] {
  return (relay.dialogs ?? []).map((dialog) => {
    const approval = dialogIsApproval(dialog)
    const parts = approval ? approvalPartsOf(dialog) : null
    return {
      dialogId: dialog.dialogId,
      kind: dialog.kind,
      title: dialog.title || "",
      options: Array.isArray(dialog.options) ? dialog.options.filter((item): item is string => typeof item === "string") : [],
      optionsTotal: typeof dialog.optionsTotal === "number" ? dialog.optionsTotal : null,
      minSelect: typeof dialog.minSelect === "number" ? dialog.minSelect : 1,
      maxSelect: typeof dialog.maxSelect === "number" ? dialog.maxSelect : (dialog.options?.length ?? 1),
      message: dialog.message || "",
      placeholder: dialog.placeholder || "",
      prefill: dialog.prefill || "",
      timeout: typeof dialog.timeout === "number" && dialog.timeout > 0 ? dialog.timeout : null,
      startedAt: typeof dialog.startedAt === "number" ? dialog.startedAt : Date.now(),
      answerable: dialog.answerable === true,
      sealedBlocked: dialog.sealedBlocked || null,
      isApproval: approval,
      approvalQuestion: parts?.question || "",
      approvalCommand: parts?.command || "",
    }
  })
}

type SlashRowResult = {
  handled: boolean
  clearDraft?: boolean
  fillDraft?: string
  action?: string
  dialog?: string
  notice?: string
  level?: "warn" | "bad" | "info"
  copyText?: string
}

let slashResourceCache: { key: string; resources: ResourceCommand[] } = { key: "", resources: [] }

function slashCacheKey(relay: ReturnType<typeof useRelay>): string {
  const nonce = (relay as unknown as { selectionNonce?: unknown }).selectionNonce
  return `${relay.roomId || ""}|${typeof nonce === "string" ? nonce : ""}`
}

async function loadSlashResources(relay: ReturnType<typeof useRelay>, force = false): Promise<ResourceCommand[]> {
  const key = slashCacheKey(relay)
  if (!force && slashResourceCache.key === key) return slashResourceCache.resources
  if (!relay.authed || !relay.online || !relay.roomId) {
    slashResourceCache = { key, resources: [] }
    return []
  }
  try {
    const data = await relay.runCommand("get_commands")
    const resources = parseResourceCommands(data)
    slashResourceCache = { key, resources }
    return resources
  } catch {
    slashResourceCache = { key, resources: [] }
    return []
  }
}

function builtinSlashRows() {
  return slashBuiltinRows(SLASH_BUILTINS_COPY).map((row) => ({ key: row.key, name: row.name, desc: row.desc }))
}

function resourceSlashRows(resources: ResourceCommand[]) {
  return resources.map((command) => ({
    key: `resource:${command.name}`,
    name: `/${command.name}`,
    desc: `${command.executable ? "Execute" : "Not executable"} · ${resourceSourceLabel(command.source)}${command.description ? ` · ${command.description}` : ""}`,
  }))
}

function slashGroupsFor(resources: ResourceCommand[], query: string) {
  const groups = [
    { title: "Built-in", rows: builtinSlashRows() },
    { title: "Local resources", rows: resourceSlashRows(resources) },
  ]
  return slashMenuGroups(groups, query)
}

async function execResourceSlash(relay: ReturnType<typeof useRelay>, command: ResourceCommand, arg: string | null): Promise<SlashRowResult> {
  if (!command.executable) {
    return { handled: true, clearDraft: false, notice: `/${command.name} cannot be run from the web`, level: "warn" }
  }
  const text = resourceCommandText(command.name, arg)
  if (!text) return { handled: true, clearDraft: false }
  await relay.runCommand("prompt", resourceExecArgs(text, { busy: relay.busy, followUp: false }))
  relay.setDraft("")
  return { handled: true, clearDraft: true, notice: `Executed /${command.name}` }
}

const BUILTIN_DIALOG_OF: Record<string, string> = {
  session: "session",
  settings: "settings",
  system: "system",
  fork: "fork",
  clone: "clone",
  tree: "tree",
  stats: "usage",
  usage: "usage",
  tools: "tools",
  compact: "compact",
}

async function runSlashRowByKey(relay: ReturnType<typeof useRelay>, key: string, resources: ResourceCommand[]): Promise<SlashRowResult> {
  if (key.startsWith("resource:")) {
    const command = matchResourceCommand(resources, key.slice("resource:".length))
    if (!command) throw new Error("Command is no longer available")
    return execResourceSlash(relay, command, null)
  }
  const row = builtinSlashRows().find((item) => item.key === key)
  if (!row) throw new Error("Unknown command")
  switch (key) {
    case "name":
    case "follow": {
      const filled = `${row.name} `
      relay.setDraft(filled)
      return { handled: true, clearDraft: false, fillDraft: filled }
    }
    case "model":
    case "thinking":
      relay.setDraft("")
      return { handled: true, clearDraft: true, action: "model" }
    case "new":
      relay.setDraft("")
      return { handled: true, clearDraft: true, action: "new" }
    case "resume":
    case "commands":
      relay.setDraft("")
      return { handled: true, clearDraft: true, action: "palette" }
    case "copy": {
      let text = ""
      try {
        const data = await relay.runCommand("get_last_assistant_text")
        if (data && typeof data === "object" && "text" in data) text = String((data as { text?: unknown }).text ?? "")
      } catch {
        text = ""
      }
      relay.setDraft("")
      return { handled: true, clearDraft: true, action: "copy", copyText: text }
    }
    case "regenerate":
      relay.setDraft("")
      return { handled: true, clearDraft: true, action: "regenerate" }
    default: {
      const dialog = BUILTIN_DIALOG_OF[key]
      if (!dialog) return { handled: false }
      relay.setDraft("")
      return { handled: true, clearDraft: true, action: "dialog", dialog }
    }
  }
}

async function runSlashInput(relay: ReturnType<typeof useRelay>, rawText: string): Promise<SlashRowResult> {
  const text = rawText.trim()
  const parsed = parseSlashDetailed(text)
  if (!parsed) return { handled: false }
  relay.setDraft(text)
  const arg = (parsed.arg ?? "").trim()
  const resources = await loadSlashResources(relay)
  const rows = builtinSlashRows()
  const names = new Set(rows.map((row) => row.key))
  if (parsed.name === "name" || parsed.name === "rename") {
    if (!arg) {
      if (!relay.roomId) return { handled: true, clearDraft: false, notice: "Open a session first", level: "warn" }
      relay.setDraft("")
      return { handled: true, clearDraft: true, action: "dialog", dialog: "rename" }
    }
    await relay.runCommand("set_session_name", { name: arg })
    relay.setDraft("")
    return { handled: true, clearDraft: true, notice: "Session name changed" }
  }
  if (parsed.name === "thinking" && arg) {
    const data = await relay.runCommand("get_available_thinking_levels")
    const levels = Array.isArray((data as { levels?: unknown })?.levels)
      ? ((data as { levels: unknown[] }).levels.filter((item): item is string => typeof item === "string"))
      : Array.isArray(data)
        ? data.filter((item): item is string => typeof item === "string")
        : []
    const level = matchThinkingLevel(levels, arg)
    if (!level) throw new Error(`Unknown thinking level "${arg}". Available: ${levels.join(", ")}`)
    await relay.runCommand("set_thinking_level", { level })
    relay.setDraft("")
    return { handled: true, clearDraft: true, notice: `Thinking level set to ${level}` }
  }
  if (parsed.name === "model" && arg) {
    const data = await relay.runCommand("get_available_models", { availableOnly: true })
    const models = Array.isArray((data as { models?: unknown })?.models)
      ? (data as { models: unknown[] }).models
      : Array.isArray(data)
        ? data
        : []
    const matched = matchExactModel(models, arg)
    if (!matched) {
      relay.setDraft("")
      return { handled: true, clearDraft: true, action: "model" }
    }
    await relay.runCommand("set_model", { provider: matched.provider, modelId: matched.modelId })
    relay.setDraft("")
    return { handled: true, clearDraft: true, notice: `Model set to ${arg}` }
  }
  if (parsed.name === "follow") {
    if (!arg) return { handled: true, clearDraft: false, notice: "Usage: /follow <additional message>", level: "warn" }
    const attached = [...(relay.pendingFiles ?? [])]
    const message = expandMentionText(arg, attached)
    await relay.runCommand("follow_up", { message })
    if (attached.length) relay.dropSentPendingFiles(attached)
    relay.setDraft("")
    return { handled: true, clearDraft: true, notice: "Queued to run after this turn ends" }
  }
  if (parsed.name === "compact") {
    if (!arg) {
      relay.setDraft("")
      return { handled: true, clearDraft: true, action: "dialog", dialog: "compact" }
    }
    try {
      const data = await relay.runCommand("compact", { customInstructions: arg })
      relay.setDraft("")
      const summary = compactionResultText(compactionNumbersOf(data))
      return { handled: true, clearDraft: true, notice: summary || "Context compaction complete" }
    } catch (error) {
      relay.setDraft(text)
      throw error
    }
  }
  if (!arg && names.has(parsed.name)) {
    return runSlashRowByKey(relay, parsed.name, resources)
  }
  if (!names.has(parsed.name)) {
    const resource = matchResourceCommand(resources, parsed.raw)
    if (resource) return execResourceSlash(relay, resource, parsed.arg)
  }
  return { handled: false }
}

function bytesFromBase64(value: string): Uint8Array {
  const binary = atob(value)
  const out = new Uint8Array(binary.length)
  for (let i = 0; i < binary.length; i++) out[i] = binary.charCodeAt(i)
  return out
}

type ShellSession = {
  roomId: string
  shellId: string
  encrypted: boolean
  pending: Array<
    | { type: "shell_output"; roomId: string; shellId: string; data: string; seq?: number }
    | { type: "shell_exit"; roomId: string; shellId: string; code: number | null; signal: string | null }
  >
}

const shellSession: ShellSession = { roomId: "", shellId: "", encrypted: false, pending: [] }
let shellInputChain: Promise<void> = Promise.resolve()
const SHELL_BUFFER_LIMIT = 160_000

function shellCryptoOf(relay: ReturnType<typeof useRelay>): {
  encryptShellInput?: (roomId: string, data: string) => Promise<string | null>
  decryptShellText?: (roomId: string, ct: string) => Promise<string | null>
} {
  return relay as unknown as {
    encryptShellInput?: (roomId: string, data: string) => Promise<string | null>
    decryptShellText?: (roomId: string, ct: string) => Promise<string | null>
  }
}

function isEncryptedRoomOf(relay: ReturnType<typeof useRelay>): boolean {
  const room = (relay.rooms ?? []).find((item) => item.id === relay.roomId)
  return room?.enc === true || relay.roomCryptoStatus != null
}

function postShellEvent(ev: ShellSession["pending"][number]) {
  if (ev.type === "shell_output") {
    post({ type: "shell_event", event: { kind: "output", shellId: ev.shellId, data: ev.data, seq: typeof ev.seq === "number" ? ev.seq : null } })
  } else {
    post({ type: "shell_event", event: { kind: "exit", shellId: ev.shellId, code: ev.code, signal: ev.signal } })
  }
}

async function executeRpc(relay: ReturnType<typeof useRelay>, method: string, args: Record<string, unknown>): Promise<unknown> {
  switch (method) {
    case "loadSettings": {
      const errors: Record<string, string> = {}
      if (!relay.roomId) {
        return { models: [], thinkingOptions: [], tools: [], approval: { scope: "workspace", allowlist: [] }, errors: { room: "No active session" } }
      }
      const [modelsResult, thinkingResult, activeToolsResult, allToolsResult, policyResult] = await Promise.allSettled([
        relay.runCommand("get_available_models", { availableOnly: true }),
        relay.runCommand("get_available_thinking_levels"),
        relay.runCommand("get_active_tools"),
        relay.runCommand("get_all_tools"),
        relay.runCommand("get_approval_policy"),
      ])
      const modelsData = modelsResult.status === "fulfilled" ? modelsResult.value : null
      if (modelsResult.status === "rejected") errors.models = errorText(modelsResult.reason)
      const allRows = modelRowsOf(modelsData, { model: relay.model, modelMeta: relay.modelMeta })
      const configured = allRows.filter((row) => !row.unconfigured)
      const shownRows = configured.length ? configured : allRows.slice(0, 30)
      const models = shownRows.map((row) => ({
        key: row.key,
        provider: row.provider,
        modelId: row.modelId,
        name: row.name,
        spec: row.spec,
        current: row.current === true,
        thinkingLevels: row.thinkingLevels ?? [],
      }))
      let thinkingOptions: string[] = []
      if (thinkingResult.status === "fulfilled") {
        thinkingOptions = thinkingSegmentsOf(thinkingResult.value).map((option) => option.value)
      } else {
        errors.thinking = errorText(thinkingResult.reason)
      }
      if (!thinkingOptions.length) {
        const currentRow = allRows.find((row) => row.current)
        thinkingOptions = modelThinkingOptionsOf(currentRow?.thinkingLevels).map((option) => option.value)
      }
      if (!thinkingOptions.length) thinkingOptions = ["off", "minimal", "low", "medium", "high"]

      const activeTools = activeToolsResult.status === "fulfilled" ? activeToolsResult.value : null
      const allTools = allToolsResult.status === "fulfilled" ? allToolsResult.value : null
      if (activeToolsResult.status === "rejected") errors.tools = errorText(activeToolsResult.reason)
      if (allToolsResult.status === "rejected" && !errors.tools) errors.tools = errorText(allToolsResult.reason)
      const toolView = toolRowsOf(activeTools, allTools)
      const tools = toolView.rows.map((row) => ({
        name: row.name,
        description: row.description || "",
        enabled: toolView.enabled.includes(row.name),
      }))

      let approval = { scope: "workspace", allowlist: [] as string[] }
      if (policyResult.status === "fulfilled" && isRecord(policyResult.value)) {
        approval = {
          scope: typeof policyResult.value.scope === "string" ? policyResult.value.scope : "workspace",
          allowlist: Array.isArray(policyResult.value.allowlist)
            ? policyResult.value.allowlist.filter((item): item is string => typeof item === "string")
            : [],
        }
      } else if (policyResult.status === "rejected") {
        errors.approval = errorText(policyResult.reason)
      }
      return { models, thinkingOptions, tools, approval, errors }
    }
    case "setModel": {
      await relay.runCommand("set_model", { provider: String(args.provider || ""), modelId: String(args.modelId || "") })
      return { ok: true }
    }
    case "setThinking": {
      await relay.runCommand("set_thinking_level", { level: String(args.level || "") })
      return { ok: true }
    }
    case "setTools": {
      const tools = Array.isArray(args.tools) ? args.tools.filter((item): item is string => typeof item === "string") : []
      const result = await relay.runCommand("set_active_tools", { tools })
      return { tools: toolNamesOf(result).length ? toolNamesOf(result) : tools }
    }
    case "setApprovalPolicy": {
      const scope = String(args.scope || "workspace")
      const allowlist = Array.isArray(args.allowlist)
        ? args.allowlist.filter((item): item is string => typeof item === "string")
        : []
      const result = await relay.runCommand("set_approval_policy", { scope, allowlist })
      return result && typeof result === "object" ? result : { scope, allowlist }
    }
    case "listViewers": {
      const raw = await relay.listViewers()
      return { viewers: authorizedViewerRowsOf(raw) }
    }
    case "revokeViewer": {
      const result = await relay.revokeViewer(String(args.viewerId || ""))
      return result && typeof result === "object" ? result : {}
    }
    case "exportBackup": {
      const passphrase = String(args.passphrase || "")
      let ack: Uint8Array | null = null
      try {
        ack = await relay.exportViewerAck()
        if (!ack) throw new Error("This device has no content key yet, so a backup cannot be created.")
        const pkg = await createIdentityBackup({
          ack,
          passphrase,
          meta: {
            accountId: relay.viewerIdentity?.accountId || undefined,
            viewerId: relay.viewerIdentity?.viewerId || undefined,
          },
        })
        const json = serializeIdentityBackup(pkg)
        try {
          await viewerIdentityFacade.markBackedUp(pkg.createdAt)
        } catch {
          /* best-effort metadata only */
        }
        const day = new Date(pkg.createdAt).toISOString().slice(0, 10)
        return { json, createdAt: pkg.createdAt, ackFp: pkg.ackFp, filename: `pi-remote-identity-backup-${day}.json` }
      } finally {
        ack?.fill(0)
      }
    }
    case "importBackup": {
      const pkg = parseIdentityBackup(String(args.json || ""))
      const opened = await openIdentityBackup(pkg, String(args.passphrase || ""))
      try {
        await relay.importViewerAck(opened.ack)
        return { ackFp: opened.ackFp, accountId: opened.accountId || null }
      } finally {
        opened.ack.fill(0)
      }
    }
    case "enableIdentity": {
      await relay.enableViewerIdentity(String(args.adminToken || "").trim() || undefined)
      return { ok: true }
    }
    case "disableIdentity": {
      await relay.disableViewerIdentity()
      return { ok: true }
    }
    case "retryIdentity": {
      relay.retryViewerIdentityAuth()
      return { ok: true }
    }
    case "openSession": {
      const id = String(args.roomId || "")
      const deviceId = String(args.deviceId || "")
      if (!id) throw new Error("Missing session id")
      const data = buildSessions(relay)
      const row = data.raw.find((item) => item.id === id && (!deviceId || item.deviceId === deviceId))
      if (row) {
        openSessionRow(relay, row, () => {})
        return { ok: true }
      }
      if (deviceId && deviceId !== relay.selectedDeviceId) relay.selectDevice(deviceId)
      relay.selectRoom(id)
      return { ok: true }
    }
    case "selectDevice": {
      const deviceId = String(args.deviceId || "")
      if (!deviceId) throw new Error("Missing device id")
      relay.selectDevice(deviceId)
      return { ok: true }
    }
    case "newSession": {
      const deviceId = String(args.deviceId || relay.selectedDeviceId || "")
      const cwd = String(args.cwd || "").trim()
      if (!deviceId) throw new Error("Select a device first")
      if (!cwd) throw new Error("Select a folder first")
      if (deviceId !== relay.selectedDeviceId) relay.selectDevice(deviceId)
      const result = (await relay.createSession(cwd)) as { ok?: boolean; alreadyRunning?: boolean; roomId?: string; error?: string; launchId?: string; tmuxSession?: string } | null | undefined
      if (result?.alreadyRunning && result.roomId) relay.selectRoom(result.roomId)
      return {
        ok: result?.ok !== false,
        alreadyRunning: result?.alreadyRunning === true,
        roomId: result?.roomId || "",
        error: result?.error || "",
        launchId: result?.launchId || "",
        tmuxSession: result?.tmuxSession || "",
      }
    }
    case "renameSession": {
      const name = String(args.name || "").trim()
      if (!name) throw new Error("Enter a session name")
      const sessionId = String(args.sessionId || "")
      const deviceId = String(args.deviceId || "")
      if (sessionId && sessionId !== relay.roomId) {
        const rows = buildSessions(relay).raw
        const row = rows.find((item) => item.id === sessionId && (!deviceId || item.deviceId === deviceId))
        const path = row?.path || (typeof args.sessionPath === "string" ? args.sessionPath : "")
        if (!path) throw new Error("This session has no file path")
        if (deviceId && deviceId !== relay.selectedDeviceId) throw new Error("Open the session on this device first")
        await relay.renameSessionFile(path, name)
      } else {
        await relay.runCommand("set_session_name", { name })
      }
      return { ok: true }
    }
    case "cloneSession": {
      await relay.runCommand("clone")
      return { ok: true }
    }
    case "compactSession": {
      const customInstructions = String(args.customInstructions || "").trim()
      const data = await relay.runCommand("compact", customInstructions ? { customInstructions } : {})
      const numbers = compactionNumbersOf(data)
      return {
        text: compactionResultText(numbers),
        tokensBefore: numbers?.tokensBefore ?? null,
        estimatedTokensAfter: numbers?.estimatedTokensAfter ?? null,
      }
    }
    case "regenerate": {
      await relay.runCommand("regenerate")
      return { ok: true }
    }
    case "getForkMessages": {
      const data = await relay.runCommand("get_fork_messages")
      return { messages: forkMessagesOf(data) }
    }
    case "forkMessage": {
      const entryId = String(args.entryId || "")
      if (!entryId) throw new Error("Select a message first")
      const data = await relay.runCommand("fork", { entryId, position: "before" })
      const text = data && typeof data === "object" && typeof (data as { text?: unknown }).text === "string" ? String((data as { text: string }).text) : ""
      return { ok: true, text }
    }
    case "forkReply": {
      const key = String(args.key || "")
      if (!key) throw new Error("Could not locate this turn in the session tree")
      const rawItems = piItemsOf((relay.transcript?.items ?? []) as Parameters<typeof piItemsOf>[0]) as unknown as PiItem[]
      const target = forkTurnOf(rawItems as never, key)
      if (!target) throw new Error("Could not locate this turn in the session tree")
      if (target.isLatest) {
        await relay.runCommand("clone")
      } else {
        const tree = await relay.runCommand("get_tree")
        const entryId = forkEntryIdForTurn(tree as never, target)
        if (!entryId) throw new Error("Could not locate this turn in the session tree")
        await relay.runCommand("fork", { entryId, position: "at" })
      }
      return { ok: true }
    }
    case "retryUser": {
      if (!relay.retryReady) throw new Error("The session is not ready to retry yet")
      const text = String(args.text || "")
      const key = String(args.key || "")
      if (!key) throw new Error("This message cannot be retried")
      await relay.sendText(text, key)
      return { ok: true }
    }
    case "dismissInbox": {
      relay.dismissInbox(String(args.key || ""), Number(args.at || 0))
      return { ok: true }
    }
    case "openInboxRow": {
      const key = String(args.key || "")
      const entries = (relay.inbox ?? []) as Parameters<typeof openInboxEntry>[1][]
      const entry = entries.find((item) => item.key === key)
      if (!entry) throw new Error("This inbox entry is no longer available")
      openInboxEntry({
        selectedDeviceId: relay.selectedDeviceId ?? null,
        roomId: relay.roomId || "",
        selectDevice: (id) => relay.selectDevice(id),
        selectRoom: (id) => relay.selectRoom(id),
      }, entry)
      if (entry.subkind === "turn") {
        const at = entry.at
        window.setTimeout(() => {
          relay.dismissInbox(key, at, entry.roomId)
        }, 700)
      }
      return { ok: true }
    }
    case "answerDialogTo": {
      const roomId = String(args.roomId || relay.roomId || "")
      const dialogId = String(args.dialogId || "")
      const answer: Record<string, unknown> = { action: String(args.action || "") }
      if (args.value !== undefined) answer.value = args.value
      if (Array.isArray(args.values)) answer.values = args.values.filter((item): item is string => typeof item === "string")
      if (typeof args.note === "string" && args.note) answer.note = args.note
      const result = await relay.sendDialogAnswerTo(roomId, dialogId, answer as never)
      if (result === "error") throw new Error("Failed to send answer. Please try again")
      if (result === "gone") throw new Error("This prompt was already handled or closed")
      return { ok: true }
    }
    case "cancelSchedule": {
      await relay.cancelSchedule(String(args.scheduleId || ""))
      return { ok: true }
    }
    case "createSchedule": {
      const text = String(args.text || "").trim()
      if (!text) throw new Error("Enter the content to schedule first")
      const kind = args.kind === "every" ? "every" : "once"
      const segment = args.segment === "follow_up" ? "follow_up" : "steer"
      const input: ScheduleCreateInput = { text, segment, kind, creationKey: newCid() }
      if (kind === "once") {
        const at = Number(args.at || 0)
        if (!Number.isFinite(at) || at <= Date.now()) throw new Error("Select a time in the future")
        input.at = at
      } else {
        const minutes = Number(args.minutes || 0)
        if (!Number.isFinite(minutes) || minutes < 1) throw new Error("Interval must be at least 1 minute")
        input.intervalMs = Math.round(minutes * 60000)
      }
      const maxFires = Number(args.maxFires || 0)
      if (Number.isFinite(maxFires) && maxFires > 0) input.maxFires = Math.round(maxFires)
      const expireHours = Number(args.expireHours || 0)
      if (Number.isFinite(expireHours) && expireHours > 0) input.expireAt = Date.now() + expireHours * 3600000
      const entry = await relay.createSchedule(input)
      return { ok: true, id: entry?.id || "" }
    }
    case "fetchScheduleText": {
      const text = await relay.fetchScheduleText(String(args.id || ""))
      if (text == null) throw new Error("Could not load the message. Select it to retry.")
      return { text }
    }
    case "search": {
      const query = String(args.query || "").trim()
      const data = buildSessions(relay)
      const titles = searchSessions(data.rows, query).map((row) => ({
        id: row.id,
        deviceId: row.deviceId,
        deviceName: row.deviceName,
        devicePlatform: row.devicePlatform,
        title: row.title,
        cwd: row.cwd,
        firstMessage: row.firstMessage,
        online: row.online,
        busy: row.busy,
        openable: row.openable,
        messageCount: row.messageCount,
        updatedAt: row.updatedAt,
        enc: row.enc,
        encReason: row.encReason,
        current: row.current,
      }))
      let body = { results: [] as { session: string; id: string; title: string; cwd: string; matchCount: number; snippets: string[] }[], error: "", truncatedText: "", partialText: "" }
      if (query.length >= BODY_SEARCH_QUERY_MIN) {
        try {
          const raw = await relay.searchSessionBodies(query)
          const page = bodySearchPageOf(raw)
          if (!page) {
            body.error = "Incorrect response format"
          } else {
            body.results = page.results.map((hit) => ({
              session: hit.session,
              id: hit.id,
              title: hit.title,
              cwd: hit.cwd,
              matchCount: hit.matchCount,
              snippets: hit.snippets.map((item) => item.text),
            }))
            body.truncatedText = page.truncated ? bodySearchTruncatedText(page) : ""
            body.partialText = bodySearchPartialText(page) || ""
          }
        } catch (error) {
          body.error = bodySearchErrorText(errorCode(error), errorText(error))
        }
      }
      return { query, titles, body }
    }
    case "openSearchHit": {
      const id = String(args.id || "")
      const sessionPath = String(args.session || "")
      const title = String(args.title || "")
      const cwd = String(args.cwd || "")
      const deviceId = String(args.deviceId || relay.selectedDeviceId || "")
      const data = buildSessions(relay)
      const norm = (value: string) => value.replace(/\\/g, "/")
      const known = data.raw.find((row) => row.id === id || (!!row.path && norm(row.path) === norm(sessionPath)))
      if (known) {
        openSessionRow(relay, known, () => {})
        return { ok: true }
      }
      const online = (relay.rooms ?? []).some((room) => room.id === id && room.online)
      const synthetic: PiDeviceListedSession = {
        id: id || sessionPath,
        title: title || id || sessionPath,
        path: sessionPath,
        cwd,
        online,
        busy: false,
        viewers: 0,
        messageCount: 0,
        updatedAt: Date.now(),
        openable: online,
        deviceId,
      }
      openSessionRow(relay, synthetic, () => {})
      return { ok: true }
    }
    case "loadUsage": {
      const deviceId = String(args.deviceId || relay.selectedDeviceId || "")
      if (!deviceId) return { available: false, reason: "no_data", stale: false, snapshot: null }
      const frame = (await relay.getUsage(deviceId, { force: args.force === true })) as {
        type?: string
        available?: boolean
        reason?: string
        stale?: boolean
        receivedAt?: number
        snapshot?: {
          generatedAt?: number
          timezone?: { id?: string; offsetMinutes?: number }
          range?: unknown
          summary?: unknown
          coverage?: unknown
          days?: unknown[]
          deviceId?: string
        }
      } | null
      if (!frame || frame.type !== "usage_snapshot" || typeof frame.available !== "boolean") {
        throw new Error("Incorrect response format (usage_snapshot frame is incomplete)")
      }
      if (!frame.available || !frame.snapshot) {
        return { available: false, reason: frame.reason || "no_data", stale: frame.stale === true, snapshot: null }
      }
      const days = Array.isArray(frame.snapshot.days) ? frame.snapshot.days.slice(-60) : []
      return {
        available: true,
        reason: "",
        stale: frame.stale === true,
        receivedAt: typeof frame.receivedAt === "number" ? frame.receivedAt : null,
        snapshot: {
          generatedAt: typeof frame.snapshot.generatedAt === "number" ? frame.snapshot.generatedAt : null,
          timezone: frame.snapshot.timezone || null,
          range: frame.snapshot.range || null,
          summary: frame.snapshot.summary || null,
          coverage: frame.snapshot.coverage || null,
          days,
        },
      }
    }
    case "loadSessionInfo": {
      let branch: string | null = null
      if (relay.roomId && relay.authed && relay.online) {
        try {
          const reply = await relay.runCommand("get_git_branch")
          branch = gitBranchText(gitBranchOf(reply))
        } catch {
          branch = null
        }
      }
      const meta = relay.modelMeta && typeof relay.modelMeta === "object" ? relay.modelMeta as { name?: string; modelId?: string } : null
      return {
        branch,
        modelLine: sessionModelLine(meta, relay.model, relay.thinkingLevel),
      }
    }
    case "addImages": {
      const incoming = Array.isArray(args.images)
        ? args.images.flatMap((item) => {
            if (!item || typeof item !== "object") return []
            const rec = item as Record<string, unknown>
            const data = typeof rec.data === "string" ? rec.data : ""
            const mimeType = typeof rec.mimeType === "string" ? rec.mimeType : "image/jpeg"
            return data ? [{ data, mimeType }] : []
          })
        : []
      if (!incoming.length) throw new Error("No image selected")
      const accepted = relay.addPendingImages(incoming)
      if (!accepted) throw new Error("The image could not be attached (too large or unsupported)")
      return { accepted }
    }
    case "removeImage": {
      const index = Number(args.index)
      if (Number.isInteger(index)) relay.removePendingImage(index)
      return { ok: true }
    }
    case "clearImages": {
      relay.clearPendingImages()
      return { ok: true }
    }
    case "mentionCandidates": {
      const rawItems = piItemsOf((relay.transcript?.items ?? []) as Parameters<typeof piItemsOf>[0]) as unknown as PiItem[]
      const rooms = Array.isArray(relay.rooms) ? relay.rooms : []
      const currentRoom = rooms.find((room) => room.id === relay.roomId)
      const lazy = relay.lazySession && relay.lazySession.id === relay.roomId ? relay.lazySession : null
      const cwd = currentRoom?.cwd ?? lazy?.cwd ?? ""
      const deviceId = currentRoom?.deviceId ?? lazy?.deviceId ?? ""
      const platform = Array.isArray(relay.devices) ? relay.devices.find((device) => device.id === deviceId)?.platform ?? null : null
      const merged = mergeMentionCandidates(collectTranscriptFiles(rawItems), viewedMentionFiles(relay.roomId))
      const paths = mentionPathsIn(merged.map((file) => file.path), cwd, platform)
      const files = paths.map((path) => ({ path, label: mentionLabel(path) }))
      const query = typeof args.query === "string" ? args.query : ""
      const filtered = query ? filterMentionFiles(files, query) : files
      return { files: filtered }
    }
    case "addPendingFiles": {
      const raw = Array.isArray(args.files) ? args.files : []
      const incoming = raw.flatMap((item) => {
        const path = typeof item === "string" ? item.trim() : item && typeof item === "object" && typeof (item as { path?: unknown }).path === "string" ? String((item as { path?: unknown }).path).trim() : ""
        return path ? [{ path, label: mentionLabel(path) }] : []
      })
      if (!incoming.length) throw new Error("No file reference selected")
      const current = Array.isArray(relay.pendingFiles) ? relay.pendingFiles : []
      if (current.length >= MAX_PENDING_FILES) throw new Error(`At most ${MAX_PENDING_FILES} file references can be attached`)
      const accepted = relay.addPendingFiles(incoming)
      if (!accepted) throw new Error("The file reference is already attached or the limit was reached")
      return { accepted }
    }
    case "removePendingFile": {
      const path = typeof args.path === "string" ? args.path.trim() : ""
      if (path) relay.removePendingFile(path)
      return { ok: true }
    }
    case "clearPendingFiles": {
      relay.clearPendingFiles()
      return { ok: true }
    }
    case "readChanges": {
      const rawItems = piItemsOf((relay.transcript?.items ?? []) as Parameters<typeof piItemsOf>[0]) as unknown as PiItem[]
      const view = changesViewOf(rawItems)
      if (!view) return { view: null }
      return {
        view: {
          added: view.added,
          removed: view.removed,
          truncated: view.truncated,
          files: view.files.map((file) => ({
            path: file.path,
            added: file.added,
            removed: file.removed,
            isNew: file.isNew,
            edits: file.edits,
            truncated: file.truncated === true,
            rows: file.rows.map((row) => {
              if (row.kind === "fold") {
                return { kind: "fold", n: null, text: "", count: row.count, label: row.label, variant: row.variant ?? "" }
              }
              return { kind: row.kind, n: row.n, text: row.text, count: null, label: "", variant: "" }
            }),
          })),
        },
      }
    }
    case "getImage": {
      const entryId = String(args.entryId || "").trim()
      const blockIndex = Number(args.blockIndex)
      if (!entryId) throw new Error("Missing image locator (entryId)")
      if (!Number.isInteger(blockIndex) || blockIndex < 0) throw new Error("Invalid image position (blockIndex)")
      const payload = await relay.getImage(entryId, blockIndex)
      const record = isRecord(payload) ? payload : {}
      const mimeType = typeof record.mimeType === "string" ? record.mimeType : ""
      const data = typeof record.data === "string" ? record.data : ""
      const bytes = typeof record.bytes === "number" && Number.isFinite(record.bytes) ? Math.floor(record.bytes) : null
      if (record.compressed === true) {
        return { ok: false, error: "The original image exceeds the web client's single-frame limit and can't be loaded; view it locally", compressed: true, bytes }
      }
      if (record.omitted === true) {
        return { ok: false, error: "The original image wasn't included in the response; view it locally", bytes }
      }
      if (!mimeType || !data) {
        return { ok: false, error: "The original image data is empty or in an invalid format", bytes }
      }
      return { ok: true, data, mimeType, bytes }
    }
    case "insertTextFile": {
      const name = String(args.name || "").trim() || "file.txt"
      const encoded = typeof args.dataBase64 === "string" ? args.dataBase64 : ""
      const bytes = bytesFromBase64(encoded)
      if (bytes.length > TEXT_FILE_MAX_BYTES) throw new Error(`${name} exceeds 64 KB and wasn’t inserted`)
      const decoded = decodeTextFile(bytes)
      if (!decoded.ok) throw new Error(decoded.reason)
      const inserted = insertFileBlock(relay.draft || "", name, decoded.text)
      if (!inserted.ok) throw new Error(inserted.reason)
      relay.setDraft(inserted.text)
      return { ok: true, truncated: inserted.truncated, omittedChars: inserted.omittedChars }
    }
    case "slashCandidates": {
      const query = typeof args.query === "string" ? args.query : ""
      const resources = await loadSlashResources(relay, args.refresh === true)
      return { groups: slashGroupsFor(resources, query) }
    }
    case "runSlashRow": {
      const key = String(args.key || "")
      if (typeof args.draft === "string") relay.setDraft(args.draft)
      const resources = await loadSlashResources(relay)
      return runSlashRowByKey(relay, key, resources)
    }
    case "runSlash": {
      const text = typeof args.text === "string" ? args.text : ""
      return runSlashInput(relay, text)
    }
    case "readHostInfo": {
      const kind = String(args.kind || "")
      if (kind === "systemPrompt") {
        const data = await relay.runCommand("get_system_prompt")
        const view = systemPromptViewOf(data)
        return { title: "System prompt", text: view.kind === "prompt" ? view.text : view.reason, clipped: view.kind === "prompt" ? view.truncated : false, mono: true }
      }
      if (kind === "sessionState") {
        const data = await relay.runCommand("get_state")
        const rows = sessionStateRowsOf(data)
        return { title: "Session state", text: rows.map(([label, value]) => `${label}: ${value || "—"}`).join("\n"), clipped: false, mono: false }
      }
      if (kind === "hostSettings") {
        const data = await relay.runCommand("get_settings")
        const json = jsonTextOf(settingsOf(data))
        return { title: "Host settings", text: json.text, clipped: json.clipped, mono: true }
      }
      if (kind === "inspect") {
        const pageId = String(args.pageId || "")
        const page = INSPECT_PAGES.find((item) => item.id === pageId)
        if (!page) throw new Error("Unknown inspect page")
        const data = await relay.runCommand(page.command, page.args)
        const json = jsonTextOf(data)
        return { title: page.label, text: json.text, clipped: json.clipped, mono: true }
      }
      throw new Error("Unknown host info kind")
    }
    case "shellOpen": {
      const roomId = relay.roomId || ""
      if (!roomId) throw new Error("Select a session first")
      const lazy = relay.lazySession && relay.lazySession.id === roomId ? relay.lazySession : null
      if (lazy) throw new Error("This session hasn't been loaded yet: send a message to load it")
      if (!relay.online) throw new Error("This session has ended, so a shell on your computer can't be opened")
      const roomEncrypted = isEncryptedRoomOf(relay)
      if (roomEncrypted && relay.roomCryptoStatus !== "ready") {
        throw new Error("Waiting for the room content key; the encrypted shell can't open yet")
      }
      if (shellSession.shellId && (shellSession.roomId !== roomId || args.reset === true)) {
        const old = shellSession.shellId
        try { await relay.runCommand("shell_close", { shellId: old }) } catch { /* already closed */ }
        shellSession.shellId = ""
        shellSession.pending = []
        shellSession.encrypted = false
      }
      const cols = typeof args.cols === "number" && Number.isFinite(args.cols) ? Math.max(20, Math.round(args.cols)) : 80
      const rows = typeof args.rows === "number" && Number.isFinite(args.rows) ? Math.max(8, Math.round(args.rows)) : 24
      shellSession.roomId = roomId
      shellSession.shellId = ""
      shellSession.encrypted = false
      shellSession.pending = []
      shellInputChain = Promise.resolve()
      const res = (await relay.runCommand("shell_open", {
        cols,
        rows,
        ...(roomEncrypted ? { enc: 1 } : {}),
        ...(args.reset === true ? { reset: true } : {}),
      })) as Record<string, unknown>
      const shellId = typeof res?.shellId === "string" ? res.shellId : ""
      if (!shellId) throw new Error("The shell did not start")
      const encShell = res.enc === 1
      if (roomEncrypted && !encShell) {
        try { await relay.runCommand("shell_close", { shellId }) } catch { /* ignore */ }
        throw new Error("Host does not support end-to-end encrypted interactive shells yet; please upgrade the host extension")
      }
      let initialBuffer = typeof res.buffer === "string" ? res.buffer : ""
      if (encShell) {
        initialBuffer = ""
        if (typeof res.bufferEnc === "string" && res.bufferEnc) {
          const decryptor = shellCryptoOf(relay).decryptShellText
          if (!decryptor) throw new Error("Missing room content key; unable to decrypt encrypted shell scrollback")
          const plain = await decryptor(roomId, res.bufferEnc)
          if (plain === null) throw new Error("Failed to decrypt encrypted shell scrollback")
          initialBuffer = plain
        }
      }
      shellSession.roomId = roomId
      shellSession.shellId = shellId
      shellSession.encrypted = encShell
      const baseSeq = typeof res.seq === "number" ? res.seq : null
      const queued = shellSession.pending
      shellSession.pending = []
      const flush = () => {
        for (const ev of queued) {
          if (ev.roomId && ev.roomId !== roomId) continue
          if (ev.type === "shell_output" && baseSeq !== null && typeof ev.seq === "number" && ev.seq <= baseSeq) continue
          if (ev.shellId && ev.shellId !== shellId) continue
          postShellEvent(ev)
        }
      }
      if (initialBuffer) {
        post({ type: "shell_event", event: { kind: "output", shellId, data: initialBuffer, seq: null } })
      }
      flush()
      return {
        shellId,
        pty: res.pty === true,
        shell: typeof res.shell === "string" ? res.shell : "shell",
        cwd: typeof res.cwd === "string" ? res.cwd : "",
        cols: typeof res.cols === "number" ? res.cols : cols,
        rows: typeof res.rows === "number" ? res.rows : rows,
        enc: encShell,
        seq: baseSeq,
      }
    }
    case "shellInput": {
      const shellId = shellSession.shellId
      const data = typeof args.data === "string" ? args.data : ""
      if (!shellId) throw new Error("Shell is not running")
      if (!data) return { ok: true }
      const activeRoom = shellSession.roomId
      const run = async () => {
        if (shellSession.shellId !== shellId || shellSession.roomId !== activeRoom) return
        if (shellSession.encrypted) {
          const encryptor = shellCryptoOf(relay).encryptShellInput
          if (!encryptor) throw new Error("Encrypted shell input failed: missing room content key")
          const ct = await encryptor(activeRoom, data)
          if (!ct) throw new Error("Encrypted shell input failed: unable to encrypt input")
          if (shellSession.shellId !== shellId || shellSession.roomId !== activeRoom) return
          await relay.runCommand("shell_input", { shellId, enc: 1, ct })
          return
        }
        await relay.runCommand("shell_input", { shellId, data })
      }
      shellInputChain = shellInputChain.then(run).catch((error: unknown) => {
        post({ type: "bridge_error", message: error instanceof Error ? error.message : String(error) })
      })
      await shellInputChain
      return { ok: true }
    }
    case "shellResize": {
      const shellId = shellSession.shellId
      if (!shellId) return { ok: true }
      const cols = typeof args.cols === "number" && Number.isFinite(args.cols) ? Math.max(20, Math.round(args.cols)) : 80
      const rows = typeof args.rows === "number" && Number.isFinite(args.rows) ? Math.max(8, Math.round(args.rows)) : 24
      try { await relay.runCommand("shell_resize", { shellId, cols, rows }) } catch { /* best effort */ }
      return { ok: true }
    }
    case "shellClose": {
      const requested = typeof args.shellId === "string" ? args.shellId : shellSession.shellId
      if (requested) {
        try { await relay.runCommand("shell_close", { shellId: requested }) } catch { /* already closed */ }
      }
      if (!requested || shellSession.shellId === requested) {
        shellSession.shellId = ""
        shellSession.pending = []
        shellSession.encrypted = false
      }
      return { ok: true }
    }
    case "readFile": {
      const rawPath = typeof args.path === "string" ? args.path.trim() : ""
      const path = filePathTarget(rawPath) || rawPath
      if (!path) throw new Error("Select a file first")
      let payload: unknown
      try {
        payload = await relay.getFile(path, { forceRefresh: args.forceRefresh === true })
      } catch (error) {
        throw new Error(fileErrorTextOf(error))
      }
      const file = filePayloadOf(payload)
      if (!file) throw new Error("The returned file data is incomplete")
      return {
        name: file.name || baseName(path),
        mimeType: file.mimeType,
        size: file.size,
        encoding: file.encoding,
        data: file.data,
        truncated: file.truncated,
        resolvedPath: file.resolvedPath || "",
      }
    }
    case "readSettingsPrefs":
    case "setSettingsPref": {
      let storage: Storage | null = null
      try { storage = window.localStorage } catch { storage = null }
      if (method === "readSettingsPrefs") {
        return { prefs: loadSettingsLocal(storage).prefs, storageKey: SETTINGS_STORAGE_KEY }
      }
      if (!storage) throw new Error("Local storage is unavailable in this engine")
      const key = typeof args.key === "string" ? args.key.trim() : ""
      if (!key) throw new Error("Missing preference key")
      const patch: Record<string, unknown> = { [key]: args.value }
      const next = patchSettingsLocal(storage, patch as never)
      try { window.dispatchEvent(new Event(SETTINGS_PREFS_EVENT)) } catch { /* no-op */ }
      return { prefs: next, storageKey: SETTINGS_STORAGE_KEY }
    }
    case "readExtensions": {
      const result: Record<string, unknown> = { resources: [], mcp: [] }
      try {
        const data = await relay.runCommand("get_commands")
        result.resources = hostCommandsOf(data).map((command) => ({
          name: command.name,
          description: command.description,
          source: command.source,
          manualOnly: command.manualOnly === true,
        }))
      } catch (error) {
        result.resourcesError = errorText(error)
      }
      try {
        const data = await relay.runCommand("get_mcp_servers")
        result.mcp = mcpServersOf(data).map((server) => ({
          name: server.name,
          transport: server.transport,
          exposure: server.exposure,
          enabled: server.enabled,
          connected: server.connected,
          toolCount: server.toolCount,
          error: server.error,
        }))
      } catch (error) {
        result.mcpError = errorText(error)
      }
      return result
    }
    case "refreshRemoteQueue": {
      await relay.refreshRemoteQueue()
      return { ok: true }
    }
    case "queueEdit": {
      const id = String(args.id || "").trim()
      const text = String(args.text || "")
      if (!id) throw new Error("Pending message ID is empty")
      if (!text.trim()) throw new Error("Queued message cannot be empty")
      const baseHash = typeof args.baseHash === "string" && args.baseHash ? args.baseHash : undefined
      await relay.queueEdit(id, text, baseHash)
      return { ok: true }
    }
    case "queueSendNow": {
      const id = String(args.id || "").trim()
      if (!id) throw new Error("Pending message ID is empty")
      await relay.queueSendNow(id, args.interrupt !== false)
      return { ok: true }
    }
    case "queueCancel": {
      const id = String(args.id || "").trim()
      if (!id) throw new Error("Pending message ID is empty")
      await relay.queueCancel(id)
      return { ok: true }
    }
    case "queueFetchFullText": {
      const id = String(args.id || "").trim()
      if (!id) throw new Error("Pending message ID is empty")
      const data = await relay.queueFetchFullText(id)
      return { text: data.text, textHash: data.textHash || "" }
    }
    case "outboxRetry": {
      const cid = String(args.cid || "").trim()
      if (!cid) throw new Error("Missing queued message id")
      await relay.outboxRetry(cid, args.reviewed === true)
      return { ok: true }
    }
    case "outboxCancel": {
      const cid = String(args.cid || "").trim()
      if (!cid) throw new Error("Missing queued message id")
      relay.outboxCancel(cid)
      return { ok: true }
    }
    case "exportSession": {
      const sessionId = String(args.sessionId || "")
      const deviceId = String(args.deviceId || "")
      const format = args.format === "jsonl" ? "jsonl" : "text"
      let data: unknown
      if (sessionId && sessionId === relay.roomId) {
        if (format === "jsonl") throw new Error("Full JSONL export is available for sessions that are not currently open")
        data = await relay.runCommand("export_session")
      } else {
        const rows = buildSessions(relay).raw
        const row = rows.find((item) => item.id === sessionId && (!deviceId || item.deviceId === deviceId))
        const path = typeof args.sessionPath === "string" && args.sessionPath ? args.sessionPath : row?.path || ""
        if (!path) throw new Error("This session has no file path")
        if (deviceId && deviceId !== relay.selectedDeviceId) throw new Error("Open the session on this device first")
        data = await relay.exportSessionFile(path, format)
      }
      const view = exportViewOf(data)
      return { text: view.text, truncated: view.truncated, chars: view.chars, bytes: view.bytes }
    }
    case "deleteSession": {
      const sessionId = String(args.sessionId || "").trim()
      if (!sessionId) throw new Error("Missing session ID")
      if (sessionId === relay.roomId) throw new Error("Can't delete the current session; switch to another session first")
      const rows = buildSessions(relay).raw
      const deviceId = String(args.deviceId || "")
      const row = rows.find((item) => item.id === sessionId && (!deviceId || item.deviceId === deviceId))
      const targetDeviceId = deviceId || row?.deviceId || relay.selectedDeviceId || ""
      const device = (relay.devices ?? []).find((item) => item.id === targetDeviceId)
      const sessionPath = typeof args.sessionPath === "string" && args.sessionPath ? args.sessionPath : row?.path || ""
      const data = await relay.deleteSession({
        deviceId: targetDeviceId,
        sessionId,
        sessionPath,
        roomId: String(args.roomId || relay.roomId || ""),
        requireTrash: (device as { trash?: unknown } | undefined)?.trash === true,
        clearedAt: (row as { clearedAt?: unknown } | undefined)?.clearedAt as number | undefined,
      })
      return { status: data?.status || "deleted", method: data?.method || null }
    }
    case "forkSessionFile": {
      const sessionId = String(args.sessionId || "").trim()
      if (!sessionId) throw new Error("Missing session ID")
      if (sessionId === relay.roomId) throw new Error("For the open session, fork from a message instead")
      const deviceId = String(args.deviceId || "")
      const rows = buildSessions(relay).raw
      const row = rows.find((item) => item.id === sessionId && (!deviceId || item.deviceId === deviceId))
      const path = row?.path || (typeof args.sessionPath === "string" ? args.sessionPath : "")
      if (!path) throw new Error("This session has no file path")
      if (deviceId && deviceId !== relay.selectedDeviceId) throw new Error("Open the session on this device first")
      await relay.forkSessionFile(path)
      return { ok: true }
    }
    case "getTree": {
      if (!relay.roomId) throw new Error("Open a session first")
      const data = await relay.runCommand("get_tree")
      const { tree, leafId } = treeDataOf(data)
      const all = flattenTree(tree, leafId)
      const filter = String(args.filter || "default") as TreeFilterMode
      const query = String(args.query || "")
      const nodes = filterTree(all, filter, query).map((node) => ({
        id: node.id,
        label: node.label,
        depth: node.depth,
        current: node.current,
        entryType: node.entryType,
        role: node.role,
        bookmarked: node.bookmarked,
      }))
      return { nodes, total: all.length, leafId }
    }
    case "navigateTree": {
      const targetId = String(args.targetId || "")
      if (!targetId) throw new Error("Select a node first")
      const summarize = args.summarize === true
      const data = await relay.runCommand("navigate_tree", treeJumpArgs(summarize ? "summarize" : "direct", targetId))
      return { notice: treeJumpNotice(data, summarize) }
    }
    case "createPairCode": {
      if (!relay.canManageDevices) throw new Error("The current server does not support device pairing")
      const adminToken = String(args.adminToken || "").trim()
      if (!adminToken) throw new Error("An admin token is required to generate pairing codes or revoke devices")
      const replacePairRef = typeof args.replacePairRef === "string" && args.replacePairRef ? args.replacePairRef : undefined
      const pair = await relay.createPairCode(adminToken, replacePairRef)
      return {
        code: pair.code,
        displayCode: formatPairCode(pair.code),
        expiresAt: pair.expiresAt,
        pairRef: pair.pairRef || "",
        commands: pairCommands(pair.code),
      }
    }
    case "revokeDevice": {
      if (!relay.canManageDevices) throw new Error("The current server does not support device revocation")
      const adminToken = String(args.adminToken || "").trim()
      if (!adminToken) throw new Error("An admin token is required to generate pairing codes or revoke devices")
      await relay.revokeDevice(String(args.deviceId || ""), adminToken)
      return { ok: true }
    }
    case "loadHostDiag": {
      const deviceId = String(args.deviceId || "").trim()
      if (!deviceId) throw new Error("Select a device first")
      try {
        const data = await relay.runDeviceCommand(deviceId, "get_host_diag")
        const diag = normalizeHostDiag(data)
        if (!diag) return { available: false, message: "No diagnostic data to display. This device may not have been upgraded to an extension version that supports get_host_diag." }
        return {
          available: true,
          message: "",
          diag: {
            piVersion: diag.piVersion,
            nodeVersion: diag.nodeVersion,
            platform: diag.platform,
            arch: diag.arch,
            extensionVersion: diag.extensionVersion,
            attachActive: diag.attach.active,
            attachExpiresAt: diag.attach.expiresAt,
            attachDeviceId: diag.attach.deviceId,
            tapState: diag.tap?.state || "",
            tapCaptures: diag.tap?.captures ?? null,
            tapOpen: diag.tap?.open ?? null,
            recentErrors: diag.recentErrors.map((item) => ({ code: item.code, message: item.message, at: item.at })),
            logTail: diag.logTail,
          },
        }
      } catch (error) {
        throw new Error(hostDiagErrorText(error))
      }
    }
    default:
      throw new Error(`Unknown RPC method: ${method}`)
  }
}

function NativeBridge() {
  const relay = useRelay()
  const relayRef = useRef(relay)
  relayRef.current = relay
  const lastJsonRef = useRef("")
  const timerRef = useRef<number | null>(null)

  useEffect(() => {
    const run = (command: Command) => {
      const r = relayRef.current
      try {
        switch (command.type) {
          case "connect": {
            const url = String(command.url || "").trim()
            const token = String(command.token || "").trim()
            if (!url) {
              post({ type: "command_error", command: "connect", message: "Missing relay URL" })
              return
            }
            const result = r.switchServer?.(url, token ? { token } : undefined)
            if (result && "error" in result) {
              post({ type: "command_error", command: "connect", message: result.error })
            } else {
              post({ type: "command_ok", command: "connect" })
            }
            return
          }
          case "selectRoom":
            if (command.roomId) r.selectRoom(command.roomId)
            return
          case "setDraft":
            r.setDraft(String(command.text || ""))
            return
          case "send": {
            const text = String(command.text || "")
            const hasImages = Array.isArray(r.pendingImages) && r.pendingImages.length > 0
            const hasFiles = Array.isArray(r.pendingFiles) && r.pendingFiles.length > 0
            if (!text.trim() && !hasImages && !hasFiles) return
            r.setDraft(text)
            void Promise.resolve(r.sendText()).catch((error: unknown) => {
              post({ type: "command_error", command: "send", message: error instanceof Error ? error.message : String(error) })
            })
            return
          }
          case "abort":
            void r.abort()
            return
          case "reconnect":
            r.reconnectNow()
            return
          case "loadEarlier":
            void r.loadEarlierHistory()
            return
          case "refreshSessions":
            r.refreshSessions()
            return
          case "dialogAnswer":
            if (command.dialogId && command.answer) {
              void Promise.resolve(r.sendDialogAnswer(command.dialogId, command.answer as never))
                .then((result) => {
                  if (result === "error") post({ type: "command_error", command: "dialogAnswer", message: "Failed to send dialog answer" })
                  else if (result === "gone") post({ type: "command_error", command: "dialogAnswer", message: "This prompt was already handled or closed" })
                })
                .catch((error: unknown) => {
                  post({ type: "command_error", command: "dialogAnswer", message: errorText(error) })
                })
            }
            return
          case "logout":
            r.logout()
            return
          case "enableIdentity": {
            const adminToken = String(command.adminToken || "").trim()
            void Promise.resolve(r.enableViewerIdentity(adminToken || undefined))
              .then(() => post({ type: "command_ok", command: "enableIdentity" }))
              .catch((error: unknown) => {
                post({ type: "command_error", command: "enableIdentity", message: error instanceof Error ? error.message : String(error) })
              })
            return
          }
          case "retryIdentity":
            r.retryViewerIdentityAuth()
            return
          case "rpc": {
            const id = String(command.id || "")
            const method = String(command.method || "")
            const args = isRecord(command.args) ? command.args : {}
            void executeRpc(r, method, args).then(
              (data) => post({ type: "rpc_result", id, method, ok: true, data: data ?? null }),
              (error: unknown) => post({ type: "rpc_result", id, method, ok: false, error: errorText(error) }),
            )
            return
          }
        }
      } catch (error) {
        post({ type: "command_error", command: command.type, message: error instanceof Error ? error.message : String(error) })
      }
    }

    const w = window as PiNativeWindow
    w.__piNative = { command: run }
    post({ type: "ready" })
    return () => {
      if (w.__piNative?.command === run) delete w.__piNative
      if (timerRef.current !== null) window.clearTimeout(timerRef.current)
    }
  }, [])

  useEffect(() => {
    const r = relay
    if (!r.authed || !r.roomId || !Array.isArray(r.inbox)) return
    if (!Array.isArray(r.serverCaps) || !r.serverCaps.includes("inbox.read")) return
    const entry = r.inbox.find((row) => row.roomId === r.roomId && row.subkind === "turn")
    if (!entry) return
    const roomId = r.roomId
    const at = entry.at
    const key = entry.key
    const timer = window.setTimeout(() => {
      const cur = relayRef.current
      if (cur.roomId !== roomId) return
      cur.dismissInbox(key, at, roomId)
    }, 600)
    return () => window.clearTimeout(timer)
  }, [relay.roomId, relay.inbox, relay.authed, relay.serverCaps])

  useEffect(() => {
    if (typeof relay.subscribeShellEvents !== "function") return
    return relay.subscribeShellEvents((ev) => {
      const session = shellSession
      if (!session.roomId || (ev.roomId && ev.roomId !== session.roomId)) return
      if (!session.shellId) {
        if (session.pending.length >= 256) session.pending.shift()
        session.pending.push(ev)
        return
      }
      if (ev.shellId && ev.shellId !== session.shellId) return
      postShellEvent(ev)
    })
  }, [relay.subscribeShellEvents])

  useEffect(() => {
    if (timerRef.current !== null) return
    timerRef.current = window.setTimeout(() => {
      timerRef.current = null
      try {
        const json = JSON.stringify(buildState(relayRef.current))
        if (json === lastJsonRef.current) return
        lastJsonRef.current = json
        post({ type: "state", json })
      } catch (error) {
        post({ type: "bridge_error", message: error instanceof Error ? error.message : String(error) })
      }
    }, 60)
  })

  return null
}

createRoot(document.getElementById("root")!).render(<NativeBridge />)
