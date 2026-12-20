// Reading-mode composer collapse: scrolling up into history tucks the composer into a compact pill
// on desktop and phone; tapping expands (no focus) and reaching the bottom does not auto-expand.
import test from "node:test"
import assert from "node:assert/strict"
import fs from "node:fs"
import { composerCollapsedOf, PI_COMPOSER_COLLAPSE_AWAY_PX, PI_COMPOSER_EXPAND_AWAY_PX, scrollAwayPxOf } from "../ui/src/pi/model/composerCollapse.ts"
import { trayItemsOf } from "../ui/src/pi/model/tray.ts"

const read = (p) => fs.readFileSync(new URL(`../${p}`, import.meta.url), "utf8")

const base = {
  farUp: true,
  manuallyExpanded: false,
  keyboardOpen: false,
  blockedByApproval: false,
  voiceBusy: false,
  overlayOpen: false,
  isStatic: false,
}

test("composerCollapsedOf: collapses only when scrolled far up and no guard is active", () => {
  assert.equal(PI_COMPOSER_COLLAPSE_AWAY_PX, 120)
  assert.equal(PI_COMPOSER_EXPAND_AWAY_PX, 40)
  assert.equal(composerCollapsedOf(base), true)
  for (const patch of [
    { farUp: false },
    { manuallyExpanded: true },
    { keyboardOpen: true },
    { blockedByApproval: true },
    { voiceBusy: true },
    { overlayOpen: true },
    { isStatic: true },
  ]) {
    assert.equal(composerCollapsedOf({ ...base, ...patch }), false, JSON.stringify(patch))
  }
})

test("scrollAwayPxOf: distance from bottom clamps negative/NaN to 0", () => {
  assert.equal(scrollAwayPxOf({ scrollHeight: 2000, scrollTop: 1000, clientHeight: 800 }), 200)
  assert.equal(scrollAwayPxOf({ scrollHeight: 2000, scrollTop: 1300, clientHeight: 800 }), 0)
  assert.equal(scrollAwayPxOf({ scrollHeight: 2000, scrollTop: 1200, clientHeight: 800 }), 0)
  assert.equal(scrollAwayPxOf({ scrollHeight: Number.NaN, scrollTop: 0, clientHeight: 0 }), 0)
})

test("running terminal commands never produce a Terminal tray pill", () => {
  assert.deepEqual(trayItemsOf({ linkOk: true, deviceOnline: true, terminals: [{ state: "running" }] }), [])
  assert.deepEqual(trayItemsOf({ linkOk: true, deviceOnline: true, terminals: [{ state: "running" }, { state: "running" }] }), [])
})

test("PiComposerDock renders a small floating collapsed pill and keeps the floating scroll-down control", () => {
  const src = read("ui/src/components/pi/composer/PiComposerDock.tsx")
  assert.match(src, /data-pi-part="composer-collapsed"/)
  assert.match(src, /aria-label=\{t\("Expand composer"\)\}/)
  assert.match(src, /collapsedPreview/)
  assert.doesNotMatch(src, /focusRequest/)
  assert.match(src, /<PiScrollDownFloat/)
  // compact pill replaces tray/composer/status while collapsed
  assert.match(src, /const showTray = !collapsed && !keyboardOpen/)
  assert.match(src, /const showStatus = !collapsed && !keyboardOpen/)
  // floating narrow pill, not a full-width row
  assert.match(src, /position: "absolute"/)
  assert.match(src, /bottom: 12/)
  assert.match(src, /justify-end/)
  assert.match(src, /max-w-\[min\(200px,60vw\)\]/)
  assert.match(src, /h-8 px-3 text-\[12\.5px\]/)
  assert.match(src, /h-7 px-2\.5 text-\[12px\]/)
  assert.match(src, /outer\.setAttribute\("data-composer-collapsed", ""\)/)
  const css = read("ui/src/components/pi/shared/pi-theme.css")
  assert.match(css, /\[data-pi-dock\]\[data-composer-collapsed\] \{/)
  assert.match(css, /transition: height 180ms/)
  assert.match(css, /\[data-pi-dock\]\[data-composer-collapsed\] > \*/)
  assert.match(css, /display: none !important/)
  const shell = read("ui/src/components/pi/shared/PiShell.tsx")
  assert.match(shell, /className="relative mx-auto w-full max-w-\(--cw-pi-chat-w\)">\{dock\}/)
})

test("expanding the collapsed composer does not focus the textarea", () => {
  const follow = read("ui/src/components/pi/composer/PiFollowUpComposer.tsx")
  assert.doesNotMatch(follow, /focusRequest/)
  const container = read("ui/src/pi/containers/ComposerContainer.tsx")
  assert.doesNotMatch(container, /composerFocusRequest/)
  assert.match(container, /const expandComposer = \(\) => \{\n    \/\/ Expand only: do not focus the textarea or open the keyboard\.\n    setComposerManuallyExpanded\(true\)/)
})

test("ComposerContainer wires reading-mode collapse with guards; pill expands without focus; no bottom auto-expand", () => {
  const src = read("ui/src/pi/containers/ComposerContainer.tsx")
  assert.match(src, /desiredComposerCollapsed = composerCollapsedOf\(\{/)
  assert.match(src, /blockedByApproval: ui\.blockedBy === "approval"/)
  assert.match(src, /voiceBusy: dictation\.listening \|\| dictation\.transcribing/)
  assert.doesNotMatch(src, /if \(!stick\.scrollDown\) setComposerManuallyExpanded\(false\)/)
  assert.match(src, /piTranscriptStick\.onScrollUp\(\(\) => setComposerManuallyExpanded\(false\)\)/)
  assert.match(src, /collapsed=\{composerCollapsed\}/)
  assert.match(src, /onExpand=\{expandComposer\}/)
  assert.doesNotMatch(src, /focusRequest/)
  // terminal tray input removed
  assert.doesNotMatch(src, /terminals: liveOnline \? relay\.terminalItems/)
  assert.doesNotMatch(src, /kind !== "terminal"/)
})

test("PiTranscript reports farUp threshold to the shared stick store", () => {
  const src = read("ui/src/components/pi/conversation/PiTranscript.tsx")
  assert.match(src, /const away = scrollAwayPxOf\(scroller\)/)
  assert.match(src, /!farUpRef\.current && movedUp && away >= PI_COMPOSER_COLLAPSE_AWAY_PX/)
  assert.doesNotMatch(src, /movedDown|PI_COMPOSER_EXPAND_AWAY_PX/)
  assert.match(src, /farUp \}/)
  assert.match(src, /movedUp && farUpRef\.current && away >= PI_COMPOSER_COLLAPSE_AWAY_PX\) piTranscriptStick\.notifyScrollUp\(\)/)
  const hook = read("ui/src/pi/hooks/useTranscriptStick.ts")
  assert.match(hook, /farUp: boolean/)
  assert.match(hook, /farUp: s\.farUp/)
  assert.match(hook, /scrollDown: !s\.atBottom/)
  assert.match(hook, /const farUp = next\.farUp === true/)
  assert.match(hook, /onScrollUp\(fn: \(\) => void\)/)
  assert.match(hook, /notifyScrollUp\(\): void/)
})
