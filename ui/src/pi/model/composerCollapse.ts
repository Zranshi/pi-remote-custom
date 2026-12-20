/**
 * Reading-mode composer collapse (shared by desktop + phone): scrolling up into history tucks
 * the composer into a compact "Continue typing…" pill. Tapping the pill expands the full composer
 * (without focusing the input); returning to the bottom does NOT auto-expand.
 */
export const PI_COMPOSER_COLLAPSE_AWAY_PX = 120
/** Legacy hysteresis constant (kept for compatibility); reaching the bottom no longer auto-expands the composer. */
export const PI_COMPOSER_EXPAND_AWAY_PX = 40

export interface ComposerCollapseInput {
  /** Transcript has been scrolled up at least PI_COMPOSER_COLLAPSE_AWAY_PX; latched until the user expands the pill or switches sessions */
  farUp: boolean
  /** User tapped the collapsed pill to expand; cleared only by scrolling up again or switching sessions */
  manuallyExpanded: boolean
  keyboardOpen: boolean
  blockedByApproval: boolean
  /** Voice recording / transcription is active */
  voiceBusy: boolean
  /** Any menu / sheet / dialog / palette / search is open */
  overlayOpen: boolean
  isStatic: boolean
}

/** Whether the composer should currently render as the collapsed reading-mode pill. */
export function composerCollapsedOf(input: ComposerCollapseInput): boolean {
  if (input.isStatic || input.manuallyExpanded || !input.farUp) return false
  if (input.keyboardOpen || input.blockedByApproval || input.voiceBusy || input.overlayOpen) return false
  return true
}

/** Gap from the bottom of a scroll container (px); negative/NaN treated as 0. */
export function scrollAwayPxOf(scroller: { scrollHeight: number; scrollTop: number; clientHeight: number }): number {
  const gap = scroller.scrollHeight - scroller.scrollTop - scroller.clientHeight
  return Number.isFinite(gap) && gap > 0 ? gap : 0
}
