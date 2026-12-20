import type { ReactNode } from "react"
import { TextSelector } from "@/components/kit"
import { ChevronDown } from "@/components/kit/icons"
import { usePiControllableOpen, usePiStatic } from "@/components/pi/shared/layers"
import { cn } from "@/lib/utils"
import { PiCMenu } from "./PiCMenu"
import { ProviderIcon } from "./ProviderIcon"
import { TOUCH_44_SELECTOR } from "./styles"
import { tpl } from "../../../i18n/index.ts"

const C_SECONDARY_LABEL = cn(
  "[&>[data-slot=text-selector-label]]:text-[color:var(--cw-pi-text-secondary,var(--cw-text-3))] [&>[data-slot=text-selector-detail]]:text-[color:var(--cw-pi-text-secondary,var(--cw-text-3))]",
  "hover:[&>[data-slot^=text-selector-]]:text-(--cw-text-2) [&:is([data-state=open],[data-open],[data-forced=hover],[data-forced=pressed])>[data-slot^=text-selector-]]:text-(--cw-text-2)",
)

export interface PiComposerModelSelectorProps {
  variant: "desktop" | "phone"
  model: { name: string; thinking: string; provider?: string; modelId?: string }
  open?: boolean
  onOpenChange?: (open: boolean) => void
  /** Menu content: desktop anchored menu here; phone keyboard-open popover is rendered by PiFollowUpComposer */
  menu?: ReactNode
  /** Phone: menus open as a bottom sheet (keyboard closed) instead of an anchored popover */
  menusAsSheet?: boolean
  disabled?: boolean
  static?: boolean
  hideModel?: boolean
}

/**
 * Model + thinking-level selector shown in the status row below the composer.
 * Keeps the existing menu wiring: desktop uses an anchored PiCMenu, phone toggles the
 * container sheet (keyboard closed) or the popover rendered by PiFollowUpComposer (keyboard open).
 */
export function PiComposerModelSelector({
  variant,
  model,
  open,
  onOpenChange,
  menu,
  menusAsSheet = false,
  disabled = false,
  static: staticProp,
  hideModel = false,
}: PiComposerModelSelectorProps) {
  const isStatic = usePiStatic(staticProp)
  const phone = variant === "phone"
  const [isOpen, setOpen] = usePiControllableOpen(isStatic ? undefined : open, onOpenChange)
  if (hideModel) return null
  const pressed = isStatic ? open : isOpen
  const popover = phone && !menusAsSheet
  const keepFocus = popover ? { onPointerDown: (event: { preventDefault(): void }) => event.preventDefault(), onMouseDown: (event: { preventDefault(): void }) => event.preventDefault() } : {}
  const detail = model.thinking ? `· ${model.thinking}` : undefined
  const ariaLabel = model.thinking ? tpl`Model ${model.name}, reasoning level ${model.thinking}, switch model` : tpl`Model ${model.name}, switch model`
  const title = model.thinking ? `${model.name} · ${model.thinking}` : model.name

  const trigger = phone ? (
    <button
      type="button"
      data-cw-id="pi-composer-model"
      aria-label={ariaLabel}
      title={title}
      aria-haspopup={!isStatic && menusAsSheet ? "dialog" : "menu"}
      aria-expanded={pressed ? true : false}
      data-open={pressed ? "" : undefined}
      disabled={disabled}
      className={cn(
        "inline-flex min-w-0 max-w-full items-center gap-1 rounded-(--cw-radius-xs) border-0 bg-transparent p-0 text-[13px] leading-(--cw-leading-tight) text-(--cw-text) transition-colors",
        "disabled:opacity-45",
        TOUCH_44_SELECTOR,
      )}
      onClick={!isStatic && !disabled ? () => setOpen(!isOpen) : undefined}
      {...keepFocus}
    >
      <ProviderIcon provider={model.provider} model={model.modelId || model.name} size={14} className="shrink-0" />
      <span data-slot="pi-composer-model-label" className="min-w-0 truncate font-medium text-(--cw-text-2)">
        {model.name}
      </span>
      {detail && (
        <span data-slot="pi-composer-model-detail" className="min-w-0 truncate text-(--cw-text-3)">
          {detail}
        </span>
      )}
      <ChevronDown aria-hidden size={12} strokeWidth={2} className="shrink-0 text-(--cw-text-3)" />
    </button>
  ) : (
    <TextSelector
      data-cw-id="pi-composer-model"
      tone="secondary"
      size="md"
      icon={<ProviderIcon provider={model.provider} model={model.modelId || model.name} size={14} className="shrink-0" />}
      label={model.name}
      detail={detail}
      title={title}
      aria-label={ariaLabel}
      aria-haspopup={!isStatic && menusAsSheet ? "dialog" : "menu"}
      aria-expanded={pressed ? true : false}
      open={pressed}
      disabled={disabled}
      className={cn("min-w-0 max-w-[220px]", C_SECONDARY_LABEL)}
      onClick={!isStatic && !disabled && (menusAsSheet || menu == null) ? () => setOpen(!isOpen) : undefined}
      {...keepFocus}
    />
  )

  if (!isStatic && !phone && !menusAsSheet && menu != null && !disabled) {
    return (
      <PiCMenu trigger={trigger} open={isOpen} onOpenChange={setOpen} side="top" align="start" sideOffset={6}>
        {menu}
      </PiCMenu>
    )
  }
  return trigger
}
