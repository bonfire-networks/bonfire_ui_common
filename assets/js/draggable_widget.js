import Sortable from "sortablejs";

let DraggableHooks = {};

DraggableHooks.Draggable = {
  mounted() {
    this.initializeSortable();

    // for lists that opt in (`data-sortable-keys`), whose handles are buttons: the arrow keys move an item too
    if ("sortableKeys" in this.el.dataset) {
      this.onKeydown = e => this.moveByKey(e);
      this.el.addEventListener("keydown", this.onKeydown);
    }
  },

  // a lost connection takes the reply with it
  reconnected() {
    this.moving = false;
  },

  // one place up or down, and past either end into the next list of the same group
  moveByKey(e) {
    const step = { ArrowUp: -1, ArrowDown: 1 }[e.key];
    const handle = e.target.closest("[data-sortable-handler]");
    const item = handle && handle.closest("[data-sortable-item]");
    if (!step || !item || e.altKey || e.ctrlKey || e.metaKey || e.shiftKey) return;
    e.preventDefault();
    // a held key repeats faster than the page is updated
    if (this.moving) return;

    const itemsOf = list => [...list.children].filter(el => el.matches("[data-sortable-item]"));
    const from = this.el;
    const before = item.nextSibling;
    const sibling = itemsOf(from)[itemsOf(from).indexOf(item) + step];
    let to = from;

    if (sibling) {
      from.insertBefore(item, step > 0 ? sibling.nextSibling : sibling);
    } else {
      const group = from.dataset.sortableGroup;
      const lists = group
        ? [...document.querySelectorAll("[data-sortable-keys]")].filter(el => el.dataset.sortableGroup === group)
        : [from];
      to = lists[lists.indexOf(from) + step];
      if (!to) return;
      to.insertBefore(item, step > 0 ? to.firstChild : null);
    }

    const focus = () => document.getElementById(handle.id)?.focus();
    // moving an element drops the focus from it
    focus();
    this.moving = true;

    this.pushEventTo(
      from,
      from.dataset.event,
      {
        parent_item: from.dataset.parent,
        source_item: item.dataset.item,
        target_parent: to.dataset.parent,
        target_order: itemsOf(to).map(el => el.dataset.item)
      },
      reply => {
        this.moving = false;
        if (reply && reply.refused) from.insertBefore(item, before);
        else this.sayMoved(handle.id);
        focus();
      }
    );
  },

  sayMoved(handleId) {
    const item = document.getElementById(handleId)?.closest("[data-sortable-item]");
    const status = document.querySelector("[data-sortable-status]");
    if (!item || !status) return;

    const items = [...item.parentNode.children].filter(el => el.matches("[data-sortable-item]"));
    const words = {
      WIDGET: item.querySelector("[data-role=widget_name]")?.textContent.trim(),
      POSITION: items.indexOf(item) + 1,
      TOTAL: items.length,
      AREA: item.parentNode.getAttribute("aria-label")
    };
    status.textContent = status.dataset.message.replace(/WIDGET|POSITION|TOTAL|AREA/g, word => words[word]);
  },

  initializeSortable() {
    if (this.el.sortable) return; // Prevent double initialization

    // Disable dragging on touch devices, where it fights scrolling, unless the list drags by a handle only (`data-sortable-touch`)
    const isTouchDevice = 'ontouchstart' in window || navigator.maxTouchPoints > 0;
    if (isTouchDevice && !("sortableTouch" in this.el.dataset)) return;

    const hook = this;

    const options = {
      animation: 150,
      delay: 100,
      dragClass: "drag-item",
      ghostClass: "drag-ghost",
      draggable: "[data-sortable-item]",
      handle: "[data-sortable-handler]",
      onEnd: e => {
        // `e.to` is the list the item was dropped in, which is the list it started in unless lists share a group
        const params = {
          old_index: e.oldIndex,
          new_index: e.newIndex,
          parent_item: hook.el.dataset.parent,
          source_item: e.item.dataset.item,
          target_parent: e.to.dataset.parent,
          target_order: [...e.to.children].map(el => el.dataset.item)
        };

        // Event should be "reorder_widget" or "reorder_sub_widget"
        const event_name = hook.el.dataset.event;
        if (event_name) {
          // a refused drop: put the item back, since an unchanged render sends no patch
          hook.pushEventTo(hook.el, event_name, params, reply => {
            if (reply && reply.refused) e.from.insertBefore(e.item, e.from.children[e.oldIndex] || null);
          });
        }
      }
    };

    // lists that share a `data-sortable-group` accept each other's items; with none, a list only reorders its own
    if (this.el.dataset.sortableGroup) options.group = this.el.dataset.sortableGroup;

    this.el.sortable = new Sortable(this.el, options);
  },

  destroyed() {
    if (this.onKeydown) this.el.removeEventListener("keydown", this.onKeydown);
    if (this.el.sortable) {
      this.el.sortable.destroy();
      this.el.sortable = null;
    }
  }
};

export { DraggableHooks };
