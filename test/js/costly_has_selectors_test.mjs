import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

function check(t, css) {
  const root = mkdtempSync(join(tmpdir(), "costly-has-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const tests = join(root, "extensions/bonfire_ui_common/assets/tests");
  mkdirSync(tests, { recursive: true });
  mkdirSync(join(root, "priv/static/assets"), { recursive: true });
  copyFileSync(new URL("../../assets/tests/costly-has-selectors.mjs", import.meta.url), join(tests, "check.mjs"));
  writeFileSync(join(root, "priv/static/assets/bonfire_basic.css"), css);
  return spawnSync(process.execPath, [join(tests, "check.mjs")], { encoding: "utf8" });
}

for (const selector of [
  ".group-has-x:is(:where(.group):has(:is(input:checked)) *)",
  ".group-x:is(:where(.group\\/uploads):not(.expanded):has(.y:last-child) *)",
  ".toggle:has(:checked)>:nth-child(2)",
  "body:has([data-editing]) .tile>:not([data-role=controls])",
  ".rows>:first-child:has(>[hidden])+*",
  ":is(.input:has(>input[disabled]),.input:disabled)::placeholder",
  ".select:has(>select[disabled]) ::placeholder",
  "main:has(.x) :is(.y,:first-child)",
]) {
  test(`rejects ${selector}`, (t) => {
    const result = check(t, `.a{color:red}@media (min-width:1px){.b,${selector}{color:red}}`);
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, /^1 :has\(\) selectors/m);
  });
}

for (const selector of [
  ":where(.group\\/x):has(:checked) .group-has-x",
  ".input:has(>input[disabled])",
  ".input>input[disabled]::placeholder",
  ".toggle>:checked~:nth-child(2)",
  "body:has(textarea:focus) .dock",
  ".thread:has(>.published-in)>.thread-header:before",
  "#header:has(.x) :is(#peek,#actions)",
  ".x:is(:where(.group):has() *)",
  ".\\[\\&\\:has\\(\\>p\\)\\>\\*\\]\\:hidden",
]) {
  test(`accepts ${selector}`, (t) => {
    const result = check(t, `/* .x:has(y) > * {} */${selector}{color:red}`);
    assert.equal(result.status, 0, result.stderr);
  });
}

// what `just dev` writes: not minified, rules nested
for (const [css, expected] of [
  [".x { :where(.group):has(:checked) & { color: red } }", 0],
  [".x { @media (min-width: 1px) { body:has([data-editing]) & { color: red } } }", 0],
  [".x { &:is(:where(.group):has(:checked) *) { color: red } }", 1],
  [".tile { body:has([data-editing]) & { > :not(.controls) { color: red } } }", 1],
  [".\\[\\&\\]\\:x { &:has(.y) { color: red } }", 0],
]) {
  test(`${expected ? "rejects" : "accepts"} nested ${css}`, (t) => {
    const result = check(t, css);
    assert.equal(result.status, expected, result.stderr);
  });
}
