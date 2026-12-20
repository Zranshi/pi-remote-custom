/**
 * Compact turn folding model (pi-tidy / Codex-desktop style): a turn's process — tool calls and
 * intermediate assistant text — folds into one summary line. Thinking blocks are not rendered
 * inside the tool fold (they stay out of the expanded process rail). While the turn is running,
 * intermediate text stays visible; once settled, only the final report remains visible.
 * Pure functions loaded directly by node --test.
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

export function failedToolCount(blocks: readonly PiBlock[]): number {
  let n = 0
  for (const block of blocks) {
    if (block.kind === "tool" && block.state === "output-error") n++
  }
  return n
}

export type { PiToolBlock }
