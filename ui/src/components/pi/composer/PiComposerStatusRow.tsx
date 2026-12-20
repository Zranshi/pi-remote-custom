import { useEffect, useRef, useState, type ComponentProps, type ReactNode } from "react"
import { MENU_ROW_HL_HOVER, MenuItem, MenuSurface } from "@/components/kit"
import { PiSpinner } from "@/components/pi/shared/PiSpinner"
import { Check, GitBranch } from "@/components/kit/icons"
import { PiContextRing, PiCopyField } from "@/components/pi/shared"
import { usePiMenuSurface, usePiStatic } from "@/components/pi/shared/layers"
import { cn } from "@/lib/utils"
import { turnEndAnnouncement } from "@/pi/model/composerInput"
import { DELIVERY_LABEL } from "./options"
import { PiComposerModelSelector } from "./PiComposerModelSelector"
import { C_ERROR, C_SECONDARY, menuRowH, ROW_FOCUS, rowText, type CVariant } from "./styles"
import { translate as __piT } from "../../../i18n/index.ts"

/** Data for the status row below the composer (design §6.4 PiStatusRowData, cross-lane contract: optional fields only) */
export interface PiStatusRowData {
  /** Deprecated/ignored: device platform label ("This Mac" etc.) is no longer displayed in the status row */
  device?: string
  /** Git branch (get_git_branch, shown when present; null = none) */
  branch?: string | null
  /** Deprecated/ignored: delivery is fixed to steer; no selector is displayed */
  delivery?: "steer" | "follow_up" | null
  /** Small trailing Spinner (while running) */
  running?: boolean
  /** Context usage: always shown at the trailing edge as ring + percent when trusted (tone turns warn >= 70%, error >= 90%) */
  context?: { percent: number; trusted: boolean } | null
  /** Explanatory note: "ThinkPad disconnected · run attach on desktop", "Not loaded", "Too long, max 100000 chars" */
  note?: string
  tone?: "default" | "warn" | "error"
  /**
   * v1.3 (R2-M-11, design §4.7): whether the note segment is a live region, default true. false = visual only, no role="status"
   * (PiStatusLine announces connection state when visible, avoiding duplicate announcements). Style unchanged.
   */
  live?: boolean
  /** Copyable command (attach command, etc.): renders a PiCopyField row below the status row */
  copy?: string
  /** v1.2 (K08) extension statuses: max 2 segments, 24 chars each, gray text on right; hidden on phone when note is present */
  extra?: string[]
  /** P4 (design §4.7): previous turn ended with an error. Turn announcer reads "This turn failed" (otherwise "Turn complete") */
  turnError?: boolean
}

/** Context ring tone escalation threshold (ring itself is always visible; PiContextRing switches to warn tone at this percent) */
export const CONTEXT_WARN_PERCENT = 70

/** K08 extension statuses cap: max 2 segments, 24 chars each (truncate with "..." beyond) */
export const STATUS_EXTRA_MAX = 2
export const STATUS_EXTRA_CHARS = 24
export function statusExtraOf(extra: string[] | undefined): string[] {
  return (extra ?? [])
    .map((s) => s.trim())
    .filter((s) => s.length > 0)
    .slice(0, STATUS_EXTRA_MAX)
    .map((s) => {
      const chars = Array.from(s)
      return chars.length > STATUS_EXTRA_CHARS ? `${chars.slice(0, STATUS_EXTRA_CHARS - 1).join("")}…` : s
    })
}

export interface PiComposerStatusRowProps extends Omit<ComponentProps<"div">, "children"> {
  variant: CVariant
  status: PiStatusRowData
  /** Model + reasoning-level selector (moved below the composer into the status row) */
  model?: { name: string; thinking: string; provider?: string; modelId?: string } | null
  modelOpen?: boolean
  onModelOpenChange?: (open: boolean) => void
  modelMenu?: ReactNode
  /** Phone: model menu opens as a bottom sheet (keyboard closed) */
  menusAsSheet?: boolean
  modelDisabled?: boolean
  hideModel?: boolean
  /** Trailing extra content */
  trailing?: ReactNode
  /** P4: true = static mode; defaults to PiStaticContext */
  static?: boolean
}

/**
 * Status row below composer (design §1.6, §5): left model selector · branch → note; right warning ring / Spinner.
 * Desktop height 28, phone height 32. Delivery mode selector removed: messages always insert into current turn.
 * Renders PiCopyField (shared) on a new line below when copy is set.
 * Mirrors ch4/ComposerStatusRow layout (icon + gray text, 12px gaps) with Pi own copy and segments.
 * Live regions (§4.7): note sets role="status" per status.live; turn-end announcer is PiTurnAnnouncer (always mounted in dock).
 */
export function PiComposerStatusRow({
  variant,
  status,
  model,
  modelOpen,
  onModelOpenChange,
  modelMenu,
  menusAsSheet,
  modelDisabled,
  hideModel,
  trailing,
  static: staticProp,
  className,
  ...rest
}: PiComposerStatusRowProps) {
  const isStatic = usePiStatic(staticProp)
  const phone = variant === "phone"
  const text = phone ? "text-[13px]" : "text-(length:--cw-text-sm)"
  const { running, note, tone = "default", context, copy, live = true } = status
  // §1.6 D-02: phone with note shows only note (no device / branch); desktop shows "note · device · branch"
  const branch = phone && note ? undefined : status.branch
  // K08: extension statuses max 2 segments, 24 chars each; hidden on phone when note is present
  const extra = phone && note ? [] : statusExtraOf(status.extra)
  // Context usage is always visible (ring + percent) whenever the window is trusted; tone escalates at 70% / 90% inside PiContextRing.
  const ring =
    context != null && context.trusted && typeof context.percent === "number" ? (
      <PiContextRing percent={context.percent} trusted showLabel size={phone ? 16 : 14} className={C_SECONDARY} />
    ) : null
  const showModel = model != null && !hideModel
  const hasVisibleContent = Boolean(showModel || note || branch || extra.length > 0 || trailing || ring || running || copy != null)
  if (phone && !isStatic && !hasVisibleContent) return null
  const row = (
    <div
      data-slot="pi-composer-status-row"
      data-tone={tone}
      className={cn(
        "flex min-w-0 items-center gap-3 pr-1",
        // Left indent = the composer capsule's radius: the capsule is a full pill
        // (--cw-radius-composer 9999px), so its left arc ends half a capsule height
        // from its left edge, and the row's first letter aligns with that point.
        // Desktop capsule height is --cw-composer-min-h; the phone capsule's
        // min-height is 52px (PiFollowUpComposer), so its radius is 26px.
        phone ? "h-8 pl-[26px]" : "h-7 pl-[calc(var(--cw-composer-min-h)/2)]",
        text,
        copy == null && className,
      )}
      {...(copy == null ? rest : {})}
    >
      {showModel && (
        <span data-slot="pi-composer-status-model" className="inline-flex min-w-0 shrink items-center">
          <PiComposerModelSelector
            variant={variant}
            model={model}
            open={modelOpen}
            onOpenChange={onModelOpenChange}
            menu={modelMenu}
            menusAsSheet={menusAsSheet}
            disabled={modelDisabled}
            static={isStatic}
            hideModel={hideModel}
          />
        </span>
      )}
      {note && (
        <span
          role={live ? "status" : undefined}
          data-slot="pi-composer-status-note"
          className={cn(
            "inline-flex min-w-0 items-center gap-1",
            tone === "error" ? C_ERROR : tone === "warn" ? "text-(--cw-text-2)" : C_SECONDARY,
          )}
        >
          <span className="min-w-0 truncate">{note}</span>
        </span>
      )}
      {branch && (
        <span className={cn("inline-flex min-w-0 shrink items-center gap-1 overflow-hidden whitespace-nowrap", C_SECONDARY)}>
          {note && <span aria-hidden>·</span>}
          <span className="inline-flex min-w-0 items-center gap-1">
            <GitBranch aria-hidden strokeWidth={1.5} className="size-3 shrink-0" />
            <span className="min-w-0 truncate">{branch}</span>
          </span>
        </span>
      )}
      {extra.length > 0 && (
        // Right-aligned; when narrow, extra truncates first (device · branch on left takes priority); single span enables truncate
        <span
          data-slot="pi-composer-status-extra"
          className={cn("ml-auto min-w-0 shrink-[4] truncate whitespace-nowrap", C_SECONDARY)}
        >
          {extra.join(" · ")}
        </span>
      )}
      <span className={cn("inline-flex shrink-0 items-center gap-2", extra.length === 0 && "ml-auto")}>
        {trailing}
        {ring}
        {running && <PiSpinner size={phone ? 14 : 12} label={__piT("Running")} />}
      </span>
    </div>
  )
  if (copy == null) return row
  return (
    <div data-slot="pi-composer-status" className={cn("flex min-w-0 flex-col gap-1", className)} {...rest}>
      {row}
      <PiCopyField value={copy} />
    </div>
  )
}

/**
 * Turn-end announcer (design §4.7, P4): persistent, visually hidden polite region, separate from note and unaffected by status.live.
 * Announces once when running flips true → false ("Turn complete", or "This turn failed" on error); clears on next turn start so repeats still announce.
 * Streaming text, running rows, and countdowns do not go here. Not mounted in static gallery (no turn-end events).
 */
export function PiTurnAnnouncer({ running, error = false }: { running: boolean; error?: boolean }) {
  const [text, setText] = useState("")
  const prev = useRef<boolean | null>(null)
  useEffect(() => {
    const next = turnEndAnnouncement(prev.current, running, error)
    prev.current = running
    if (next !== null) setText(next)
  }, [running, error])
  return (
    <span role="status" aria-live="polite" data-slot="pi-composer-turn-live" className="sr-only">
      {text}
    </span>
  )
}

/**
 * Two delivery menu items (P4): inside PiMenu they render as Radix dropdown items (↑↓ move focus, Enter selects and closes);
 * bare (phone sheet content) renders two clickable radio rows; caller closes the sheet on selection.
 */
export function PiDeliveryOptions({
  variant,
  value,
  onValueChange,
  bare,
}: {
  variant: CVariant
  value: "steer" | "follow_up"
  onValueChange?: (value: "steer" | "follow_up") => void
  bare?: boolean
}) {
  const surface = usePiMenuSurface()
  const options = ["steer", "follow_up"] as const
  if (bare) {
    const t = rowText(variant)
    return (
      <div data-slot="pi-delivery-menu" role="menu" aria-label={__piT("Delivery mode")} className="flex flex-col">
        {options.map((v) => (
          <button
            key={v}
            type="button"
            role="menuitemradio"
            aria-checked={v === value}
            onClick={() => onValueChange?.(v)}
            className={cn(
              "flex w-full items-center justify-between rounded-[var(--cw-menu-item-radius,6px)] px-3 text-left text-(--cw-text)",
              MENU_ROW_HL_HOVER,
              ROW_FOCUS,
              menuRowH(variant),
              t.main,
            )}
          >
            {DELIVERY_LABEL[v]}
            {v === value && <Check aria-hidden strokeWidth={1.75} className="size-[18px] shrink-0 text-(--cw-text)" />}
          </button>
        ))}
      </div>
    )
  }
  return (
    <MenuSurface {...surface} data-slot="pi-delivery-menu" aria-label={__piT("Delivery mode")} className="w-[200px]">
      {options.map((v) => (
        <MenuItem key={v} role="menuitemradio" aria-checked={v === value} checked={v === value} onSelect={() => onValueChange?.(v)}>
          {DELIVERY_LABEL[v]}
        </MenuItem>
      ))}
    </MenuSurface>
  )
}
