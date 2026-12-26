import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import vm from "node:vm";

const source = fs.readFileSync(new URL("../../lib/components/emoji_picker/emoji_picker_live.hooks.js", import.meta.url), "utf8")
  .replace("import(url)", "importModule(url)")
  .replace("export default", "globalThis.hook =");

const settle = () => new Promise(resolve => setTimeout(resolve, 0));

function mountPicker({ touch = false, sheet = false, failFirst = false, listFails = 0, listPending = false, customEmojis = [] } = {}) {
  const calls = { imports: [], pushed: [], inserted: [], triggerClicks: 0, inputEvents: 0 };
  const input = { value: "", focused: 0, focus() { this.focused++; }, addEventListener(_name, fn) { this.onInput = fn; }, dispatchEvent() { calls.inputEvents++; this.onInput?.(); } };
  let results = true;
  let message = false;
  let rerendered;
  let listLoaded;
  const picker = {
    listeners: {},
    database: {
      ready: () => {
        if (listPending) return new Promise(resolve => { listLoaded = resolve; });
        return listFails-- > 0 ? Promise.reject(new Error("offline")) : Promise.resolve();
      },
    },
    addEventListener(name, fn) { this.listeners[name] = fn; },
    remove() { this.removed = true; },
    shadowRoot: {
      querySelector: selector => {
        if (selector.startsWith("input")) return input;
        if (selector.startsWith(".message")) return message ? {} : null;
        return results ? {} : null;
      },
    },
  };
  let resized;
  const status = { hidden: true, textContent: "" };
  const trigger = { click() { calls.triggerClicks++; } };
  const panel = { getAttribute: () => "emoji_trigger", classList: { contains: name => sheet && name === "dropdown-sheet" } };
  const document = { activeElement: null, getElementById: id => (id === "emoji_trigger" ? trigger : null) };
  const el = {
    offsetHeight: 0,
    dataset: { pickerBundle: "/assets/emoji_panel.js", emojiList: "/assets/emoji/it.json", emojiLanguage: "it", language: "it-IT", noResults: "No emoji found", failed: "Could not load" },
    listeners: {},
    addEventListener(name, fn) { this.listeners[name] = fn; },
    prepend(child) { this.child = child; },
    querySelector: () => status,
    closest: () => panel,
    dispatchEvent(event) { calls.inserted.push(event); },
    getAttribute: name => (name === "phx-target" ? "#smart_input" : null),
  };
  const context = {
    console: { error() {} }, document, setTimeout,
    window: { matchMedia: () => ({ matches: !touch }) },
    Event: class { constructor(name) { this.type = name; } },
    CustomEvent: class { constructor(name, options) { this.type = name; Object.assign(this, options); } },
    ResizeObserver: class { constructor(fn) { resized = fn; } observe() {} disconnect() {} },
    MutationObserver: class { constructor(fn) { rerendered = fn; } observe() {} disconnect() {} },
    importModule: async url => {
      calls.imports.push(url);
      if (failFirst && calls.imports.length === 1) throw new Error("offline");
      return { createPicker: options => { calls.options = options; return picker; } };
    },
  };
  vm.runInNewContext(source, context);
  const hook = Object.assign(Object.create(context.hook), {
    el,
    pushEventTo(target, name, _params, reply) { calls.pushed.push([target, name]); reply({ custom_emojis: customEmojis }); },
  });
  hook.mounted();
  return {
    calls, picker, input, status, el, document, hook,
    async open() { el.offsetHeight = 300; resized(); await settle(); },
    close() { el.offsetHeight = 0; resized(); },
    pick(detail) { picker.listeners["emoji-click"]({ detail }); },
    search(value, found) { input.value = value; input.onInput(); results = found; rerendered(); },
    setCustomEmojis: value => { customEmojis = value; },
    async listArrives() { listLoaded(); await settle(); },
    setMessage: value => { message = value; },
  };
}

test("nothing loads until the panel opens, and it loads once", async () => {
  const ui = mountPicker();
  assert.deepEqual(ui.calls.imports, []);
  await ui.open();
  ui.close();
  await ui.open();
  assert.deepEqual(ui.calls.imports, ["/assets/emoji_panel.js"]);
  assert.equal(ui.calls.options.dataSource, "/assets/emoji/it.json");
  assert.equal(ui.calls.options.language, "it");
  assert.equal(ui.calls.options.labels, "it-IT");
});

test("the custom emojis are asked for at every opening, so new and archived ones are followed", async () => {
  const emoji = name => ({ name, shortcode: `:${name}:`, url: `/${name}.png` });
  const ui = mountPicker({ customEmojis: [emoji("one")] });
  await ui.open();
  const shown = ui.picker.customEmoji;
  ui.close();
  await ui.open();
  assert.equal(ui.calls.pushed.length, 2);
  assert.equal(ui.picker.customEmoji, shown); // unchanged: not set again
  ui.close();
  ui.setCustomEmojis([emoji("one"), emoji("two")]);
  await ui.open();
  assert.equal(ui.picker.customEmoji.length, 2);
  ui.close();
  ui.setCustomEmojis(undefined); // a request that got no answer
  await ui.open();
  assert.equal(ui.picker.customEmoji.length, 2);
  ui.close();
  ui.setCustomEmojis([]);
  await ui.open();
  assert.equal(ui.picker.customEmoji.length, 0);
});

test("an emoji list that fails to load says so, and the next opening starts again", async () => {
  const ui = mountPicker({ listFails: 1 });
  await ui.open();
  assert.equal(ui.status.textContent, "Could not load");
  assert.equal(ui.picker.removed, true);
  assert.equal(ui.hook.picker, null);
  ui.close();
  await ui.open();
  assert.equal(ui.hook.picker, ui.picker);
  assert.equal(ui.status.hidden, true);
});

test("a search made while the list loads doesn't say that nothing was found", async () => {
  const ui = mountPicker({ listPending: true });
  await ui.open();
  ui.search("fire", false);
  assert.equal(ui.status.hidden, true);
  await ui.listArrives();
  assert.equal(ui.status.textContent, "No emoji found");
});

test("a failed load says so, and the next opening tries again", async () => {
  const ui = mountPicker({ failFirst: true });
  await ui.open();
  assert.equal(ui.status.textContent, "Could not load");
  assert.equal(ui.status.hidden, false);
  ui.close();
  await ui.open();
  assert.equal(ui.el.child, ui.picker);
  assert.equal(ui.status.hidden, true);
});

test("a picked emoji goes in at the cursor, and the floating panel stays open", async () => {
  const ui = mountPicker();
  await ui.open();
  ui.pick({ unicode: "😀", emoji: {} });
  assert.equal(ui.calls.inserted[0].type, "bonfire:insert_at_cursor");
  assert.equal(ui.calls.inserted[0].detail.text, "😀 ");
  assert.equal(ui.calls.inserted[0].bubbles, true);
  assert.equal(ui.calls.triggerClicks, 0);
});

test("on a phone the sheet closes once an emoji is picked", async () => {
  const ui = mountPicker({ sheet: true });
  await ui.open();
  ui.pick({ unicode: "😀", emoji: {} });
  assert.equal(ui.calls.triggerClicks, 1);
  assert.equal(ui.calls.inserted.length, 1);
});

test("a custom emoji is offered under its name, and inserted as its shortcode", async () => {
  const emoji = { name: "Bonfire", shortcode: ":bonfire:", url: "/data/bonfire.png" };
  const ui = mountPicker({ customEmojis: [emoji] });
  await ui.open();
  assert.deepEqual(JSON.parse(JSON.stringify(ui.picker.customEmoji)), [{ name: "Bonfire", shortcodes: ["bonfire"], url: "/data/bonfire.png" }]);
  ui.pick({ emoji: { name: "Bonfire", shortcodes: ["bonfire"] } });
  assert.equal(ui.calls.inserted[0].detail.text, ":bonfire: ");
});

test("closing clears the search, so the panel never reopens on old results", async () => {
  const ui = mountPicker();
  await ui.open();
  ui.search("zzzz", false);
  ui.close();
  assert.equal(ui.input.value, "");
  assert.equal(ui.calls.inputEvents, 1);
  assert.equal(ui.status.hidden, true);
});

test("a search that finds nothing says so, until it finds something", async () => {
  const ui = mountPicker();
  await ui.open();
  ui.search("zzzz", false);
  assert.equal(ui.status.hidden, false);
  assert.equal(ui.status.textContent, "No emoji found");
  ui.search("cat", true);
  assert.equal(ui.status.hidden, true);
  // the library's own message (loading, network error) is not covered by ours
  ui.setMessage(true);
  ui.search("zzzz", false);
  assert.equal(ui.status.hidden, true);
});

test("the search field takes the focus with a mouse, not on a touch screen, where it would open the keyboard", async () => {
  for (const touch of [false, true]) {
    const ui = mountPicker({ touch });
    await ui.open();
    ui.el.listeners.focus();
    assert.equal(ui.input.focused, touch ? 0 : 1);
  }
});
