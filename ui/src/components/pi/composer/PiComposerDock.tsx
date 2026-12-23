import { useEffect, useLayoutEffect, useRef, useState, type ComponentProps, type ReactNode, type RefObject } from "react"
import { ChevronUp, Pencil } from "@/components/kit/icons"
import { usePiDockLayout } from "@/components/pi/shared/frame"
import { usePiLayer, usePiStatic } from "@/components/pi/shared/layers"
import { cn } from "@/lib/utils"
import { t } from "../../../i18n/index.ts"
import type { CImage, SlashGroup, SlashRow } from "./types"
import { PiComposerStatusRow, PiTurnAnnouncer, type PiStatusRowData } from "./PiComposerStatusRow"
import { PiFollowUpComposer, type PiComposerState, type PiFollowUpComposerProps } from "./PiFollowUpComposer"
import { PiScrollDownFloat, PiTray, type PiTrayItem } from "./PiTray"
import type { CVariant } from "./styles"

/**
 * Cross-area export PiComposerDock (owned by c, used by a and b). Props are a contract (design §6.4): only add optional fields.
 */
export interface PiComposerDockProps extends Omit<ComponentProps<"div">, "children"> {
  variant: CVariant
  state: PiComposerState
  draft?: string
  images?: CImage[]
  mentions?: string[]
  model: { name: string; thinking: string; provider?: string; modelId?: string }
  tray?: PiTrayItem[]
  /** Scroll-to-bottom button at the far right of the tray (after user scrolls up) */
  scrollDown?: boolean
  /** New message count next to the scroll-to-bottom button (optional, inferred) */
  newCount?: number
  /** Reading mode: transcript scrolled up into history, show compact "Continue typing…" pill instead of the full composer */
  collapsed?: boolean
  /** Tap the collapsed pill: expand composer (without focusing the input) */
  onExpand?: () => void
  status?: PiStatusRowData
  /** Two-layer layout (focused / multiline); always two-layer while keyboard is open */
  layered?: boolean
  /** Phone keyboard open: two-layer layout, tray and bottom status row collapse (§4.2 rule 3) */
  keyboardOpen?: boolean
  /** Approval card (PiApprovalCard from b): sits above the tray */
  approval?: ReactNode
  /** Menu floating above the composer (/, @, +, model): absolutely positioned, takes no dock height */
  menu?: ReactNode
  /** Panel floating above the tray (queue / task panel, 360px wide): absolutely positioned, takes no dock height; hugs composer top when tray is hidden */
  taskNotice?: string
  panel?: ReactNode
  placeholder?: string
  /** Static caret at end of text */
  caret?: boolean
  /** Extra content at the trailing edge of the status row (PiCopyField, etc.) */
  statusTrailing?: ReactNode
  /** Trailing button in the input control row (e.g. voice dictation, optional) */
  voiceSlot?: ReactNode
  /** Top floating status bar during recording / speech recognition (optional; zero DOM overhead when omitted) */
  voiceBanner?: ReactNode
  /** Model picker / + open state (controlled when interactive, paired with onModelOpenChange / onPlusOpenChange) */
  modelOpen?: boolean
  plusOpen?: boolean
  /**
   * v1.2 (D-08): passed as "approval" by the container when an answerable approval card is visible. Input is read-only and + / / / @ ignore interaction;
   * round dark button renders as send-muted in S1/S2/S4/S5 while stop remains in S3/S4; model picker hides on phone; placeholder shows disabled copy.
   * state still comes from deriveComposer without dock rewriting it.
   */
  blockedBy?: "approval" | null
  /* ---------- P4 interactive (ignored in static mode; forwarded to PiFollowUpComposer / PiTray / PiComposerStatusRow) ---------- */
  /** true = static mode (gallery screenshots); defaults to PiStaticContext (gallery stage = true) */
  static?: boolean
  onDraftChange?: (draft: string) => void
  sendBlocked?: boolean
  onSend?: () => void
  onStop?: () => void
  /** Desktop + menu / model menu content (phone with keyboard hidden opens a sheet via on...OpenChange) */
  plusMenu?: ReactNode
  onPlusOpenChange?: (open: boolean) => void
  modelMenu?: ReactNode
  onModelOpenChange?: (open: boolean) => void
  slashGroups?: SlashGroup[]
  onSlashCommand?: (row: SlashRow) => void
  mentionPool?: readonly string[]
  onMentionsChange?: (paths: string[]) => void
  onRemoveImage?: (index: number) => void
  /** Import images when pasting screenshots or dragging image files into the composer */
  onImportFiles?: (files: readonly File[]) => void
  /** P5: desktop up/down prompt history (K04), forwarded to PiFollowUpComposer.onHistoryKey; unused on phone */
  onHistoryKey?: PiFollowUpComposerProps["onHistoryKey"]
  /** Click a tray pill */
  onTrayItem?: (kind: PiTrayItem["kind"]) => void
  /** Click "Scroll to bottom" */
  onScrollDown?: () => void
  /**
   * When desktop tray panel is open: Esc (shell Esc layer 1) closes it and returns focus to the active pill; clicking outside panel and tray also closes it.
   * Omit to render the panel statically.
   */
  onPanelClose?: () => void
}

/**
 * Panel above the tray (P4 interactive): registered as menu layer (Esc layer 1 closes it and suppresses ⌘ combos while open);
 * returns focus to the active pill on Esc (design §4.7); clicking outside panel and tray closes without moving focus.
 */
function TrayPanelHost({ dock, onClose, children }: { dock: RefObject<HTMLDivElement | null>; onClose: () => void; children: ReactNode }) {
  const ref = useRef<HTMLDivElement>(null)
  const close = useRef(onClose)
  useEffect(() => {
    close.current = onClose
  })
  usePiLayer(true, "menu", () => {
    close.current()
    dock.current?.querySelector<HTMLElement>('[data-slot="pi-tray"] [data-active]')?.focus({ preventScroll: true })
  })
  useEffect(() => {
    const onDown = (event: PointerEvent) => {
      const target = event.target as Element | null
      if (!target || ref.current?.contains(target) || target.closest('[data-slot="pi-tray"]')) return
      close.current()
    }
    document.addEventListener("pointerdown", onDown, true)
    return () => document.removeEventListener("pointerdown", onDown, true)
  }, [])
  return (
    <div ref={ref} data-slot="pi-tray-panel-anchor" className="absolute bottom-full left-0 z-(--cw-pi-z-popover) mb-2">
      {children}
    </div>
  )
}

/**
 * Height delta between [data-pi-dock] wrapper and the dock itself (vertical padding: 8px top on phone chat page, plus 8px bottom when keyboard is open).
 * dock max-height = dockMax - delta so [data-pi-dock] stays within the phoneDockLayout limit.
 */
function useDockChrome(ref: RefObject<HTMLDivElement | null>, active: boolean, observe: boolean, keyboardOpen: boolean | undefined): number {
  const [chrome, setChrome] = useState(0)
  useLayoutEffect(() => {
    const el = ref.current
    const outer = el?.closest<HTMLElement>("[data-pi-dock]")
    if (!active || !el || !outer) return
    const measure = () => {
      const next = Math.max(0, Math.round(outer.getBoundingClientRect().height - el.getBoundingClientRect().height))
      setChrome((prev) => (prev === next ? prev : next))
    }
    measure()
    // Static mode (screenshots): measure once, no observer
    if (!observe) return
    const ro = new ResizeObserver(measure)
    ro.observe(outer)
    return () => ro.disconnect()
  }, [ref, active, observe, keyboardOpen])
  return chrome
}

/**
 * Bottom dock on the conversation page (design §3.1): top-to-bottom approval card -> tray -> composer -> status row.
 * Width tracks parent (desktop = conversation column, max 768px); outer margin, safe area, and keyboard offset are managed by PiDesktopShell / PiPhonePage.
 * Gaps: 8px between approval/tray and composer, 4px between composer and status row (same on desktop and phone). Only composer (and approval card) stay visible when keyboard is open.
 * P4 interactive: composer is a live input (PiFollowUpComposer), tray pills are clickable, panel closes on Esc / outside click; PiTurnAnnouncer lives here.
 * P6.3 (design §4.2 rules 3-4): phone dock max height reads usePiDockLayout() (computed from phoneDockLayout in PiPhonePage):
 * [data-pi-dock] total <= dockMax (50% closed, 60% keyboard open); overflow shrinks only the approval area (scrolling inside the card) while tray, composer, and status stay full size.
 * The approval card's own cap (40% when keyboard open) reads the same value in ApprovalContainer. Applied in static mode too (#/live matches product; gallery screens fit under the cap).
 */
export function PiComposerDock({
  variant,
  state,
  draft,
  images,
  mentions,
  model,
  tray = [],
  scrollDown,
  newCount,
  collapsed = false,
  onExpand,
  status,
  layered,
  keyboardOpen,
  approval,
  menu,
  taskNotice,
  panel,
  placeholder,
  caret,
  statusTrailing,
  voiceSlot,
  voiceBanner,
  modelOpen,
  plusOpen,
  blockedBy,
  static: staticProp,
  onDraftChange,
  sendBlocked,
  onSend,
  onStop,
  plusMenu,
  onPlusOpenChange,
  modelMenu,
  onModelOpenChange,
  slashGroups,
  onSlashCommand,
  mentionPool,
  onMentionsChange,
  onRemoveImage,
  onImportFiles,
  onHistoryKey,
  onTrayItem,
  onScrollDown,
  onPanelClose,
  className,
  style,
  ...rest
}: PiComposerDockProps) {
  const isStatic = usePiStatic(staticProp)
  const dockRef = useRef<HTMLDivElement>(null)
  const dockLayout = usePiDockLayout()
  const limited = dockLayout != null
  const dockChrome = useDockChrome(dockRef, limited, !isStatic, keyboardOpen)
  const maxHeight = limited ? Math.max(0, dockLayout.dockMax - dockChrome) : undefined
  // Reading-mode collapse animation: remember the expanded wrapper height, then animate an explicit px height
  // on collapse / expand (fixed 180ms one-shot; the grid/scroll progress never drives the animation).
  const expandedHeightRef = useRef(0)
  const heightTimerRef = useRef<number | null>(null)
  useLayoutEffect(() => {
    const outer = dockRef.current?.closest<HTMLElement>("[data-pi-dock]")
    if (!outer || collapsed || isStatic) return
    const measure = () => {
      const h = outer.getBoundingClientRect().height
      if (h > 0) expandedHeightRef.current = h
    }
    measure()
    const ro = typeof ResizeObserver !== "undefined" ? new ResizeObserver(measure) : null
    ro?.observe(outer)
    return () => ro?.disconnect()
  }, [collapsed, isStatic])
  useLayoutEffect(() => {
    const outer = dockRef.current?.closest<HTMLElement>("[data-pi-dock]")
    if (!outer) return
    if (heightTimerRef.current != null) {
      window.clearTimeout(heightTimerRef.current)
      heightTimerRef.current = null
    }
    const reduceMotion = typeof window !== "undefined" && typeof window.matchMedia === "function" && window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (isStatic || reduceMotion) {
      outer.style.height = ""
      outer.style.transition = ""
      if (collapsed) outer.setAttribute("data-composer-collapsed", "")
      else outer.removeAttribute("data-composer-collapsed")
      return () => {
        outer.removeAttribute("data-composer-collapsed")
      }
    }
    if (collapsed) {
      const from = expandedHeightRef.current || Math.max(outer.getBoundingClientRect().height, 0)
      outer.style.transition = "none"
      outer.style.height = `${from}px`
      outer.setAttribute("data-composer-collapsed", "")
      // Force a style flush so the following transition starts from the expanded height.
      void outer.offsetHeight
      outer.style.transition = ""
      outer.style.height = "0px"
      heightTimerRef.current = window.setTimeout(() => {
        outer.style.height = ""
        heightTimerRef.current = null
      }, 200)
    } else {
      outer.style.transition = "none"
      outer.removeAttribute("data-composer-collapsed")
      outer.style.height = ""
      const target = outer.getBoundingClientRect().height
      expandedHeightRef.current = target > 0 ? target : expandedHeightRef.current
      if (target > 0) {
        outer.style.height = "0px"
        void outer.offsetHeight
        outer.style.transition = ""
        outer.style.height = `${target}px`
        heightTimerRef.current = window.setTimeout(() => {
          outer.style.height = ""
          heightTimerRef.current = null
        }, 200)
      } else {
        outer.style.transition = ""
      }
    }
    return () => {
      if (heightTimerRef.current != null) {
        window.clearTimeout(heightTimerRef.current)
        heightTimerRef.current = null
      }
      outer.removeAttribute("data-composer-collapsed")
      outer.style.height = ""
      outer.style.transition = ""
    }
  }, [collapsed, isStatic])
  const lazyNote = t("Not loaded; will load when you send the first message")
  const lazyShort = t("Not loaded")
  const lazyPlaceholder = t("Load when sending")
  const effectiveStatus =
    variant === "phone" &&
    !isStatic &&
    status?.note &&
    (status.note === lazyNote || status.note.endsWith(lazyNote) || status.note === lazyShort || status.note.endsWith(lazyShort))
      ? { ...status, note: undefined }
      : status
  const effectivePlaceholder =
    variant === "phone" && !isStatic && placeholder === lazyPlaceholder
      ? undefined
      : placeholder
  const showTray = !collapsed && !keyboardOpen && tray.length > 0
  const showStatus = !collapsed && !keyboardOpen && effectiveStatus != null
  // Suppress + / / / @ menus when blocked by approval; desktop model menu (modelOpen) remains available while phone picker is hidden
  const blocked = blockedBy === "approval"
  const collapsedPreview = draft?.trim() ? draft.trim().replace(/\s+/g, " ") : t("Continue typing…")
  // Collapse status row when keyboard is open and move the reason to the top line of the two-layer header (§1.6 D-02)
  const topNote = keyboardOpen ? effectiveStatus?.note : undefined
  const panelNode =
    panel == null ? null : !isStatic && onPanelClose ? (
      <TrayPanelHost dock={dockRef} onClose={onPanelClose}>
        {panel}
      </TrayPanelHost>
    ) : (
      <div data-slot="pi-tray-panel-anchor" className="absolute bottom-full left-0 z-(--cw-pi-z-popover) mb-2">
        {panel}
      </div>
    )
  return (
    <div
      ref={dockRef}
      data-slot="pi-composer-dock"
      data-state={state}
      data-collapsed={collapsed ? "" : undefined}
      data-pi-dock-limit={maxHeight}
      className={cn("relative flex min-w-0 flex-col", collapsed && "pointer-events-none absolute z-(--cw-pi-z-raised)", className)}
      style={
        collapsed
          ? { ...style, position: "absolute", left: 0, right: 0, bottom: 12, pointerEvents: "none" }
          : maxHeight != null
            ? { ...style, maxHeight }
            : style
      }
      {...rest}
    >
      {collapsed ? (
        <div className={cn("flex min-w-0 justify-end", limited && "shrink-0")}>
          <button
            type="button"
            data-pi-part="composer-collapsed"
            data-cw-id="pi-composer-collapsed"
            aria-label={t("Expand composer")}
            aria-expanded={false}
            onClick={isStatic ? undefined : onExpand}
            className={cn(
              "pointer-events-auto flex w-auto max-w-[min(200px,60vw)] min-w-0 shrink-0 items-center gap-1.5 rounded-full border border-solid border-(--cw-pi-hairline-strong) bg-(--cw-surface) text-left shadow-(--cw-shadow-float) transition-colors",
              variant === "phone" ? "h-8 px-3 text-[12.5px]" : "h-7 px-2.5 text-[12px]",
              draft?.trim() ? "text-(--cw-text)" : "text-(--cw-text-3)",
              !isStatic && "cursor-pointer hover:border-(--cw-border-strong) hover:text-(--cw-text)",
            )}
          >
            <Pencil size={13} strokeWidth={1.7} aria-hidden className="shrink-0 text-(--cw-text-3)" />
            <span className="min-w-0 flex-1 truncate">{collapsedPreview}</span>
            <ChevronUp size={14} strokeWidth={1.7} aria-hidden className="shrink-0 text-(--cw-text-3)" />
          </button>
        </div>
      ) : (
        <>
          {/* P5: container always mounts ApprovalContainer (renders nothing when empty): empty:hidden avoids leaving an 8px gap */}
          {/* P6.3: when phone height is capped, only the approval region shrinks (min-h-0, card is an overflow-hidden flex column scrolling internally) */}
          {approval != null && <div className={cn("mb-2 min-w-0 empty:hidden", limited && "flex min-h-0 flex-col")}>{approval}</div>}
          {taskNotice && !keyboardOpen && (
            <div role="status" className="mb-1.5 shrink-0 px-1 text-(length:--cw-text-sm) text-(--cw-pi-warning)">{taskNotice}</div>
          )}
          {showTray && (
            <div className={cn("relative mb-[7px] min-w-0", limited && "shrink-0")}>
              {panelNode}
              <PiTray
                variant={variant}
                items={tray}
                static={isStatic}
                onItemClick={onTrayItem}
              />
            </div>
          )}
          <div className={cn("relative min-w-0", limited && "shrink-0")}>
            {!showTray && panelNode}
            {voiceBanner != null && menu == null && (
              <div
                data-slot="pi-composer-voice-banner"
                className="pointer-events-none absolute inset-x-0 bottom-full z-(--cw-pi-z-popover) mb-2 flex justify-center px-2"
              >
                {voiceBanner}
              </div>
            )}
            {menu != null && (!blocked || modelOpen) && (
              <div data-slot="pi-composer-menu-anchor" className="absolute inset-x-0 bottom-full z-(--cw-pi-z-popover) mb-2">
                {menu}
              </div>
            )}
            <PiFollowUpComposer
              variant={variant}
              state={state}
              draft={draft}
              images={images}
              mentions={mentions}
              model={model}
              layered={layered || keyboardOpen}
              placeholder={effectivePlaceholder}
              caret={caret}
              modelOpen={modelOpen}
              plusOpen={plusOpen}
              blockedBy={blockedBy}
              voiceSlot={voiceSlot}
              topNote={topNote}
              static={isStatic}
              onDraftChange={onDraftChange}
              sendBlocked={sendBlocked}
              onSend={onSend}
              onStop={onStop}
              plusMenu={plusMenu}
              onPlusOpenChange={onPlusOpenChange}
              modelMenu={modelMenu}
              onModelOpenChange={onModelOpenChange}
              menusAsSheet={variant === "phone" && !keyboardOpen}
              slashGroups={slashGroups}
              onSlashCommand={onSlashCommand}
              mentionPool={mentionPool}
              onMentionsChange={onMentionsChange}
              onRemoveImage={onRemoveImage}
              onImportFiles={onImportFiles}
              onHistoryKey={onHistoryKey}
            />
          </div>
          {showStatus && effectiveStatus && (
            <PiComposerStatusRow
              variant={variant}
              status={effectiveStatus}
              model={model}
              modelOpen={modelOpen}
              onModelOpenChange={onModelOpenChange}
              modelMenu={modelMenu}
              menusAsSheet={variant === "phone" && !keyboardOpen}
              modelDisabled={state === "S7"}
              hideModel={variant === "phone" && (state === "S7" || blockedBy === "approval")}
              trailing={statusTrailing}
              className={cn("mt-1", limited && "shrink-0")}
              static={isStatic}
            />
          )}
        </>
      )}
      {!isStatic && <PiTurnAnnouncer running={!!status?.running} error={!!status?.turnError} />}
      <PiScrollDownFloat
        variant={variant}
        show={!keyboardOpen && !!scrollDown}
        newCount={newCount}
        static={isStatic}
        onScrollDown={onScrollDown}
      />
    </div>
  )
}
