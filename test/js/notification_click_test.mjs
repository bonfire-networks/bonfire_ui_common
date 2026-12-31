import assert from "node:assert/strict";
import fs from "node:fs";
import test from "node:test";
import vm from "node:vm";

import { openNotification } from "../../assets/js/notification_click.js";

const ORIGIN = "https://bonfire.local";
const PATH = "/discussion/THREAD/reply/1/REPLY";
const SWITCH_PATH = `/switch-user/BOB?go=${encodeURIComponent(PATH)}`;

// The page: what an open tab does when the worker hands it a clicked notification
function page({ user = "BOB", at = "/feed", connected = true, main = {} } = {}) {
  const navigated = [];
  const loaded = [];
  const timers = [];
  const state = { connected };
  const env = {
    currentUserId: user,
    location: { origin: ORIGIN, href: ORIGIN + at, assign: (href) => loaded.push(href) },
    liveSocket: {
      main,
      isConnected: () => state.connected,
      js: () => ({ navigate: (href) => navigated.push(href) }),
    },
    setTimeout: (run, delay) => timers.push({ run, delay }),
  };
  const open = (data) => openNotification({ type: "NAVIGATE", url: ORIGIN + PATH, user_id: "BOB", ...data }, env);
  // runs timers until none is left, stopping early if the page never gives up
  const elapse = () => {
    for (let i = 0; timers.length && i < 1000; i++) timers.shift().run();
    assert.equal(timers.length, 0, "the page kept waiting");
  };
  return { open, elapse, navigated, loaded, timers, state };
}

test("the same profile's notification opens over the socket, without loading a page", () => {
  const { open, navigated, loaded } = page();
  assert.equal(open(), true);
  assert.deepEqual(navigated, [PATH]);
  assert.deepEqual(loaded, []);
});

test("another profile's notification goes through the profile switch", () => {
  const { open, navigated, loaded } = page({ user: "ALICE" });
  assert.equal(open(), true);
  assert.deepEqual(navigated, []);
  assert.deepEqual(loaded, [SWITCH_PATH]);
});

test("another profile's notification switches even when the page is already at its URL", () => {
  const { open, loaded } = page({ user: "ALICE", at: PATH });
  open();
  assert.deepEqual(loaded, [SWITCH_PATH]);
});

test("a page already at the URL as that profile stays as it is", () => {
  const { open, navigated, loaded } = page({ at: PATH });
  assert.equal(open(), true);
  assert.deepEqual(navigated, []);
  assert.deepEqual(loaded, []);
});

test("a disconnected page answers at once, and navigates when its socket is back", () => {
  const { open, elapse, navigated, loaded, timers, state } = page({ connected: false });
  assert.equal(open(), true);
  assert.deepEqual(navigated, []);
  assert.equal(timers.length, 1);
  state.connected = true;
  elapse();
  assert.deepEqual(navigated, [PATH]);
  assert.deepEqual(loaded, []);
});

test("a page whose socket doesn't come back loads the URL", () => {
  const { open, elapse, navigated, loaded } = page({ connected: false });
  open();
  elapse();
  assert.deepEqual(navigated, []);
  assert.deepEqual(loaded, [PATH]);
});

test("a page without a LiveView loads the URL without waiting", () => {
  const { open, loaded, timers } = page({ connected: false, main: null });
  open();
  assert.equal(timers.length, 0);
  assert.deepEqual(loaded, [PATH]);
});

test("a push that names no profile opens as the current one", () => {
  const { open, navigated } = page({ user: "ALICE" });
  open({ user_id: undefined });
  assert.deepEqual(navigated, [PATH]);
});

test("other messages and other sites are left alone", () => {
  const { open, navigated, loaded } = page();
  assert.equal(open({ type: "NOTIFICATION_CREATED" }), false);
  assert.equal(open({ url: "https://elsewhere.local/x" }), false);
  assert.deepEqual([...navigated, ...loaded], []);
});

// The worker: which window it picks, and what it falls back to
const workerSource = fs.readFileSync(new URL("../../assets/static/pwabuilder-sw.js", import.meta.url), "utf8");

async function click(data, windows = []) {
  const listeners = {};
  const opened = [];
  const context = {
    URL,
    MessageChannel: class {
      constructor() {
        this.port1 = {};
        this.port2 = { postMessage: () => this.port1.onmessage?.({}) };
      }
    },
    setTimeout: (run) => queueMicrotask(run),
    clearTimeout: () => {},
    navigator: {},
    caches: { open: async () => ({ match: async () => ({ text: async () => "0" }) }) },
    clients: {
      matchAll: async () => windows,
      openWindow: async (url) => opened.push(url),
    },
    self: {
      location: { origin: ORIGIN },
      registration: { getNotifications: async () => [] },
      addEventListener: (type, listener) => { listeners[type] = listener; },
    },
  };
  vm.runInNewContext(workerSource, context);

  let done;
  listeners.notificationclick({
    notification: { close() {}, data },
    waitUntil: (promise) => { done = promise; },
  });
  await done;
  return { opened };
}

function openWindow(path, { answers = true } = {}) {
  const client = {
    url: ORIGIN + path,
    asked: [],
    loaded: [],
    focused: 0,
    focus: async () => { client.focused++; return client; },
    postMessage: (message, [port]) => {
      client.asked.push(message);
      if (answers) port.postMessage("ok");
    },
    navigate: async (url) => { client.loaded.push(url); return client; },
  };
  return client;
}

const PUSH = { url: PATH, user_id: "BOB" };

test("with no window open, the notification opens through the profile switch", async () => {
  const { opened } = await click(PUSH);
  assert.deepEqual(opened, [ORIGIN + SWITCH_PATH]);
});

test("an open window is told the URL and the profile, and isn't reloaded", async () => {
  const client = openWindow("/feed");
  const { opened } = await click(PUSH, [client]);
  assert.equal(client.focused, 1);
  assert.equal(client.asked[0].url, ORIGIN + PATH);
  assert.equal(client.asked[0].user_id, "BOB");
  assert.deepEqual([...client.loaded, ...opened], []);
});

test("a window already at the URL is preferred, and still asked, as it may be another profile's", async () => {
  const other = openWindow("/feed");
  const there = openWindow(PATH);
  await click(PUSH, [other, there]);
  assert.equal(other.focused, 0);
  assert.equal(there.asked.length, 1);
});

test("a window that doesn't answer is loaded through the profile switch", async () => {
  const client = openWindow("/feed", { answers: false });
  await click(PUSH, [client]);
  assert.deepEqual(client.loaded, [ORIGIN + SWITCH_PATH]);
});

test("a push that names no profile opens its URL directly", async () => {
  const { opened } = await click({ url: PATH });
  assert.deepEqual(opened, [ORIGIN + PATH]);
});
