/**
 * Compact turn folding model (Codex double-layer style): a turn's process is split into
 * contiguous tool-call groups and inline intermediate assistant text; the completed turn
 * folds behind one duration-only outer row while each tool group keeps its own inner fold.
 * Thinking blocks are never rendered inside process content. Pure functions loaded by node --test.
 */
import type { PiAssistantItem, PiBlock, PiToolBlock } from "../shared/types.ts"
import { lastAssistantOf, type Turn } from "./turns.ts"

export type TurnToolCount = { name: string; count: number }

export type TurnFoldInfo = {
  /** There is something to fold: any tool call, any thinking block, or more than one text reply. */
  hasProcess: boolean
  calls: number
  counts: TurnToolCount[]
  thinking: number
  failed: number
}

/** Normalize built-in tool names to the short labels used in the folded summary. */
export function foldToolName(name: string): string {
  const n = name.trim().toLowerCase()
  if (!n) return "tool"
  if (n === "bash" || n === "shell" || n === "powershell") return "bash"
  if (n === "read" || n === "read_file") return "read"
  if (n === "edit" || n === "multi_edit") return "edit"
  if (n === "write" || n === "write_file") return "write"
  return n
}

/** Count the process hidden inside a turn. */
export function turnFoldOf(turn: Turn): TurnFoldInfo {
  let calls = 0
  let thinking = 0
  let failed = 0
  let textReplies = 0
  const counts = new Map<string, number>()

  for (const item of turn.rest) {
    if (item.kind !== "assistant") continue
    let hasText = false
    for (const block of item.blocks) {
      if (block.kind === "text") {
        if (block.text.trim()) hasText = true
        continue
      }
      if (block.kind === "thinking") {
        if (block.text.trim()) thinking++
        continue
      }
      if (block.kind === "tool") {
        calls++
        const name = foldToolName(block.name)
        counts.set(name, (counts.get(name) ?? 0) + 1)
        if (block.state === "output-error") failed++
      }
    }
    if (hasText) textReplies++
  }

  return {
    // Thinking-only replies are not folded: the tool fold is for tool calls / extra process text.
    hasProcess: calls > 0 || textReplies > 1,
    calls,
    counts: [...counts].map(([name, count]) => ({ name, count })),
    thinking,
    failed,
  }
}

/** Assistant item with only non-empty text blocks (keeps identity when nothing is filtered). */
export function textOnlyAssistant(item: PiAssistantItem): PiAssistantItem | null {
  const blocks = item.blocks.filter(
    (block): block is Extract<PiBlock, { kind: "text" }> => block.kind === "text" && block.text.trim().length > 0,
  )
  if (!blocks.length) return null
  return blocks.length === item.blocks.length ? item : { ...item, blocks }
}

/** Assistant text items shown while a folded turn is still running. */
export function visibleTextItems(turn: Turn): PiAssistantItem[] {
  const out: PiAssistantItem[] = []
  for (const item of turn.rest) {
    if (item.kind !== "assistant") continue
    const textOnly = textOnlyAssistant(item)
    if (textOnly) out.push(textOnly)
  }
  return out
}

/**
 * Final report item shown after a folded turn settles: only the last assistant message's
 * text blocks stay outside the fold. If that message has no text (error/aborted/stopped),
 * keep an empty-block copy so its error/end row and reply actions can still render.
 */
export function finalReportItemOf(turn: Turn): PiAssistantItem | null {
  const last = lastAssistantOf(turn)
  if (!last) return null
  const textOnly = textOnlyAssistant(last)
  if (textOnly) return textOnly
  return { ...last, blocks: [] }
}

/** Non-assistant items (receipts, custom messages, terminal `!` entries) remain visible outside the fold. */
export function persistentItemsOf(turn: Turn): Turn["rest"] {
  return turn.rest.filter((item) => item.kind !== "assistant")
}

/** Persistent items that occurred before the final assistant reply (e.g. a mid-turn receipt). */
export function persistentItemsBeforeFinalReport(turn: Turn): Turn["rest"] {
  const last = lastAssistantOf(turn)
  if (!last) return persistentItemsOf(turn)
  const at = turn.rest.lastIndexOf(last)
  return turn.rest.filter((item, index) => index < at && item.kind !== "assistant")
}

/** Persistent items that occurred after the final assistant reply (e.g. post-turn context compaction). */
export function persistentItemsAfterFinalReport(turn: Turn): Turn["rest"] {
  const last = lastAssistantOf(turn)
  if (!last) return []
  const at = turn.rest.lastIndexOf(last)
  return turn.rest.filter((item, index) => index > at && item.kind !== "assistant")
}

/**
 * Items rendered inside an expanded fold rail. Non-assistant items stay outside. While running,
 * assistant items keep all their blocks (including in-progress text). Once settled, the final
 * assistant item's text is excluded here because it is rendered separately outside the rail.
 */
export function foldedProcessItems(turn: Turn, running: boolean): PiAssistantItem[] {
  const last = lastAssistantOf(turn)
  const out: PiAssistantItem[] = []
  for (const item of turn.rest) {
    if (item.kind !== "assistant") continue
    // Thinking is never shown inside the tool fold rail; the final assistant text is rendered outside.
    const keep = running || item !== last ? item.blocks : item.blocks.filter((block) => block.kind !== "text")
    const blocks = keep.filter((block) => block.kind !== "thinking")
    if (blocks.length) out.push(blocks.length === item.blocks.length ? item : { ...item, blocks })
  }
  return out
}

export type TurnToolGroupInfo = {
  calls: number
  counts: TurnToolCount[]
  failed: number
  running: number
}

export type TurnToolGroupSegment = {
  kind: "tools"
  key: string
  tools: PiToolBlock[]
  /** Synthetic assistant items containing only this group's tool blocks, ready for AssistantView. */
  items: PiAssistantItem[]
  info: TurnToolGroupInfo
}

export type TurnTextSegment = {
  kind: "text"
  key: string
  blockIndex: number
  item: PiAssistantItem
}

export type TurnProcessSegment = TurnToolGroupSegment | TurnTextSegment

const SETTLED_TOOL_STATES = new Set<string>(["output-available", "output-error", "denied", "cancelled"])

/** Count one contiguous tool-call group. */
export function toolGroupInfoOf(tools: readonly PiToolBlock[]): TurnToolGroupInfo {
  let failed = 0
  let running = 0
  const counts = new Map<string, number>()
  for (const block of tools) {
    const name = foldToolName(block.name)
    counts.set(name, (counts.get(name) ?? 0) + 1)
    if (block.state === "output-error") failed++
    if (!SETTLED_TOOL_STATES.has(block.state)) running++
  }
  return {
    calls: tools.length,
    counts: [...counts].map(([name, count]) => ({ name, count })),
    failed,
    running,
  }
}

/**
 * Codex-style process segments: contiguous tool calls form one inner fold group; visible
 * intermediate assistant text separates groups and stays inline. Thinking blocks are omitted.
 * While running, all assistant text (including the live tail) is process text; once settled,
 * the last assistant message's text is the final report and is excluded (rendered outside the outer fold).
 */
export function turnProcessSegments(turn: Turn, running: boolean): TurnProcessSegment[] {
  const last = lastAssistantOf(turn)
  const segments: TurnProcessSegment[] = []
  let groupTools: PiToolBlock[] = []
  let groupItems: PiAssistantItem[] = []

  const flushGroup = () => {
    if (!groupTools.length) return
    const first = groupItems[0]
    const key = `tools:${groupTools[0]?.id || first.key}`
    segments.push({
      kind: "tools",
      key,
      tools: groupTools,
      items: groupItems,
      info: toolGroupInfoOf(groupTools),
    })
    groupTools = []
    groupItems = []
  }

  for (const item of turn.rest) {
    if (item.kind !== "assistant") continue
    const isFinal = item === last
    let i = 0
    while (i < item.blocks.length) {
      const block = item.blocks[i]
      if (block.kind === "thinking") {
        i++
        continue
      }
      if (block.kind === "tool") {
        const start = i
        while (i < item.blocks.length && item.blocks[i].kind === "tool") i++
        const toolBlocks = item.blocks.slice(start, i) as PiToolBlock[]
        groupTools.push(...toolBlocks)
        groupItems.push({ ...item, key: `${item.key}:tools:${start}`, blocks: toolBlocks })
        continue
      }
      if (block.kind === "text") {
        if (!block.text.trim()) {
          i++
          continue
        }
        if (!running && isFinal) {
          i++
          continue
        }
        flushGroup()
        const key = `${item.key}:text:${i}`
        segments.push({
          kind: "text",
          key,
          blockIndex: i,
          item: { ...item, key, blocks: [block] },
        })
        i++
      }
    }
  }
  flushGroup()
  return segments
}

/** A one-call tool group is rendered directly; only multi-call runs need an inner fold. */
export function toolGroupNeedsFold(segment: TurnToolGroupSegment): boolean {
  return segment.info.calls > 1
}

/** Unwrap the outer turn fold only when its sole child is a tool group; a lone intermediate text stays folded. */
export function turnProcessNeedsFold(segments: readonly TurnProcessSegment[]): boolean {
  return !(segments.length === 1 && segments[0].kind === "tools")
}

export function failedToolCount(blocks: readonly PiBlock[]): number {
  let n = 0
  for (const block of blocks) {
    if (block.kind === "tool" && block.state === "output-error") n++
  }
  return n
}

export type { PiToolBlock }
