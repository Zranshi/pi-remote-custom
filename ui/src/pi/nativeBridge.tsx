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

type BridgeTool = {
  id: string
  name: string
  command: string
  detail: string
  output: string
  status: "running" | "completed" | "failed" | "denied" | "cancelled"
  errorText: string
}

type BridgeSegment =
  | { kind: "text"; text: string }
  | { kind: "tools"; tools: BridgeTool[] }

type BridgeAssistant = {
  text: string
  isRunning: boolean
  durationMs: number | null
  segments: BridgeSegment[]
}

type BridgeTurn = {
  id: string
  user: { text: string; failed: string | null; status: string | null } | null
  assistant: BridgeAssistant | null
}

type BridgeRoom = {
  id: string
  title: string
  subtitle: string
  online: boolean
  busy: boolean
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
  turns: BridgeTurn[]
  dialogs: BridgeDialog[]
  activeDialogId: string
  roomCryptoStatus: string
  decryptFailureCount: number
  notice: string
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

  return { text, isRunning, durationMs, segments }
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
  }
}

function buildState(relay: ReturnType<typeof useRelay>): BridgeState {
  const rawItems = piItemsOf((relay.transcript?.items ?? []) as Parameters<typeof piItemsOf>[0]) as unknown as PiItem[]
  const turns = splitTurns(rawItems) as unknown as Turn[]
  const busy = !!relay.busy
  const activeTurn = busy ? runningTurnOf(turns, true) : -1

  const bridgeTurns: BridgeTurn[] = turns.map((turn, index) => {
    const user = turn.user
      ? {
          text: turn.user.text,
          failed: typeof turn.user.failed === "string" && turn.user.failed ? turn.user.failed : null,
          status: typeof turn.user.status === "string" ? turn.user.status : null,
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
    turns: bridgeTurns,
    dialogs: bridgeDialogs(relay),
    activeDialogId: bridgeDialogs(relay).find((dialog) => dialog.answerable)?.dialogId || bridgeDialogs(relay)[0]?.dialogId || "",
    roomCryptoStatus: relay.roomCryptoStatus || "",
    decryptFailureCount: relay.decryptFailureCount || 0,
    notice: typeof relay.notice?.text === "string" ? relay.notice.text : "",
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
          case "send": {
            const text = String(command.text || "").trim()
            if (!text) return
            void Promise.resolve(r.sendText(text)).catch((error: unknown) => {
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
