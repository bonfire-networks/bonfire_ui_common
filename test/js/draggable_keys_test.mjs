import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import vm from "node:vm";

const source = fs
  .readFileSync(new URL("../../assets/js/draggable_widget.js", import.meta.url), "utf8")
  .replace(/^import .*$/gm, "")
  .replace(/^export .*$/gm, "globalThis.hook = DraggableHooks.Draggable;");

// two lists of one group, each item with a button as its handle
function mount(lists) {
  const byId = new Map();
  const status = { textContent: "", dataset: { message: "WIDGET, POSITION of TOTAL, AREA" } };
  const document = {
    active: null,
    getElementById: id => byId.get(id),
    querySelector: () => status,
    querySelectorAll: () => uls,
  };
  const makeItem = name => {
    const item = { dataset: { item: name }, matches: () => true, querySelector: () => ({ textContent: name }) };
    const handle = {
      id: `${name}_move`,
      closest: selector => (selector === "[data-sortable-handler]" ? handle : item),
      focus: () => (document.active = handle.id),
    };
    byId.set(handle.id, handle);
    Object.defineProperty(item, "nextSibling", {
      get: () => item.parentNode.children[item.parentNode.children.indexOf(item) + 1] || null,
    });
    return item;
  };
  const uls = Object.entries(lists).map(([name, names]) => {
    const ul = {
      dataset: { parent: name, event: "reorder", sortableGroup: "g", sortableKeys: "true" },
      children: [],
      getAttribute: () => name,
      get firstChild() {
        return ul.children[0] || null;
      },
      insertBefore(item, before) {
        if (item.parentNode) item.parentNode.children.splice(item.parentNode.children.indexOf(item), 1);
        ul.children.splice(before ? ul.children.indexOf(before) : ul.children.length, 0, item);
        item.parentNode = ul;
      },
    };
    names.forEach(n => ul.insertBefore(makeItem(n), null));
    return ul;
  });
  const context = { document };
  vm.runInNewContext(source, context);
  const pushed = [];
  const press = (name, key, extra = {}) => {
    const target = byId.get(`${name}_move`);
    const el = target.closest("item").parentNode;
    const hook = (el.hook ||= {
      ...context.hook,
      el,
      pushEventTo: (_el, event, params, reply) => pushed.push({ event, params: { ...params, target_order: [...params.target_order] }, reply }),
    });
    let prevented = false;
    hook.moveByKey({ key, target, preventDefault: () => (prevented = true), ...extra });
    return prevented;
  };
  const order = () => uls.map(ul => ul.children.map(i => i.dataset.item).join(""));
  return { press, order, pushed, status, document };
}

test("an arrow moves an item one place, says where it is and keeps the focus on it", () => {
  const { press, order, pushed, status, document } = mount({ main: ["a", "b", "c"], side: ["d"] });
  assert.equal(press("a", "ArrowDown"), true);
  assert.deepEqual(order(), ["bac", "d"]);
  assert.deepEqual(pushed[0].params, {
    parent_item: "main",
    source_item: "a",
    target_parent: "main",
    target_order: ["b", "a", "c"],
  });
  document.active = null;
  pushed[0].reply(null);
  assert.equal(status.textContent, "a, 2 of 3, main");
  assert.equal(document.active, "a_move");
  press("a", "ArrowUp");
  assert.deepEqual(order(), ["abc", "d"]);
});

test("past the end it goes on into the next list, and back", () => {
  const { press, order, pushed } = mount({ main: ["a", "b"], side: ["d"] });
  press("b", "ArrowDown");
  assert.deepEqual(order(), ["a", "bd"]);
  assert.equal(pushed[0].params.target_parent, "side");
  pushed[0].reply(null);
  press("b", "ArrowUp");
  assert.deepEqual(order(), ["ab", "d"]);
});

test("a refused move puts the item back, and says nothing", () => {
  const { press, order, pushed, status } = mount({ main: ["a", "b"], side: ["d"] });
  press("b", "ArrowDown");
  pushed[0].reply({ refused: true });
  assert.deepEqual(order(), ["ab", "d"]);
  assert.equal(status.textContent, "");
});

test("nothing moves past the outer ends, while a move is being saved, or with a modifier", () => {
  const { press, order, pushed } = mount({ main: ["a", "b"], side: ["d"] });
  press("a", "ArrowUp");
  press("d", "ArrowDown");
  assert.equal(press("a", "ArrowDown", { altKey: true }), false);
  assert.equal(pushed.length, 0);
  press("a", "ArrowDown");
  press("a", "ArrowDown");
  assert.equal(pushed.length, 1);
  assert.deepEqual(order(), ["ba", "d"]);
});
