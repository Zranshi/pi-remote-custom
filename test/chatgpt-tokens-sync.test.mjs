import test from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { spawnSync } from "node:child_process"
import { fileURLToPath } from "node:url"
import path from "node:path"

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..")
const tokens = JSON.parse(readFileSync(path.join(ROOT, "design", "chatgpt-tokens.json"), "utf8"))

test("shared ChatGPT tokens: generated CSS and Swift are in sync with the JSON source", () => {
  const res = spawnSync(process.execPath, [path.join(ROOT, "scripts", "generate-chatgpt-tokens.mjs"), "--check"], {
    cwd: ROOT,
    encoding: "utf8",
  })
  assert.equal(res.status, 0, `${res.stdout}\n${res.stderr}`)
})

test("shared ChatGPT tokens: radius system stays at 12px cards / 8px small controls", () => {
  assert.equal(tokens.radius.card, 12)
  assert.equal(tokens.radius.control, 12)
  assert.equal(tokens.radius.small, 8)
  const css = readFileSync(path.join(ROOT, "ui", "src", "pi", "styles", "chatgpt-tokens.css"), "utf8")
  assert.match(css, /--pi-gpt-radius-card:\s*12px;/)
  assert.match(css, /--pi-gpt-radius-small:\s*8px;/)
  assert.match(css, /--pi-gpt-color-canvas:\s*#FFFFFF;/i)
  assert.match(css, /--pi-gpt-color-canvas:\s*#000000;/i)
  assert.match(css, /--pi-gpt-color-user-bubble:\s*#2F2F2F;/i)
  const swift = readFileSync(path.join(ROOT, "ios-native", "PiRemoteNative", "Theme", "PiTokens.generated.swift"), "utf8")
  assert.match(swift, /static let radiusCard: CGFloat = 12/)
  assert.match(swift, /static let radiusSmall: CGFloat = 8/)
  assert.match(swift, /canvas: Color\(hex: "#FFFFFF"\)/)
  assert.match(swift, /canvas: Color\(hex: "#000000"\)/)
})
