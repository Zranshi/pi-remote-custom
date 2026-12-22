// Regression: long unbroken tokens must wrap in chat prose instead of widening the transcript scroller.
// On phones a horizontally scrollable transcript makes vertical swipes pan sideways into blank space.
import test from "node:test"
import assert from "node:assert/strict"
import fs from "node:fs"

const read = (p) => fs.readFileSync(new URL(`../${p}`, import.meta.url), "utf8")
const strip = (s) => s.replace(/\/\*[\s\S]*?\*\//g, "").replace(/(^|[^:"'`\\])\/\/.*$/gm, "$1")

test("agent prose wraps long words anywhere at the root", () => {
  const src = strip(read("ui/src/components/kit/stream/AgentProse.tsx"))
  assert.match(src, /<div className=\{cn\(STREAM_TEXT, STREAM_INSET, STREAM_FG, "min-w-0 \[overflow-wrap:anywhere\]", PROSE, className\)\}/)
})

test("user messages and stream status lines wrap long tokens", () => {
  const user = strip(read("ui/src/components/pi/conversation/PiTurnParts.tsx"))
  assert.match(user, /className="min-w-0 whitespace-pre-wrap \[overflow-wrap:anywhere\]"/)
  const lines = strip(read("ui/src/components/pi/conversation/PiStreamLines.tsx"))
  assert.match(lines, /<span className="min-w-0 \[overflow-wrap:anywhere\]">/)
  assert.match(lines, /cn\("min-w-0 \[overflow-wrap:anywhere\]", T_SECONDARY\)/)
})

test("phone and desktop transcript scrollers clip accidental horizontal overflow", () => {
  const phone = strip(read("ui/src/components/pi/shared/PiShell.tsx"))
  assert.match(phone, /data-pi-scroller=""\s+className="absolute inset-0 overflow-x-hidden overflow-y-auto overscroll-contain/)
  const desktop = strip(read("ui/src/components/kit/stream/ChatColumn.tsx"))
  assert.match(desktop, /data-cw-scroller=""\s+className="absolute inset-0 overflow-x-hidden overflow-y-auto overscroll-contain/)
})

test("prose tables and citation pills stay within the column", () => {
  const prose = strip(read("ui/src/components/pi/conversation/PiProse.tsx"))
  assert.match(prose, /const TABLE_WRAP = "my-\(--cw-space-2-5\) overflow-x-auto"/)
  assert.match(prose, /className=\{cn\(TABLE_WRAP, "max-w-full"\)\}/)
  assert.match(prose, /<span className="min-w-0 max-w-full truncate">/)
})
