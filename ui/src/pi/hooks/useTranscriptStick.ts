import { useSyncExternalStore } from "react"

/*
 * Stick-to-bottom state for the transcript (implemented by lane b; ComposerContainer in lane c reads it for the tray "Scroll to bottom" button and new count, D21).
 * Mirrors PlayStickTray in #/play: TranscriptContainer reports PiTranscript's onStickChange into this module store (piTranscriptStick.report)
 * and registers PiTranscript's ref (piTranscriptStick.handle); onScrollDown calls its scrollToBottom. One transcript per page.
 * Return shape is a cross-lane contract (R2/p5-lanes.md section 2); lane b changes implementation only.
 */
export interface PiTranscriptStick {
  /** Scrolled away from bottom: tray shows "Scroll to bottom" */
  scrollDown: boolean
  /** Number of new messages arrived while away from bottom */
  newCount: number
  /** Latched after scrolling up past PI_COMPOSER_COLLAPSE_AWAY_PX (collapses the composer; bottom does not reset it) */
  farUp: boolean
  onScrollDown: () => void
}

type StickReport = { atBottom: boolean; newCount: number; farUp?: boolean }
type StickState = { atBottom: boolean; newCount: number; farUp: boolean }

const AT_BOTTOM: StickState = { atBottom: true, newCount: 0, farUp: false }
let state: StickState = AT_BOTTOM
const subs = new Set<() => void>()
const scrollUpSubs = new Set<() => void>()

/** Imperative handle for PiTranscript (subset of PiTranscriptHandle needing only scrollToBottom) */
type StickHandle = { scrollToBottom: () => void }

/** Used by TranscriptContainer: report stick state, register ref, reset on unmount */
export const piTranscriptStick = {
  /** PiTranscript onStickChange (reports once on mount; skips notifying if unchanged) */
  report(next: StickReport): void {
    // farUp is independent of the library's atBottom: collapsing the dock grows the scroller, which can briefly look
    // "near bottom" to the library even though the user is reading history — gating farUp on atBottom caused a second
    // collapse/expand cycle. farUp now only changes from PiTranscript's direction-aware scroll logic.
    const farUp = next.farUp === true
    if (next.atBottom === state.atBottom && next.newCount === state.newCount && farUp === state.farUp) return
    state = { atBottom: next.atBottom, newCount: next.newCount, farUp }
    for (const f of subs) f()
  },
  /** PiTranscript notifies when the user scrolls upward (away from bottom) while far from bottom; listening containers use it to re-collapse a manually expanded composer. */
  onScrollUp(fn: () => void): () => void {
    scrollUpSubs.add(fn)
    return () => {
      scrollUpSubs.delete(fn)
    }
  },
  notifyScrollUp(): void {
    for (const f of scrollUpSubs) f()
  },
  /** PiTranscript ref (React 19 ref callback: handle on mount, null on unmount) */
  handle: { current: null as StickHandle | null },
  /** Transcript unmounted (route/session switch): reset to bottom so tray won't keep a stale "Scroll to bottom" button */
  reset(): void {
    piTranscriptStick.report(AT_BOTTOM)
  },
}

function subscribe(f: () => void): () => void {
  subs.add(f)
  return () => {
    subs.delete(f)
  }
}

const getState = () => state

const scrollDown = () => piTranscriptStick.handle.current?.scrollToBottom()

export function useTranscriptStick(): PiTranscriptStick {
  const s = useSyncExternalStore(subscribe, getState, getState)
  return {
    scrollDown: !s.atBottom,
    newCount: s.atBottom ? 0 : s.newCount,
    farUp: s.farUp,
    onScrollDown: scrollDown,
  }
}
