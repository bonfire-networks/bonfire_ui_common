import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import test from "node:test";

function checkTemplates(t, files, limits = {}) {
  const root = mkdtempSync(join(tmpdir(), "no-op-classes-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const tests = join(root, "extensions/bonfire_ui_common/assets/tests");
  mkdirSync(tests, { recursive: true });
  copyFileSync(new URL("../../assets/tests/no-op-classes.mjs", import.meta.url), join(tests, "check.mjs"));
  writeFileSync(join(tests, "class-ratchet.json"), JSON.stringify(limits));
  for (const [path, content] of Object.entries(files)) {
    const full = join(root, "extensions", path);
    mkdirSync(dirname(full), { recursive: true });
    writeFileSync(full, content);
  }
  return spawnSync(process.execPath, [join(tests, "check.mjs")], { encoding: "utf8" });
}

test("passes on theme classes", (t) => {
  const result = checkTemplates(t, {
    "bonfire_ui_x/lib/a.sface": '<p class="font-bold text-3xl text-muted md:font-normal">',
  });
  assert.equal(result.status, 0, result.stderr);
});

for (const cls of ["font-semibold", "md:font-regular", "text-4xl", "bg-blueGray-600", "hover:text-primary-content-700"]) {
  test(`rejects ${cls}`, (t) => {
    const result = checkTemplates(t, { "bonfire_ui_x/lib/a.heex": `<p class="block ${cls}">` });
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, new RegExp(`bonfire_ui_x/lib/a\\.heex:1: ${cls}`));
  });
}

test("ignores look-alike classes", (t) => {
  const result = checkTemplates(t, {
    "bonfire_ui_x/lib/a.ex": 'class="text-primary-content font-semibold-ish text-44xl"',
  });
  assert.equal(result.status, 0, result.stderr);
});

test("skips old/ folders and non-UI extensions", (t) => {
  const result = checkTemplates(t, {
    "bonfire_ui_x/lib/old/a.sface": '<p class="font-semibold">',
    "bonfire_social/lib/a.sface": '<p class="font-semibold">',
  });
  assert.equal(result.status, 0, result.stderr);
});

test("ratchet: passes at the limit and names a count that fell", (t) => {
  const result = checkTemplates(
    t,
    { "bonfire_ui_x/lib/a.sface": '<p class="rounded-md text-base-content/40">' },
    { bonfire_ui_x: { radius: 1, opacity: 2 } }
  );
  assert.equal(result.status, 0, result.stderr);
  assert.match(result.stdout, /bonfire_ui_x opacity: 1 \(limit 2\)/);
});

test("ratchet: rejects a fixed radius or a base-content opacity over the limit", (t) => {
  const result = checkTemplates(
    t,
    { "bonfire_ui_x/lib/a.sface": '<p class="md:rounded-lg border-base-content/20 text-base-content opacity-60">' },
    { bonfire_ui_x: { radius: 0, opacity: 1 } }
  );
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /bonfire_ui_x radius: 1 \(limit 0\)/);
  assert.match(result.stderr, /bonfire_ui_x opacity: 2 \(limit 1\)/);
});

test("ratchet: theme tokens don't count", (t) => {
  const result = checkTemplates(t, {
    "bonfire_ui_x/lib/a.sface": '<p class="rounded-box rounded-r-field rounded-full text-muted border-divider bg-fill">'
  });
  assert.equal(result.status, 0, result.stderr);
});
