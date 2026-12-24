import { useEffect, useState } from "react"
import type { PiDeviceFrame } from "@/components/pi/shared/frame"
import type { PiLayout } from "@/components/pi/shared/viewport"
import { useMobileViewport } from "@/mobile/useMobileViewport"
import {
  getPiWindowMetricsPlugin,
  readWebWindowMetricsSnapshot,
  sanitizeWindowMetricsSnapshot,
  WINDOW_METRICS_CHANGE_EVENT,
  type PiWindowMetricsListenerHandle,
} from "@/platform/windowMetrics"
import { isIosNative } from "@/relay/relayEndpoint"
import { useDesktop } from "@/shell/breakpoints"

export interface PiDevice {
  /** >= 768 uses desktop shell (shell/breakpoints.ts isDesktop); <= 767 uses phone shell (tablet form factors handled via useFormFactor). */
  desktop: boolean
  /** Component viewport (PiLayout: desktop / phone layout) */
  viewport: PiLayout
  /** Passed to PiRoot.device: keyboard state and visual viewport geometry */
  frame: PiDeviceFrame
}

interface IosKeyboardFrame {
  /** Full logical window height from the native controller view (unaffected by keyboard resize). */
  height: number
  /** Keyboard overlap with the controller view in CSS pixels. */
  insetBottom: number
}

const CLOSED_IOS_KEYBOARD: IosKeyboardFrame = { height: 0, insetBottom: 0 }

/**
 * Native iOS WKWebView keeps its layout/visual viewport unchanged when Capacitor Keyboard is in `body` resize mode,
 * so focusin + visualViewport shrink detection alone never flips keyboard mode on. PiBridgeViewController already
 * computes the exact keyboard overlap and emits it through PiWindowMetrics; mirror that inset here as the
 * authoritative iOS keyboard signal for phone layout.
 */
function useIosKeyboardFrame(enabled: boolean): IosKeyboardFrame {
  const [frame, setFrame] = useState<IosKeyboardFrame>(CLOSED_IOS_KEYBOARD)
  useEffect(() => {
    if (!enabled || typeof window === "undefined" || !isIosNative()) {
      setFrame(CLOSED_IOS_KEYBOARD)
      return
    }
    const plugin = getPiWindowMetricsPlugin()
    if (!plugin) return
    let disposed = false
    let handle: PiWindowMetricsListenerHandle | null = null
    const fallback = readWebWindowMetricsSnapshot()
    const apply = (raw: unknown) => {
      if (disposed) return
      const snap = sanitizeWindowMetricsSnapshot(raw, fallback)
      if (snap.platform !== "ios") return
      const next = { height: snap.height, insetBottom: snap.keyboardInsetBottom }
      setFrame((prev) => (prev.height === next.height && prev.insetBottom === next.insetBottom ? prev : next))
    }
    void Promise.resolve(plugin.getMetrics()).then(apply).catch(() => undefined)
    if (typeof plugin.addListener === "function") {
      void Promise.resolve(plugin.addListener(WINDOW_METRICS_CHANGE_EVENT, apply))
        .then((nextHandle) => {
          if (disposed) void Promise.resolve(nextHandle?.remove?.()).catch(() => undefined)
          else handle = nextHandle
        })
        .catch(() => undefined)
    }
    return () => {
      disposed = true
      if (handle) void Promise.resolve(handle.remove()).catch(() => undefined)
    }
  }, [enabled])
  return frame
}

/**
 * Product-mode viewport (P6.1, design sections 4.2 / 4.5): layout follows useDesktop() (768px breakpoint); keyboard and visual viewport follow useMobileViewport
 * (focusin + visualViewport resize/scroll; enters on shrink >= 120 or ratio <= 0.82, exits after delta <= 48 for 120ms or blur).
 * On native iOS, PiWindowMetrics.keyboardInsetBottom is merged in as the authoritative keyboard height because Capacitor's
 * body-resize mode leaves WKWebView's visual viewport unchanged; height becomes the visible area above the keyboard and
 * geometry derives --cw-pi-keyboard-h from layoutHeight - height.
 * Called once each by PiApp and dev route device mode (#/live, #/play with vp=device). Keyboard is always closed on desktop.
 */
export function usePiDevice(): PiDevice {
  const desktop = useDesktop()
  const vp = useMobileViewport()
  const iosKeyboard = useIosKeyboardFrame(!desktop)
  const nativeKeyboardOpen = !desktop && iosKeyboard.insetBottom > 0
  const keyboard = !desktop && (vp.keyboard || nativeKeyboardOpen)
  const layoutHeight = typeof window === "undefined" ? vp.height : Math.round(window.innerHeight)
  let height = vp.height
  let offsetTop = keyboard ? vp.offsetTop : 0
  if (nativeKeyboardOpen) {
    const fullHeight = iosKeyboard.height > 0 ? iosKeyboard.height : layoutHeight
    height = Math.max(0, fullHeight - iosKeyboard.insetBottom)
    offsetTop = 0
  }
  return {
    desktop,
    viewport: desktop ? "desktop" : "phone",
    frame: {
      keyboard,
      height,
      offsetTop,
      layoutHeight,
    },
  }
}
