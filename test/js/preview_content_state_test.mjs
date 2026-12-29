import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import vm from "node:vm";

const hookUrl = new URL("../../lib/components/modals/preview_content_live.hooks.js", import.meta.url);
const rejoinPlaceSource = fs.readFileSync(
  new URL("../../assets/js/rejoin_place.js", import.meta.url),
  "utf8"
);
// both are ES modules: run as one script
const hookSource = `${rejoinPlaceSource.replace(/^export /gm, "")}\n${fs
  .readFileSync(hookUrl, "utf8")
  .replace(/^import .*$/gm, "")}`;

function listenerBag() {
  const listeners = new Map();
  return {
    add(type, fn) {
      if (!listeners.has(type)) listeners.set(type, []);
      listeners.get(type).push(fn);
    },
    dispatch(type, event = {}) {
      for (const fn of listeners.get(type) || []) fn(event);
    }
  };
}

function makePreviewElement(display = "none") {
  const attributes = new Map([["data-show", display === "none" ? "false" : "true"]]);
  return {
    style: { display },
    getAttribute(name) {
      return attributes.has(name) ? attributes.get(name) : null;
    },
    setAttribute(name, value) {
      attributes.set(name, String(value));
    },
    hasAttribute(name) {
      return attributes.has(name);
    },
    removeAttribute(name) {
      attributes.delete(name);
    },
    querySelector() {
      return null;
    }
  };
}

function loadPreviewState(
  currentHref = "http://bonfire.test/feed/local",
  {
    previewElement = null,
    mainElement = null,
    triggers = () => [],
    performance: performanceOverride
  } = {}
) {
  const store = new Map();
  const frames = [];
  const scrollCalls = [];
  const timers = new Map();
  const mutationObservers = [];
  const windowEvents = listenerBag();
  const documentEvents = listenerBag();
  let nextTimerId = 1;

  const location = {
    href: currentHref,
    origin: new URL(currentHref).origin,
    assign(url) {
      this.href = new URL(url, this.href).href;
    },
    reload() {
      this.reloaded = true;
    }
  };

  const history = {
    state: null,
    backCalls: 0,
    back() {
      this.backCalls++;
    },
    replaceState(state, _title, url) {
      this.state = state;
      location.href = new URL(url, location.href).href;
    },
    pushState(state, _title, url) {
      this.state = state;
      location.href = new URL(url, location.href).href;
    }
  };

  const document = {
    location,
    body: {},
    documentElement: { scrollHeight: 0, clientHeight: 0 },
    addEventListener(type, fn) {
      documentEvents.add(type, fn);
    },
    removeEventListener() {},
    querySelector(selector) {
      if (selector === "#preview_content") return previewElement;
      return null;
    },
    querySelectorAll() {
      return triggers();
    },
    getElementById(id) {
      return id === "main-content" ? mainElement : null;
    }
  };

  const performance = performanceOverride || {
    getEntriesByType() {
      return [{ name: "http://bonfire.test/feed/local" }];
    }
  };

  class MutationObserver {
    constructor(callback) {
      this.callback = callback;
      this.disconnected = false;
      mutationObservers.push(this);
    }

    observe() {}

    disconnect() {
      this.disconnected = true;
    }
  }

  const sessionStorage = {
    getItem(key) {
      return store.has(key) ? store.get(key) : null;
    },
    setItem(key, value) {
      store.set(key, String(value));
    },
    removeItem(key) {
      store.delete(key);
    }
  };

  const context = {
    console,
    Date,
    document,
    requestAnimationFrame(callback) {
      frames.push(callback);
    },
    JSON,
    MutationObserver,
    Number,
    performance,
    URL,
    getComputedStyle(el) {
      return { display: el?.style?.display ?? "none" };
    },
    clearTimeout(timerId) {
      timers.delete(timerId);
    },
    history,
    location,
    parseInt,
    sessionStorage,
    setTimeout(callback) {
      const timerId = nextTimerId++;
      timers.set(timerId, callback);
      return timerId;
    },
    window: {
      addEventListener(type, fn) {
        windowEvents.add(type, fn);
      },
      removeEventListener() {},
      getSelection() {
        return { toString: () => "" };
      },
      location,
      scrollTo(x, y) {
        scrollCalls.push([x, y]);
      }
    }
  };

  context.globalThis = context;

  const runnableSource = hookSource.replace(
    /export\s+\{[^}]+\};\s*$/,
    "globalThis.__previewState = previewState; globalThis.__previewUtils = utils; globalThis.__PreviewContainer = PreviewContainer; globalThis.__PreviewActivity = PreviewActivity;"
  );

  vm.runInNewContext(runnableSource, context, {
    filename: hookUrl.pathname
  });

  return {
    previewState: context.__previewState,
    previewUtils: context.__previewUtils,
    PreviewContainer: context.__PreviewContainer,
    PreviewActivity: context.__PreviewActivity,
    document,
    frames,
    scrollCalls,
    history,
    location,
    mutationObservers,
    sessionStorage,
    store,
    timers,
    window: context.window,
    windowEvents,
    documentEvents
  };
}

function previewContainerHook(PreviewContainer) {
  return {
    ...PreviewContainer,
    pushedEvents: [],
    pushEventTo(target, event, params) {
      this.pushedEvents.push({ target, event, params });
    },
    navigations: [],
    js() {
      return { navigate: (href) => this.navigations.push(href) };
    }
  };
}

function runPendingTimers(timers) {
  const pending = Array.from(timers.entries());
  for (const [id, fn] of pending) {
    timers.delete(id);
    fn();
  }
}

test("stores one same-origin JSON session and builds preview history state", () => {
  const { previewState, sessionStorage, history } = loadPreviewState();

  const session = previewState.save(
    "http://bonfire.test/feed/local",
    "/post/01TEST",
    "42"
  );
  const historyState = previewState.historyState(session);

  assert.deepEqual(JSON.parse(JSON.stringify(session)), {
    entryUrl: "http://bonfire.test/feed/local",
    previewUrl: "http://bonfire.test/post/01TEST",
    previousScroll: 42
  });

  assert.deepEqual(
    JSON.parse(sessionStorage.getItem(previewState.storageKey)),
    JSON.parse(JSON.stringify(session))
  );
  assert.deepEqual(JSON.parse(JSON.stringify(historyState)), {
    bonfirePreview: true,
    entryUrl: "http://bonfire.test/feed/local",
    previewUrl: "http://bonfire.test/post/01TEST",
    previousScroll: 42
  });

  // LiveView bookkeeping is carried through, offset by the half-step that
  // keeps back/forward direction detection exact from both neighbours.
  history.state = { position: 3, type: "redirect", backType: "patch" };
  const carried = previewState.historyState(session);
  assert.equal(carried.position, 3.5);
  assert.equal(carried.type, "redirect");
  assert.equal(carried.backType, "patch");
});

test("uses the shared motion curve and bypasses transitions for keyboard paths", () => {
  const { previewUtils } = loadPreviewState();

  assert.equal(
    previewUtils.opacityTransition(previewUtils.timing.standardTransition),
    // the house curve, through its theme token (`--ease-out-expo` in app.css)
    "opacity 180ms var(--ease-out-expo)"
  );
  assert.equal(
    previewUtils.opacityTransition(previewUtils.timing.standardTransition, false),
    "none"
  );
});

test("refuses invalid or cross-origin preview session URLs", () => {
  const { previewState, sessionStorage } = loadPreviewState();

  assert.equal(
    previewState.save("https://evil.test/feed", "/post/01TEST", 0),
    null
  );
  assert.equal(
    previewState.save("http://bonfire.test/feed", "https://evil.test/post/01TEST", 0),
    null
  );
  assert.equal(sessionStorage.getItem(previewState.storageKey), null);
});

test("detects current preview sessions and clears them on close", () => {
  const { previewState, sessionStorage, window } = loadPreviewState("http://bonfire.test/feed/local");

  const session = previewState.save(
    "http://bonfire.test/feed/local",
    "/post/01TEST",
    0
  );

  assert.equal(previewState.isCurrent(session), false);
  window.location.href = "http://bonfire.test/post/01TEST";
  assert.equal(previewState.isCurrent(session), true);

  previewState.clear();

  assert.equal(sessionStorage.getItem(previewState.storageKey), null);
});

test("popping off the overlay entry closes it client-side and notifies the server", () => {
  const previewElement = makePreviewElement("block");
  const {
    PreviewContainer,
    history,
    location,
    previewState,
    sessionStorage,
    timers,
    windowEvents
  } = loadPreviewState("http://bonfire.test/post/01TEST", { previewElement });

  const session = previewState.save(
    "http://bonfire.test/feed/local",
    "/post/01TEST",
    42
  );
  history.state = previewState.historyState(session);

  const hook = previewContainerHook(PreviewContainer);
  hook.mounted();
  assert.equal(hook.pushedEvents.length, 0);

  // The browser pops back to the feed entry.
  location.href = session.entryUrl;
  history.state = { type: "redirect", position: 3 };
  windowEvents.dispatch("popstate", { state: history.state });

  assert.equal(previewElement.style.display, "none");
  assert.equal(previewElement.getAttribute("data-show"), "false");
  assert.deepEqual(
    JSON.parse(JSON.stringify(hook.pushedEvents)),
    [{ target: "#preview_content", event: "close", params: {} }]
  );
  assert.equal(location.reloaded, undefined);
  assert.equal(history.backCalls, 0);

  runPendingTimers(timers);
  assert.equal(sessionStorage.getItem(previewState.storageKey), null);
});

test("Escape closes a visible overlay and consumes its history entry", () => {
  const previewElement = makePreviewElement("block");
  const {
    PreviewContainer,
    history,
    previewState,
    documentEvents
  } = loadPreviewState("http://bonfire.test/post/01TEST", { previewElement });

  const session = previewState.save(
    "http://bonfire.test/feed/local",
    "/post/01TEST",
    0
  );
  history.state = previewState.historyState(session);

  const hook = previewContainerHook(PreviewContainer);
  hook.mounted();

  // A prevented Escape (widget inside the preview) must not close it.
  documentEvents.dispatch("keydown", { key: "Escape", defaultPrevented: true });
  assert.equal(previewElement.style.display, "block");

  documentEvents.dispatch("keydown", { key: "Escape", defaultPrevented: false });

  assert.equal(previewElement.style.display, "none");
  assert.equal(history.backCalls, 1);
  assert.deepEqual(
    JSON.parse(JSON.stringify(hook.pushedEvents)),
    [{ target: "#preview_content", event: "close", params: {} }]
  );
});

test("dead same-URL pop onto an orphaned entry consumes it", () => {
  const previewElement = makePreviewElement("none");
  const { history, location, previewState, windowEvents } = loadPreviewState(
    "http://bonfire.test/post/01TEST",
    { previewElement }
  );

  const session = previewState.save(
    "http://bonfire.test/feed/local",
    "/post/01TEST",
    0
  );

  // The pop lands on the marked entry without changing the URL and with no
  // overlay showing: the swipe would otherwise be a dead gesture.
  windowEvents.dispatch("popstate", { state: previewState.historyState(session) });

  assert.equal(history.backCalls, 1);
  assert.equal(location.reloaded, undefined);
});

test("cross-URL pop onto a marked entry strips the marker instead of recovering", () => {
  const previewElement = makePreviewElement("none");
  const {
    history,
    location,
    previewState,
    sessionStorage,
    windowEvents
  } = loadPreviewState("http://bonfire.test/other/page", { previewElement });

  const session = previewState.save(
    "http://bonfire.test/feed/local",
    "/post/01TEST",
    0
  );
  const marked = previewState.historyState(session);

  // Simulate traversal: the URL changes to the marked entry's URL.
  location.href = session.previewUrl;
  history.state = marked;
  windowEvents.dispatch("popstate", { state: marked });

  assert.equal(history.backCalls, 0);
  assert.equal(location.reloaded, undefined);
  assert.equal(history.state.bonfirePreview, undefined);
  assert.equal(sessionStorage.getItem(previewState.storageKey), null);
});

test("reconnect with a preview open goes to the previewed post's own page, whether or not the feed still has it", () => {
  const trigger = { getAttribute: () => "/post/01TEST" };

  for (const triggers of [[trigger], []]) {
    const previewElement = makePreviewElement("block");
    const { PreviewContainer, history, location, previewState, timers } = loadPreviewState(
      "http://bonfire.test/post/01TEST",
      { previewElement, triggers: () => triggers }
    );
    const session = previewState.save("http://bonfire.test/feed/local", "/post/01TEST", 42);
    history.state = previewState.historyState(session);

    const hook = previewContainerHook(PreviewContainer);
    hook.mounted();
    // the rejoin renders the feed's page, with the preview closed
    previewElement.style.display = "none";
    hook.reconnected();
    runPendingTimers(timers);

    assert.deepEqual(hook.navigations, [session.previewUrl]);
    assert.deepEqual(hook.pushedEvents, []);
    // still covering the feed until the page is there
    assert.equal(previewElement.style.display, "block");
    assert.equal(location.reloaded, undefined);
  }
});

test("reconnect with no preview open stays on the page", () => {
  const previewElement = makePreviewElement("none");
  const { PreviewContainer, timers } = loadPreviewState("http://bonfire.test/feed/local", {
    previewElement
  });

  const hook = previewContainerHook(PreviewContainer);
  hook.mounted();
  hook.reconnected();
  runPendingTimers(timers);

  assert.deepEqual(hook.navigations, []);
});

test("reconnect with a preview that no longer matches the address closes it", () => {
  const previewElement = makePreviewElement("block");
  const { PreviewContainer, timers } = loadPreviewState("http://bonfire.test/feed/local", {
    previewElement
  });

  const hook = previewContainerHook(PreviewContainer);
  hook.mounted();
  hook.reconnected();
  runPendingTimers(timers);

  assert.deepEqual(hook.navigations, []);
  assert.equal(previewElement.style.display, "none");
});

test("server re-rendering a client-closed overlay gets re-hidden and re-notified", () => {
  const previewElement = makePreviewElement("none");
  const { PreviewContainer } = loadPreviewState(
    "http://bonfire.test/feed/local",
    { previewElement }
  );

  const hook = previewContainerHook(PreviewContainer);
  hook.mounted();
  assert.equal(hook.pushedEvents.length, 0);

  // A stale server render flips the overlay visible after the client closed it.
  previewElement.style.display = "block";
  hook.updated();

  assert.equal(previewElement.style.display, "none");
  assert.deepEqual(
    JSON.parse(JSON.stringify(hook.pushedEvents)),
    [{ target: "#preview_content", event: "close", params: {} }]
  );
});

function makeMainElement(classes = []) {
  const classSet = new Set(classes);
  return {
    classSet,
    classList: {
      remove(name) {
        classSet.delete(name);
      }
    },
    style: {
      removeProperty(name) {
        delete this[name];
      }
    }
  };
}

// A feed post's hook, tapped once on its text.
function tapFeedPost(loaded) {
  const trigger = { getAttribute: () => "/post/01TEST" };
  const el = {
    dataset: { href: "/post/01TEST" },
    addEventListener() {},
    querySelector: (selector) => (selector === ".open_preview_link" ? trigger : null)
  };
  loaded.window.liveSocket = { isConnected: () => true };

  const hook = { ...loaded.PreviewActivity, el, pushedEvents: [] };
  hook.pushEventTo = (target, event, params) => hook.pushedEvents.push({ target, event, params });
  hook.mounted();

  const target = { closest: (selector) => (selector === "article" ? el : null) };
  hook.handleClick({ target, button: 0, defaultPrevented: false, preventDefault() {} });
  return hook;
}

function runFrame(frames) {
  frames.splice(0).forEach((callback) => callback());
}

// A click on a LiveView link inside a card whose preview is at /post/01TEST#, with or without something to preview it in.
function clickCardLink(href, { previewable = true } = {}) {
  const loaded = loadPreviewState("http://bonfire.test/events", {
    previewElement: makePreviewElement("none")
  });
  loaded.window.liveSocket = { isConnected: () => true };

  const trigger = { getAttribute: () => "/post/01TEST#" };
  const el = {
    dataset: { href: "/post/01TEST#" },
    addEventListener() {},
    querySelector: () => (previewable ? trigger : null)
  };
  const hook = { ...loaded.PreviewActivity, el, pushedEvents: [] };
  hook.pushEventTo = (target, event, params) => hook.pushedEvents.push({ target, event, params });
  hook.mounted();

  const anchor = {
    classList: { contains: () => false },
    dataset: { phxLink: "redirect" },
    getAttribute: (name) => (name === "href" ? href : null)
  };
  const event = {
    target: { closest: (selector) => (selector === "a" ? anchor : null) },
    button: 0,
    defaultPrevented: false,
    preventDefault() {
      this.defaultPrevented = true;
    },
    // LiveView follows its links from a listener on the window, so only stopping the click here stops it
    propagationStopped: false,
    stopPropagation() {
      this.propagationStopped = true;
    }
  };
  hook.handleClick(event);

  return { event, pushed: hook.pushedEvents.map((pushed) => pushed.event), href: loaded.location.href };
}

test("a link to what the card previews opens the preview, and LiveView doesn't follow it", () => {
  const { event, pushed } = clickCardLink("/post/01TEST");

  assert.deepEqual(pushed, ["open"]);
  assert.equal(event.defaultPrevented, true);
  assert.equal(event.propagationStopped, true);
});

test("a link elsewhere in the card is left alone", () => {
  for (const href of ["/@someone", "/post/01TEST/reply/1", "/post/01TEST#comments"]) {
    const { event, pushed } = clickCardLink(href);

    assert.deepEqual(pushed, [], href);
    assert.equal(event.defaultPrevented, false, href);
    assert.equal(event.propagationStopped, false, href);
  }
});

test("with nothing to preview it in, a link to what the card shows is left to LiveView", () => {
  const { event, pushed, href } = clickCardLink("/post/01TEST", { previewable: false });

  assert.deepEqual(pushed, []);
  assert.equal(event.defaultPrevented, false);
  assert.equal(event.propagationStopped, false);
  assert.equal(href, "http://bonfire.test/events");
});

test("a tap paints the loading state first and resets the scroll after that paint", () => {
  const previewElement = makePreviewElement("none");
  const loaded = loadPreviewState("http://bonfire.test/feed/local", { previewElement });

  const hook = tapFeedPost(loaded);

  assert.equal(previewElement.style.display, "block");
  assert.equal(hook.pushedEvents[0].event, "open");
  assert.deepEqual(loaded.scrollCalls, []);

  // the first frame callback runs before the paint, so it must not reset yet
  runFrame(loaded.frames);
  assert.deepEqual(loaded.scrollCalls, []);

  runFrame(loaded.frames);
  assert.deepEqual(loaded.scrollCalls, [[0, 0]]);
});

test("the page under the preview gets display:none, and closing restores it", () => {
  const mainElement = makeMainElement();
  const { previewUtils } = loadPreviewState("http://bonfire.test/feed/local", {
    previewElement: makePreviewElement("none"),
    mainElement
  });

  previewUtils.showLoadingState();
  // not visibility:hidden, which is inherited and restyles the whole feed
  assert.equal(mainElement.style.display, "none");
  assert.equal(mainElement.style.visibility, undefined);

  previewUtils.hidePreviewNow();
  assert.equal(mainElement.style.display, undefined);
});

test("closing also drops the server's hidden class, so the feed doesn't wait for the server", () => {
  // the open patch swaps our inline display:none for `hidden: @hide_main`
  const mainElement = makeMainElement(["flex", "hidden"]);
  const { previewUtils } = loadPreviewState("http://bonfire.test/feed/local", {
    previewElement: makePreviewElement("block"),
    mainElement
  });

  previewUtils.hidePreviewNow();

  assert.deepEqual([...mainElement.classSet], ["flex"]);
});

// An open preview at /post/01TEST, entered from the feed scrolled to `previousScroll`.
function openPreviewSession(previousScroll, scrollRoot) {
  const previewElement = makePreviewElement("block");
  const loaded = loadPreviewState("http://bonfire.test/post/01TEST", {
    previewElement,
    mainElement: makeMainElement(["hidden"])
  });
  loaded.document.documentElement = scrollRoot;
  const session = loaded.previewState.save("http://bonfire.test/feed/local", "/post/01TEST", previousScroll);
  loaded.history.state = loaded.previewState.historyState(session);

  const hook = previewContainerHook(loaded.PreviewContainer);
  hook.mounted();
  return { ...loaded, hook, previewElement };
}

test("Escape restores the feed's scroll once, in the same frame, with no retry when the page is tall enough", () => {
  const scrollRoot = { scrollHeight: 5000, clientHeight: 900, scrollTop: 0 };
  const { documentEvents, frames, hook } = openPreviewSession(2500, scrollRoot);

  documentEvents.dispatch("keydown", { key: "Escape", defaultPrevented: false });

  assert.equal(scrollRoot.scrollTop, 2500);
  assert.equal(frames.length, 0);
  assert.equal(hook.pushedEvents.filter((p) => p.event === "close").length, 1);
});

test("a page still too short gets the reachable offset now and the rest on later frames", () => {
  const scrollRoot = { scrollHeight: 2000, clientHeight: 900, scrollTop: 0 };
  const { documentEvents, frames } = openPreviewSession(2500, scrollRoot);

  documentEvents.dispatch("keydown", { key: "Escape", defaultPrevented: false });
  assert.equal(scrollRoot.scrollTop, 1100);
  assert.equal(frames.length, 1);

  scrollRoot.scrollHeight = 4000;
  runFrame(frames);
  assert.equal(scrollRoot.scrollTop, 2500);
  assert.equal(frames.length, 0);
});

test("the retry yields once something else moves the page", () => {
  const scrollRoot = { scrollHeight: 2000, clientHeight: 900, scrollTop: 0 };
  const { documentEvents, frames } = openPreviewSession(2500, scrollRoot);

  documentEvents.dispatch("keydown", { key: "Escape", defaultPrevented: false });
  scrollRoot.scrollTop = 300; // the reader scrolled
  scrollRoot.scrollHeight = 4000;
  runFrame(frames);

  assert.equal(scrollRoot.scrollTop, 300);
});

test("while closing, a stale render that re-shows the overlay is re-hidden without a second close", () => {
  const scrollRoot = { scrollHeight: 5000, clientHeight: 900, scrollTop: 0 };
  const { documentEvents, hook, previewElement } = openPreviewSession(0, scrollRoot);

  documentEvents.dispatch("keydown", { key: "Escape", defaultPrevented: false });
  // the reply to "close" renders before the server's hide_main: false
  previewElement.style.display = "block";
  hook.updated();

  assert.equal(previewElement.style.display, "none");
  assert.equal(hook.pushedEvents.filter((p) => p.event === "close").length, 1);
});

// Keyboard focus across the preview (WCAG 2.4.3, plan step 2.8).
function focusable(name) {
  return { name, isConnected: true, focused: 0, focus() { this.focused++; } };
}

function openWithKeyboardFocus(loaded, link, back) {
  loaded.document.activeElement = link;
  const querySelector = loaded.document.querySelector;
  loaded.document.querySelector = (selector) =>
    selector.includes("[data-role=page_header_back]") ? back : querySelector(selector);
  tapFeedPost(loaded);
  runFrame(loaded.frames);
}

test("opening moves focus to the preview's back button, and Escape gives it back to the link", () => {
  const mainElement = { ...makeMainElement(), ...focusable("main") };
  const loaded = loadPreviewState("http://bonfire.test/feed/local", {
    previewElement: makePreviewElement("none"),
    mainElement
  });
  const link = focusable("link");
  const back = focusable("back");

  openWithKeyboardFocus(loaded, link, back);
  assert.equal(back.focused, 1);

  loaded.documentEvents.dispatch("keydown", { key: "Escape", defaultPrevented: false });
  assert.equal(link.focused, 1);
  assert.equal(mainElement.focused, 0);
});

test("when the link that opened the preview is gone, closing focuses the main content", () => {
  const mainElement = { ...makeMainElement(), ...focusable("main") };
  const loaded = loadPreviewState("http://bonfire.test/feed/local", {
    previewElement: makePreviewElement("none"),
    mainElement
  });
  const link = focusable("link");

  openWithKeyboardFocus(loaded, link, focusable("back"));
  link.isConnected = false;

  loaded.documentEvents.dispatch("keydown", { key: "Escape", defaultPrevented: false });
  assert.equal(link.focused, 0);
  assert.equal(mainElement.focused, 1);
});
