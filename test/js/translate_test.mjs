import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import vm from "node:vm";

const hookUrl = new URL("../../assets/js/translate.js", import.meta.url);

const source = fs
  .readFileSync(hookUrl, "utf8")
  .replace(/export \{ TranslateHooks \};/, "globalThis.__hooks = TranslateHooks;");

function element({ hidden = true, ...props } = {}) {
  const listeners = new Set();
  return {
    dataset: {},
    style: { display: hidden ? "none" : "" },
    classList: { add() {}, remove() {}, toggle() {} },
    addEventListener: (type, fn) => type === "click" && listeners.add(fn),
    removeEventListener: (type, fn) => type === "click" && listeners.delete(fn),
    focus() {},
    click: () => [...listeners].forEach((fn) => fn()),
    get shown() {
      return this.style.display !== "none";
    },
    ...props,
  };
}

// one card with the post's link, and the menu rows given as the ids of the objects they are for
async function mount({ from, server = "true", menuFor = ["post"], buttons = true } = {}) {
  const context = { console, navigator: { language: "en" }, Intl, setTimeout, localStorage: {} };
  context.self = context;
  context.globalThis = context;
  vm.runInNewContext(source, context, { filename: hookUrl.pathname });

  const link = element();
  const rows = menuFor.map((objectId) => element({ dataset: { objectId } }));
  const pushed = [];

  const hook = Object.create(context.__hooks.Translate);
  hook.handleEvent = () => {};
  hook.pushEvent = (name, payload) => pushed.push([name, payload.id]);
  hook.el = {
    id: "note",
    dataset: {
      objectId: "post",
      translateTo: "en",
      translateServerAvailable: server,
      ...(from && { translateFrom: from }),
    },
    querySelector: (selector) => (buttons && selector === ".translate-btn-server" ? link : null),
    querySelectorAll: (selector) => (selector.startsWith(".translatable") ? [element()] : []),
    closest: () => ({ querySelectorAll: () => rows }),
  };
  hook.mounted();
  await new Promise((resolve) => setTimeout(resolve, 0));

  return { hook, link, rows, pushed };
}

test("a post in a known other language has the link under it, not the menu row", async () => {
  const { link, rows } = await mount({ from: "it" });
  assert.equal(link.shown, true);
  assert.equal(rows[0].shown, false);
});

test("a post in the reader's language offers neither", async () => {
  const { link, rows } = await mount({ from: "en" });
  assert.equal(link.shown, false);
  assert.equal(rows[0].shown, false);
});

test("a post of unknown language has the menu row, not the link", async () => {
  const { link, rows } = await mount();
  assert.equal(link.shown, false);
  assert.equal(rows[0].shown, true);
});

test("the menu row translates, then hands over to the link for undoing it", async () => {
  const { link, rows, pushed } = await mount();
  rows[0].click();
  assert.deepEqual(pushed, [["Bonfire.Translation:translate", "post"]]);
  assert.equal(link.shown, true);
  assert.equal(rows[0].shown, false);
});

test("only the menu row of the same post is used", async () => {
  const { rows } = await mount({ menuFor: ["quoted", "post"] });
  assert.deepEqual(rows.map((row) => row.shown), [false, true]);
});

test("a card without the menu keeps the link", async () => {
  const { link } = await mount({ menuFor: [] });
  assert.equal(link.shown, true);
});

test("nothing is offered when translation isn't available, or the text is a stand-in", async () => {
  assert.equal((await mount({ server: "false" })).rows[0].shown, false);
  assert.equal((await mount({ buttons: false })).rows[0].shown, false);
});

test("removing the post leaves no menu row that still acts", async () => {
  const { hook, rows, pushed } = await mount();
  hook.destroyed();
  rows[0].click();
  assert.equal(rows[0].shown, false);
  assert.deepEqual(pushed, []);
});
