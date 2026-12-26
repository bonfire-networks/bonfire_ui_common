import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import vm from "node:vm";

const read = path => fs.readFileSync(new URL(path, import.meta.url), "utf8");
const source = read("../../lib/components/smart_input/composer_connection_live.hooks.js").replace("export default", "globalThis.hook =");

function mount() {
  const timers = [];
  const attributes = new Map();
  const line = { hidden: true };
  const button = {
    setAttribute: (name, value) => attributes.set(name, value),
    removeAttribute: name => attributes.delete(name),
  };
  const context = {
    setTimeout: (run, delay) => timers.push({ run, delay }),
    clearTimeout: id => { if (id) timers[id - 1].cleared = true; },
  };
  vm.runInNewContext(source, context);
  const form = { querySelector: selector => (selector === "#submit_btn" ? button : null) };
  const hook = { ...context.hook, el: { querySelector: () => line, closest: () => form } };
  const elapse = () => timers.filter(timer => !timer.cleared).forEach(timer => timer.run());
  return { hook, line, timers, elapse, postOff: () => attributes.get("aria-disabled") === "true" };
}

test("Post is off at once, the line comes later, and both end when the composer is back", () => {
  const { hook, line, timers, elapse, postOff } = mount();
  hook.disconnected();
  assert.equal(postOff(), true);
  assert.equal(line.hidden, true);
  assert.equal(timers[0].delay, 1500);
  elapse();
  assert.equal(line.hidden, false);
  hook.reconnected();
  assert.equal(line.hidden, true);
  assert.equal(postOff(), false);
});

test("a short drop never shows the line", () => {
  const { hook, line, elapse, postOff } = mount();
  hook.disconnected();
  hook.reconnected();
  elapse();
  assert.equal(line.hidden, true);
  assert.equal(postOff(), false);
});

test("failed attempts to rejoin don't start the wait again, a later drop does", () => {
  const { hook, line, timers, elapse } = mount();
  hook.disconnected();
  hook.disconnected();
  assert.equal(timers.length, 1);
  hook.reconnected();
  hook.disconnected();
  assert.equal(timers.length, 2);
  elapse();
  assert.equal(line.hidden, false);
});

test("a composer that is removed leaves no timer", () => {
  const { hook, timers } = mount();
  hook.disconnected();
  hook.destroyed();
  assert.equal(timers[0].cleared, true);
});

test("a submit is stopped while Post is off, whichever composer it is from", () => {
  const live = read("../../assets/js/bonfire_live.js");
  const start = live.indexOf("// a submit sent before the composer is back");
  assert.notEqual(start, -1);
  let listener;
  vm.runInNewContext(live.slice(start, live.indexOf("\n);\n", start) + 3), {
    document: { addEventListener: (_name, fn) => { listener = fn; } },
  });
  const submit = off => {
    let stopped = 0;
    listener({
      target: { querySelector: selector => (off && selector === '#submit_btn[aria-disabled="true"]' ? {} : null) },
      preventDefault: () => stopped++,
      stopImmediatePropagation: () => stopped++,
    });
    return stopped;
  };
  assert.equal(submit(true), 2);
  assert.equal(submit(false), 0);
});
