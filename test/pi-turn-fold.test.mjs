import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import { finalReportItemOf, foldToolName, foldedProcessItems, persistentItemsAfterFinalReport, persistentItemsBeforeFinalReport, persistentItemsOf, toolGroupInfoOf, toolGroupNeedsFold, turnFoldOf, turnProcessNeedsFold, turnProcessSegments, visibleTextItems } from "../ui/src/components/pi/conversation/turnFold.ts";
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

test("turnProcessSegments splits contiguous tool groups around inline text and skips thinking", () => {
  const turn = splitTurns([
    user("u1"),
    assistant("a1", [
      thinking("plan"),
      tool("t1", "read"),
      tool("t2", "bash"),
      text("intermediate one"),
      tool("t3", "edit"),
      thinking("more"),
      tool("t4", "bash"),
      text("live tail"),
    ], { live: true }),
  ])[0];

  const segs = turnProcessSegments(turn, true);
  assert.deepEqual(segs.map((s) => s.kind), ["tools", "text", "tools", "text"]);
  assert.deepEqual(segs[0].tools.map((b) => b.id), ["t1", "t2"]);
  assert.equal(segs[0].info.calls, 2);
  assert.deepEqual(segs[0].info.counts, [{ name: "read", count: 1 }, { name: "bash", count: 1 }]);
  assert.equal(segs[0].info.running, 0);
  assert.equal(segs[1].item.blocks[0].text, "intermediate one");
  assert.deepEqual(segs[2].tools.map((b) => b.id), ["t3", "t4"]);
  assert.deepEqual(segs[2].info.counts, [{ name: "edit", count: 1 }, { name: "bash", count: 1 }]);
  assert.equal(segs[3].item.blocks[0].text, "live tail");
});

test("settled segments keep intermediate text but hide the final report text", () => {
  const turn = splitTurns([
    user("u1"),
    assistant("a1", [thinking("plan"), tool("t1", "bash")]),
    assistant("a2", [text("done")], { stopReason: "stop" }),
  ])[0];

  const segs = turnProcessSegments(turn, false);
  assert.deepEqual(segs.map((s) => s.kind), ["tools"]);
  assert.deepEqual(segs[0].tools.map((b) => b.id), ["t1"]);
  assert.equal(finalReportItemOf(turn).blocks[0].text, "done");
});

test("adjacent tool blocks across assistant items merge into one group when no text separates them", () => {
  const turn = splitTurns([
    user("u1"),
    assistant("a1", [tool("t1", "read")], { stopReason: "toolUse" }),
    assistant("a2", [thinking("next"), tool("t2", "read"), tool("t3", "edit")], { stopReason: "toolUse" }),
    assistant("a3", [text("final")], { stopReason: "stop" }),
  ])[0];

  const segs = turnProcessSegments(turn, false);
  assert.equal(segs.length, 1);
  assert.equal(segs[0].kind, "tools");
  assert.deepEqual(segs[0].tools.map((b) => b.id), ["t1", "t2", "t3"]);
  assert.equal(segs[0].items.length, 2);
  assert.deepEqual(segs[0].items[0].blocks.map((b) => b.kind), ["tool"]);
});

test("toolGroupInfoOf reports failed and still-running tool calls", () => {
  const info = toolGroupInfoOf([
    tool("t1", "bash", "output-available"),
    tool("t2", "bash", "output-error"),
    tool("t3", "read", "input-streaming"),
  ]);
  assert.equal(info.calls, 3);
  assert.equal(info.failed, 1);
  assert.equal(info.running, 1);
  assert.deepEqual(info.counts, [{ name: "bash", count: 2 }, { name: "read", count: 1 }]);
});

test("PiTranscript wires double-layer folds: running inline, settled outer duration-only fold", () => {
  const read = (p) => fs.readFileSync(new URL(`../${p}`, import.meta.url), "utf8");
  const transcript = read("ui/src/components/pi/conversation/PiTranscript.tsx");
  const lines = read("ui/src/components/pi/conversation/PiStreamLines.tsx");
  assert.match(transcript, /turnProcessSegments\(turn, true\)/);
  assert.match(transcript, /turnProcessSegments\(turn, false\)/);
  assert.match(transcript, /part="tool-group-fold"/);
  assert.match(transcript, /label=\{active \? "running" : "took"\}/);
  assert.match(transcript, /<PiTurnFold label=\{label\} running=\{false\} open=\{expanded\} onOpenChange=\{setExpanded\}>/);
  assert.doesNotMatch(transcript, /<PiTurnFold label=\{label\} detail=/);
  assert.match(lines, /data-pi-part=\{part\}/);
  assert.match(lines, /className="mt-\(--cw-space-1\) ml-1 border-l border-\(--cw-divider\) pl-3"/);
});

test("single-child folds are unwrapped: one-call tool groups and one-element outer processes", () => {
  const one = splitTurns([
    user("u1"),
    assistant("a1", [tool("t1", "bash")]),
    assistant("a2", [text("done")], { stopReason: "stop" }),
  ])[0];
  const oneSegs = turnProcessSegments(one, false);
  assert.equal(oneSegs.length, 1);
  assert.equal(oneSegs[0].kind, "tools");
  assert.equal(toolGroupNeedsFold(oneSegs[0]), false);
  assert.equal(turnProcessNeedsFold(oneSegs), false);

  const multi = splitTurns([
    user("u1"),
    assistant("a1", [tool("t1", "bash"), tool("t2", "read")]),
    assistant("a2", [text("done")], { stopReason: "stop" }),
  ])[0];
  const multiSegs = turnProcessSegments(multi, false);
  assert.equal(multiSegs.length, 1);
  assert.equal(multiSegs[0].kind, "tools");
  assert.equal(toolGroupNeedsFold(multiSegs[0]), true);
  assert.equal(turnProcessNeedsFold(multiSegs), false);

  const separated = splitTurns([
    user("u1"),
    assistant("a1", [tool("t1", "bash"), text("middle"), tool("t2", "read")]),
    assistant("a2", [text("done")], { stopReason: "stop" }),
  ])[0];
  const sepSegs = turnProcessSegments(separated, false);
  assert.deepEqual(sepSegs.map((seg) => seg.kind), ["tools", "text", "tools"]);
  assert.equal(turnProcessNeedsFold(sepSegs), true);

  const onlyText = splitTurns([
    user("u1"),
    assistant("a1", [thinking("plan"), text("intermediate")]),
    assistant("a2", [text("done")], { stopReason: "stop" }),
  ])[0];
  const textSegs = turnProcessSegments(onlyText, false);
  assert.deepEqual(textSegs.map((seg) => seg.kind), ["text"]);
  assert.equal(turnProcessNeedsFold(textSegs), true);
});
