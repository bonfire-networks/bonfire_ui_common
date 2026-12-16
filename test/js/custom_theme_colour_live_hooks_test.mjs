import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import vm from "node:vm";

const hookUrl = new URL(
  "../../lib/components/settings/custom_theme_colour_live.hooks.js",
  import.meta.url
);
const hookSource = fs.readFileSync(hookUrl, "utf8");

const PICKER = "hex-color-picker";
const INPUT = "hex-input";
const SAVE = "[data-role=apply_custom_color]";
const CANCEL = "[data-role=cancel_custom_color]";

class FakeElement extends EventTarget {
  constructor(children = {}) {
    super();
    this.dataset = {};
    this.children = children;
    this.clicks = 0;
  }

  querySelector(selector) {
    return this.children[selector] || null;
  }

  click() {
    this.clicks += 1;
    this.dispatchEvent(new Event("click"));
  }
}

// `colours` are the sample post's CSS variables, as 6-digit hex
function loadHooks(colours) {
  const sheets = new Set();
  const window = new EventTarget();
  const context = {
    Event,
    window,
    CSS: { supports: (_property, value) => /^#[0-9a-f]{6}$/i.test(value) },
    document: {
      head: {
        appendChild(sheet) {
          sheets.add(sheet);
          sheet.remove = () => sheets.delete(sheet);
          return sheet;
        }
      },
      getElementById: (id) => (id === "preview" ? {} : null),
      createElement: (name) => (name === "canvas" ? fakeCanvas() : { textContent: "" })
    },
    getComputedStyle: () => ({
      getPropertyValue: (variable) => ` ${colours[variable] || ""}`
    })
  };
  context.globalThis = context;

  vm.runInNewContext(
    hookSource
      .replace(/^import .*$/gm, "")
      .replace(/export\s+(\{[^}]+\});\s*$/, "globalThis.hooks = $1;"),
    context,
    { filename: hookUrl.pathname }
  );

  return { ...context.hooks, sheets, window };
}

// reads back the colour it was filled with
function fakeCanvas() {
  const context = {
    clearRect() {},
    fillRect() {},
    getImageData: () => ({
      data: [1, 3, 5]
        .map((i) => parseInt(context.fillStyle.slice(i, i + 2), 16))
        .concat(255)
    })
  };
  return { getContext: () => context };
}

function openPicker(colours = { "--color-primary": "#123456" }) {
  const hooks = loadHooks(colours);
  const controls = Object.fromEntries(
    [PICKER, INPUT, SAVE, CANCEL].map((name) => [name, new FakeElement()])
  );
  const el = new FakeElement(controls);
  el.dataset = {
    colorKey: "color-primary",
    scope: "user",
    picker: "picker",
    preview: "preview"
  };
  const pushes = [];
  const hook = {
    ...hooks.ColourPicker,
    el,
    pushEvent: (name, payload, onReply) => pushes.push({ name, payload, onReply })
  };
  hook.mounted();

  return { ...hooks, controls, el, hook, pushes };
}

function choose(control, value) {
  control.dispatchEvent(new CustomEvent("color-changed", { detail: { value } }));
}

function press(el, key, tagName) {
  const event = new Event("keydown", { cancelable: true });
  Object.defineProperty(event, "key", { value: key });
  Object.defineProperty(event, "target", { value: { tagName } });
  el.dispatchEvent(event);
  return event;
}

test("the picker opens on the colour the theme has now", () => {
  const { controls } = openPicker();

  assert.equal(controls[PICKER].color, "#123456");
  assert.equal(controls[INPUT].color, "#123456");
});

test("Save sends the chosen colour, and closes the picker once it is saved", () => {
  const { controls, pushes } = openPicker();

  choose(controls[INPUT], "#abcdef");
  controls[SAVE].click();

  assert.equal(pushes.length, 1);
  assert.equal(pushes[0].name, "Bonfire.Common.Settings:put_custom_theme_token");
  assert.deepEqual({ ...pushes[0].payload }, {
    token: "color-primary",
    value: "#abcdef",
    scope: "user"
  });
  assert.equal(controls[CANCEL].clicks, 0);

  pushes[0].onReply();
  assert.equal(controls[CANCEL].clicks, 1);
});

test("a chosen colour reaches the other control and the previews, and leaves them on closing", () => {
  const { controls, hook, sheets } = openPicker();

  choose(controls[PICKER], "#fedcba");
  assert.equal(controls[INPUT].color, "#fedcba");
  assert.deepEqual(
    [...sheets].map((sheet) => sheet.textContent),
    ["#picker [data-custom-preview] { --color-primary: #fedcba !important; }"]
  );

  hook.destroyed();
  assert.equal(sheets.size, 0);
});

test("an emptied field keeps the last colour", () => {
  const { controls, pushes } = openPicker();

  choose(controls[INPUT], "#abcdef");
  choose(controls[INPUT], "");
  controls[SAVE].click();

  assert.equal(pushes[0].payload.value, "#abcdef");
});

test("Escape closes without saving, and Enter in the field saves without submitting a form around it", () => {
  const { controls, el, pushes } = openPicker();

  press(el, "Escape", "INPUT");
  assert.equal(controls[CANCEL].clicks, 1);
  assert.equal(pushes.length, 0);

  // Enter on a button is that button's own click
  press(el, "Enter", "BUTTON");
  assert.equal(pushes.length, 0);

  const enter = press(el, "Enter", "INPUT");
  assert.equal(pushes.length, 1);
  assert.equal(enter.defaultPrevented, true);
});

// the two greys either side of WCAG AA's 4.5:1 on white
for (const [text, hidden, shown] of [
  ["#767676", true, "4.5"],
  ["#777777", false, "4.4"]
]) {
  test(`${text} on white ${hidden ? "has no" : "has a"} contrast warning`, () => {
    const { hook, number } = contrast({ "--fill": "#ffffff", "--text": text });

    assert.equal(hook.el.hidden, hidden);
    assert.equal(number.textContent, shown);
  });
}

test("the contrast warning follows the colour being chosen, until it is gone", () => {
  const colours = { "--fill": "#ffffff", "--text": "#000000" };
  const { hook, window } = contrast(colours);
  assert.equal(hook.el.hidden, true);

  colours["--text"] = "#eeeeee";
  window.dispatchEvent(new Event("bonfire:custom-theme-preview"));
  assert.equal(hook.el.hidden, false);

  hook.destroyed();
  colours["--text"] = "#000000";
  window.dispatchEvent(new Event("bonfire:custom-theme-preview"));
  assert.equal(hook.el.hidden, false);
});

function contrast(colours) {
  const { Contrast, window } = loadHooks(colours);
  const number = {};
  const el = new FakeElement({ "[data-role=contrast]": number });
  el.dataset = { preview: "preview", fill: "--fill", text: "--text" };
  const hook = { ...Contrast, el };
  hook.mounted();

  return { hook, number, window };
}
