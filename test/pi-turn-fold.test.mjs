import test from "node:test";
import assert from "node:assert/strict";
import { finalReportItemOf, foldToolName, foldedProcessItems, persistentItemsAfterFinalReport, persistentItemsBeforeFinalReport, persistentItemsOf, turnFoldOf, visibleTextItems } from "../ui/src/components/pi/conversation/turnFold.ts";
import { splitTurns } from "../ui/src/components/pi/conversation/turns.ts";

const user = (key, text = "hi") => ({ kind: "user", key, text, images: [] });
const assistant = (key, blocks, extra = {}) => ({ kind: "assistant", key, blocks, ...extra });
const text = (value) => ({ kind: "text", text: value });
const thinking = (value) => ({ kind: "thinking", text: value });
const tool = (id, name, state = "output-available") => ({ kind: "tool", id, name, argsText: "{}", outputText: "", state });

test("foldToolName normalizes built-in tool variants", () => {
  assert.equal(foldToolName("PowerShell"), "bash");
  assert.equal(foldToolName("read_file"), "read");
  assert.equal(foldToolName("multi_edit"), "edit");
  assert.equal(foldToolName("write_file"), "write");
  assert.equal(foldToolName("mcp__server__search"), "mcp__server__search");
});

test("turnFoldOf counts calls, per-kind counts, thinking, failures, and process presence", () => {
  const turn = splitTurns([
    user("u1"),
    assistant("a1", [
      thinking("plan"),
      text("checking files"),
      tool("t1", "read"),
      tool("t2", "bash"),
      tool("t3", "edit"),
    ]),
    assistant("a2", [thinking("more"), text("running tests"), tool("t4", "bash", "output-error")], { stopReason: "toolUse" }),
    assistant("a3", [text("done")], { stopReason: "stop" }),
  ])[0];
  const info = turnFoldOf(turn);
  assert.equal(info.hasProcess, true);
  assert.equal(info.calls, 4);
  assert.equal(info.thinking, 2);
  assert.equal(info.failed, 1);
  assert.deepEqual(info.counts, [
    { name: "read", count: 1 },
    { name: "bash", count: 2 },
    { name: "edit", count: 1 },
  ]);
});

test("a plain single-reply turn has nothing to fold", () => {
  const turn = splitTurns([user("u1"), assistant("a1", [text("hello")])])[0];
  assert.equal(turnFoldOf(turn).hasProcess, false);
});

test("visibleTextItems keeps only text blocks while running; finalReportItemOf keeps only the last text report", () => {
  const turn = splitTurns([
    user("u1"),
    assistant("a1", [thinking("secret"), text("intermediate"), tool("t1", "bash")]),
    assistant("a2", [thinking("final thought"), text("final report")], { stopReason: "stop" }),
  ])[0];
  const visible = visibleTextItems(turn);
  assert.equal(visible.length, 2);
  assert.deepEqual(visible[0].blocks.map((b) => b.kind), ["text"]);
  assert.equal(visible[0].blocks[0].text, "intermediate");
  assert.deepEqual(visible[1].blocks.map((b) => b.kind), ["text"]);
  const final = finalReportItemOf(turn);
  assert.equal(final.key, "a2");
  assert.deepEqual(final.blocks, [{ kind: "text", text: "final report" }]);
});

test("persistent non-assistant items stay outside the fold", () => {
  const turn = splitTurns([user("u1"), assistant("a1", [tool("t1", "bash")]), { kind: "receipt", key: "r1", text: "note" }])[0];
  assert.deepEqual(persistentItemsOf(turn).map((item) => item.key), ["r1"]);
});

test("foldedProcessItems never shows thinking inside the tool fold and excludes final report text when settled", () => {
  const turn = splitTurns([
    user("u1"),
    assistant("a1", [thinking("plan"), tool("t1", "bash")]),
    assistant("a2", [thinking("final thought"), text("final report")], { stopReason: "stop" }),
  ])[0];

  const running = foldedProcessItems(turn, true);
  assert.deepEqual(running.map((item) => item.key), ["a1", "a2"]);
  assert.deepEqual(running[1].blocks.map((b) => b.kind), ["text"]);

  const settled = foldedProcessItems(turn, false);
  assert.deepEqual(settled.map((item) => item.key), ["a1"]);
  assert.deepEqual(settled[0].blocks.map((b) => b.kind), ["tool"]);
  assert.equal(settled.some((item) => item.blocks.some((b) => b.kind === "thinking" || b.kind === "text")), false);
});

test("thinking-only replies are not folded into a tool summary", () => {
  const turn = splitTurns([user("u1"), assistant("a1", [thinking("only a thought"), text("final report")], { stopReason: "stop" })])[0];
  const info = turnFoldOf(turn);
  assert.equal(info.thinking, 1);
  assert.equal(info.hasProcess, false);
});

test("persistent items stay in chronological order around the final report", () => {
  const turn = splitTurns([
    user("u1"),
    assistant("a1", [tool("t1", "bash")]),
    { kind: "receipt", key: "mid", text: "mid-turn note" },
    assistant("a2", [text("final report")], { stopReason: "stop" }),
    { kind: "summary", key: "s1", title: "Context compacted", text: "summary" },
  ])[0];
  assert.deepEqual(persistentItemsBeforeFinalReport(turn).map((item) => item.key), ["mid"]);
  assert.deepEqual(persistentItemsAfterFinalReport(turn).map((item) => item.key), ["s1"]);
});
