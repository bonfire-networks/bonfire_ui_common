// first include JS shared with non_live pages
import "./bonfire_common";

// then define live JS
import { Socket } from "../../../../deps/phoenix";
import { LiveSocket } from "../../../../deps/phoenix_live_view";
import NProgress from "nprogress";

// for JS features & extensions to hook into LiveView
let Hooks = {};

// Import and register hooks BEFORE creating LiveSocket
import { CopyHooks } from "./copy";
import { TooltipHooks } from "./tooltip";
import { DraggableHooks } from "./draggable_widget";
import { ScrollHooks } from "./scroll.js";
import { TranslateHooks } from "./translate.js";
import { KeyboardShortcutHooks } from "./keyboard_shortcuts.js";
import { IframeResizeHooks } from "./iframe_resize.js";
import { InlineComposerHooks } from "./inline_composer.js";
import { RadioGroupHooks } from "./radio_group.js";
import {
  collectBonfireParams,
  setBonfireParam,
  getBonfireParam,
  removeBonfireParam,
  evictExpiredBonfireParams,
} from "./local_storage_params";
import { setupLiveSocketLifecycle } from "./live_socket_lifecycle.js";
import { setupPullToRefresh } from "./pull_to_refresh.js";
import { onDocumentPatch, setupViewTransitions } from "./view_transitions.js";
import { setupHideLeavingPage } from "./leaving_page.js";
// the flavour's extension hooks, imported by bare paths (eg. `bonfire_geolocate/assets/js/extension`), which the build's NODE_PATH resolves from a clone in `extensions/` first, then `forks/`, then `deps/`
import { ExtensionHooks } from "../../../../config/current_flavour/deps.hooks.js";
import ComponentHooks from "../../../../config/current_flavour/assets/hooks/index.js";

Object.assign(
  Hooks,
  ExtensionHooks,
  DraggableHooks,
  ComponentHooks,
  CopyHooks,
  TooltipHooks,
  ScrollHooks,
  TranslateHooks,
  KeyboardShortcutHooks,
  IframeResizeHooks,
  InlineComposerHooks,
  RadioGroupHooks,
);

console.log("Registered LiveView hooks:", Object.keys(Hooks));

// Universal JS executor - uses LiveView JS if connected, vanilla JS if not
window.JS_exec = function (lv_js_b64, vanilla_js_b64) {
  if (window.liveSocket && window.liveSocket.isConnected()) {
    // Execute LiveView JS command on the triggering element
    const lv_js = atob(lv_js_b64);
    liveSocket.execJS(this, lv_js);
  } else {
    // Execute vanilla JS using Function constructor (rather than eval)
    const vanilla_js = atob(vanilla_js_b64);
    new Function(vanilla_js).call(this);
  }
};
// let JS_exec = (selector, event) => {
// 	document
// 		.querySelectorAll(selector)
// 		.forEach((el) => liveSocket.execJS(el, event));
// };

let JS_exec_attr_event = (selector, attr) => {
  document.querySelectorAll(selector).forEach((el) => {
    // console.log(attr);
    let event = el.getAttribute(attr);
    // console.log(el);
    // console.log(event);
    liveSocket.execJS(el, event);
  });
};

// Editor inputs opt into local draft persistence by carrying this attribute
// (so new editor extensions get drafts by marking their value-carrying input,
// without touching this file).
const DRAFT_INPUT_SELECTOR = "[data-persist-draft]";

// Identifies which composer context a local draft belongs to: the reply target
// when replying (hidden form field, or data attribute on inline composers),
// otherwise a single "new" bucket.
function composerDraftKey(el) {
  const form = el.closest("form");
  return (
    form?.querySelector('[name="reply_to[reply_to_id]"]')?.value ||
    el.closest("[data-reply-to-id]")?.dataset.replyToId ||
    "new"
  );
}

// Returns the locally-saved draft for el's composer context, but only when the
// editor is empty — never overwrites server-provided or in-progress text.
// Editors call this on mount; the save side is the delegated listener below.
function getComposerDraft(el) {
  if (!el || (el.value || "").trim()) return null;
  return getBonfireParam("draft", composerDraftKey(el));
}

// Expose localStorage param helpers globally for hooks in other extensions
window.Bonfire = Object.assign(window.Bonfire || {}, {
  setBonfireParam,
  getBonfireParam,
  removeBonfireParam,
  getComposerDraft,
});

// Drafts whose composer context is never reopened are otherwise immortal
// (eviction normally happens on read)
(window.requestIdleCallback || window.setTimeout)(() =>
  evictExpiredBonfireParams("draft"),
);

const dispatchLifecycleFlush = (trigger, event) => {
  window.dispatchEvent(
    new CustomEvent("bonfire:lifecycle:flush", {
      detail: {
        trigger,
        persisted: event && event.persisted === true,
        visibilityState: document.visibilityState,
      },
    }),
  );
};

window.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "hidden")
    dispatchLifecycleFlush("visibilitychange");
});
window.addEventListener(
  "pagehide",
  (event) => dispatchLifecycleFlush("pagehide", event),
  { capture: true },
);

// Absent on session-less embeds (they auth via bonfire_embed_token), so read defensively.
let csrfMeta = document.querySelector("meta[name='csrf-token']");
let csrfToken = csrfMeta ? csrfMeta.getAttribute("content") : null;

// For cross-origin iframe embeds: if the page was loaded with a
// `?bonfire_embed_token=...` param, connect to the session-less `/embed_live`
// socket and forward the token so the LV mount can authenticate the user
// (the browser blocks the SameSite=Lax session cookie on the WS upgrade
// from a third-party iframe, making `/live` unreachable for these pages).
let embedToken = new URLSearchParams(window.location.search).get(
  "bonfire_embed_token",
);
let socketPath = embedToken ? "/embed_live" : "/live";

// let random_socket_id = if (window.Gon !== undefined) {
//   window.Gon.getAsset("random_socket_id"
// }
let liveSocket = new LiveSocket(socketPath, Socket, {
  timeout: 60000,
  disconnectedTimeout: 2500,
  params: () => ({
    _csrf_token: csrfToken,
    ...(embedToken ? { bonfire_embed_token: embedToken } : {}),
    ...collectBonfireParams(),
    // the browser's time zone (IANA, eg. "Europe/London"), so dates the server works out (eg. "today" in feed filters) are the viewer's
    timezone: (() => {
      try {
        return Intl.DateTimeFormat().resolvedOptions().timeZone;
      } catch (_e) {
        return undefined;
      }
    })(),
    // the feeds on the page and the post each shows (FeedScrollTracker, read now, never stored); the server uses them only on a rejoin, to bring the feed back in place instead of empty
    ...(window.Bonfire?.feedRejoinParams?.() || {}),
  }),
  dom: {
    onDocumentPatch,
    onBeforeElUpdated(from, to) {
      if (from._x_dataStack) {
        window.Alpine.clone(from, to);
      }
    },
  },
  hooks: Hooks,
});

setupLiveSocketLifecycle(liveSocket);

setupViewTransitions();

setupHideLeavingPage(liveSocket);

// Self-noops outside PWA standalone mode / non-touch devices
setupPullToRefresh(liveSocket);

// Show progress bar on live navigation and form submits
// Only displays if still loading after 120 msec
let topBarScheduled = undefined;
window.addEventListener("phx:page-loading-start", (e) => {
  // Reconnects/errors are surfaced by #connection-status instead — the nav
  // progress bar flashing on every brief socket drop reads as a page load.
  if (e.detail?.kind === "error") return;
  if (!topBarScheduled) {
    topBarScheduled = setTimeout(() => NProgress.start(), 120);
  }
});
window.addEventListener("phx:page-loading-stop", () => {
  clearTimeout(topBarScheduled);
  topBarScheduled = undefined;
  NProgress.done();
});

// Back/forward scroll restoration: LiveView applies `state.scroll` only once,
// before streamed content (feed postloads) exists, so it clamps toward 0.
// Retry its stored offset until the page is tall enough.
let navRestoreGeneration = 0;

function retryScrollRestore(target) {
  const generation = ++navRestoreGeneration;
  const deadline = Date.now() + 3000;
  let baseline = null;
  const attempt = () => {
    if (generation !== navRestoreGeneration) return;
    const el = document.scrollingElement || document.documentElement;
    // Yield on any outside movement (user, feed auto-resume) after frame one.
    if (baseline === null) {
      baseline = el.scrollTop;
    } else if (el.scrollTop !== baseline) {
      return;
    }
    if (el.scrollHeight - el.clientHeight >= target) {
      el.scrollTop = target;
      return;
    }
    if (Date.now() < deadline) requestAnimationFrame(attempt);
  };
  requestAnimationFrame(attempt);
}

function storedNavScroll() {
  const state = history.state;
  // Synthetic preview entries manage their own scroll.
  if (!state || state.bonfirePreview) return null;
  return typeof state.scroll === "number" && state.scroll > 0 ? state.scroll : null;
}

window.addEventListener("phx:navigate", ({ detail }) => {
  // Any navigation supersedes a pending restore.
  navRestoreGeneration++;
  if (!detail?.pop) return;

  const target = storedNavScroll();
  if (target != null) retryScrollRestore(target);
});

// Same retry for full loads onto an entry with a stored offset (e.g. the
// disconnected-popstate fallback below).
window.addEventListener("load", () => {
  const target = storedNavScroll();
  if (target != null) retryScrollRestore(target);
});

// LiveView's popstate handler remounts over the websocket with no
// disconnected fallback (its click paths do Browser.redirect). On mobile the
// socket is often dead right after a back-swipe resumes a suspended page →
// blank through the reconnect backoff, then a racy rejoin. Registered before
// liveSocket.connect() so it runs ahead of LiveView's handler: on a dead
// socket, page-changing pops become a plain browser load instead.
window.addEventListener("popstate", (e) => {
  if (liveSocket.isConnected()) return;

  // Mirrors isNewLocation; same-document pops (hash-only, preview entries)
  // need no remount. currentLocation is unset until a first connect.
  const registered = liveSocket.currentLocation;
  if (!registered) return;
  if (
    registered.pathname + registered.search ===
    window.location.pathname + window.location.search
  ) {
    return;
  }

  e.stopImmediatePropagation();
  // location already shows the popped entry's URL at popstate time
  window.location.reload();
});

// To trigger JS commands from the server, eg using this in LV:
// push_event(socket, "js-exec", % {
//   to: "#my_spinner",
//   attr: "data-ok-done"
// })
// FIXME: see https://elixirforum.com/t/there-should-be-a-built-in-hook-for-running-exec-js-commands/59849/4
window.addEventListener("phx:js-exec-attr-event", ({ detail }) => {
  console.log(detail);
  JS_exec_attr_event(detail.to, detail.attr);
});

// Execute JS commands directly from the server
// Usage: push_event(socket, "js-exec", %{to: "#selector", js: JS.hide() |> JS.encode()})
window.addEventListener("phx:js-exec", ({ detail }) => {
  console.log("js-exec", detail);
  const target = document.querySelector(detail.to);
  if (target && detail.js) {
    liveSocket.execJS(target, detail.js);
  }
});

// Shared helper for CW textarea manipulation
// (visibility and button state are now server-controlled via show_cw/show_sensitive assigns)
function setCwTextarea(value) {
  const cwTextarea = document.querySelector("#smart_input_summary textarea");
  if (cwTextarea) cwTextarea.value = value;
}

// Persist composer drafts locally so text survives reloads, socket drops and
// mobile webview eviction. Saved here (one delegated listener covers every
// opted-in editor input, which all emit bubbling `input` events), restored by
// each editor on mount via getComposerDraft, cleared on post/reset.
const DRAFT_SAVE_DEBOUNCE_MS = 800;
let draftSaveTimer;
document.addEventListener("input", (e) => {
  const el = e.target;
  if (!el.matches?.(DRAFT_INPUT_SELECTOR)) return;
  clearTimeout(draftSaveTimer);
  draftSaveTimer = setTimeout(() => {
    if (!el.isConnected) return; // composer was closed/reset meanwhile
    const key = composerDraftKey(el);
    if (el.value.trim()) setBonfireParam("draft", key, el.value);
    else removeBonfireParam("draft", key);
  }, DRAFT_SAVE_DEBOUNCE_MS);
});

// Reset composer button state after posting
window.addEventListener("phx:smart_input:reset", () => {
  // Posted (or explicitly reset): the draft served its purpose
  clearTimeout(draftSaveTimer);
  const keys = new Set(
    [...document.querySelectorAll(DRAFT_INPUT_SELECTOR)].map(composerDraftKey),
  );
  // the floating composer's own key too: a type without an editor (e.g. a poll) has no input to find it by
  const composerForm = document.querySelector("#smart_input form");
  if (composerForm) keys.add(composerDraftKey(composerForm));
  keys.forEach((key) => removeBonfireParam("draft", key));
  // Reset the main smart input button to its default state
  JS_exec_attr_event("#main_smart_input_button", "phx-reset");
});


// Reset composer UI after posting
window.addEventListener("phx:smart_input:reset_sensitive", () => {
  setCwTextarea("");

  // Also clear title and scheduled_at input values (scheduled_at has a visible and a hidden input), and fields kept by phx-update="ignore" that opt in with data-role=reset_on_post
  [
    "#smart_input_post_title input",
    "#smart_input_scheduled_at input",
    "[data-role=reset_on_post] input",
    "[data-role=reset_on_post] textarea",
  ].forEach(
    (sel) => {
      document.querySelectorAll(sel).forEach((el) => (el.value = ""));
    },
  );
});

// datetime-local has no offset: submit it as UTC (scheduled posts, and any [data-role=local_datetime] with a [data-role=utc_value] beside it)
const localDatetimeSelector =
  "#smart_input_scheduled_at [data-role=scheduled_at_local], [data-role=local_datetime]";

document.addEventListener("change", (event) => {
  const local = event.target.closest?.(localDatetimeSelector);
  if (local) fillUtcValue(local);
});

// and again when the form is sent (in the capture phase, so before LiveView reads it): a value the browser restored, or a time zone cleared by the reset after the last post, had no change event. An empty input is skipped, as its hidden value may come from the server (eg. a prefilled scheduled_at)
document.addEventListener(
  "submit",
  (event) => {
    event.target
      .querySelectorAll?.(localDatetimeSelector)
      .forEach((local) => local.value && fillUtcValue(local));
  },
  true,
);

function fillUtcValue(local) {
  const hidden = local.matches("[data-role=local_datetime]")
    ? local.parentElement?.querySelector("input[data-role=utc_value]")
    : local
        .closest("#smart_input_scheduled_at")
        .querySelector("input[name=scheduled_at]");
  if (!hidden) return;

  const date = local.value ? new Date(local.value) : null;
  hidden.value = date && !isNaN(date) ? date.toISOString() : "";

  const zone = local.form?.querySelector("input[data-role=browser_timezone]");
  if (zone) zone.value = Intl.DateTimeFormat().resolvedOptions().timeZone || "";
}

// Focus the summary/CW field once the server has revealed it
window.addEventListener("phx:smart_input:focus_summary", () => {
  requestAnimationFrame(() =>
    document.querySelector("#smart_input_summary textarea")?.focus(),
  );
});

// Fill CW textarea when replying to a CW post
window.addEventListener("phx:smart_input:set_cw", ({ detail }) => {
  setCwTextarea(detail.cw || "");
});

// Clear CW textarea when replying to a non-CW post
window.addEventListener("phx:smart_input:clear_cw", () => {
  setCwTextarea("");
});

// window.addEventListener("phx:js-show", ({ detail }) => {
//   document.querySelectorAll(detail.to).forEach(el =>
//     JS_exec(detail.to, "show")
//     // JS.show(el)
//     // liveSocket.show(el)
//   )
// })

// Socket down: app.css shows the Offline pill (phx-disconnected doesn't run in its portal) and turns Post off
const setSocketOffline = (offline) => {
  document.documentElement.toggleAttribute("data-socket-offline", offline);
  const submit = document.getElementById("submit_btn");
  if (offline) submit?.setAttribute("aria-disabled", "true");
  else submit?.removeAttribute("aria-disabled");
};
// a composer submit sent offline is lost: block it before LiveView (on window) sees it
document.addEventListener(
  "submit",
  (e) => {
    if (e.target?.id !== "smart_input_form" || !document.documentElement.hasAttribute("data-socket-offline")) return;
    e.preventDefault();
    e.stopImmediatePropagation();
  },
  true,
);
liveSocket.getSocket().onError(() => setSocketOffline(true));
// a close without an error (eg. a heartbeat timeout) too
liveSocket.getSocket().onClose(() => setSocketOffline(true));
liveSocket.getSocket().onOpen(() => setSocketOffline(false));

const shouldAutoConnect = !document.querySelector(
  'script[data-live-socket="false"]',
);
if (shouldAutoConnect) {
  // connect if there are any LiveViews on the page
  console.log("LiveSocket connecting...");
  liveSocket.connect();
} else {
  // Otherwise we don't auto-connect, and wait for potential trigger
  console.log("LiveSocket *not* auto-connecting");
}

// Function to manually connect the socket
window.connectLiveSocket = function () {
  if (!liveSocket.isConnected()) {
    liveSocket.connect();
  }
};

// Function to disconnect if needed
window.disconnectLiveSocket = function () {
  if (liveSocket.isConnected()) {
    liveSocket.disconnect();
  }
};

// themeChange()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()

window.liveSocket = liveSocket;

// A tapped notification's URL (see `notificationclick` in pwabuilder-sw.js):
// navigate over the socket rather than reload, and ack so the worker doesn't.
if ("serviceWorker" in navigator) {
  navigator.serviceWorker.addEventListener("message", (event) => {
    const data = event.data;
    if (data?.type !== "NAVIGATE" || typeof data.url !== "string") return;

    const url = new URL(data.url, window.location.origin);
    if (url.origin !== window.location.origin) return;

    const href = url.pathname + url.search + url.hash;
    if (liveSocket.main && liveSocket.isConnected()) {
      liveSocket.js().navigate(href);
    } else {
      window.location.assign(href);
    }
    event.ports[0]?.postMessage("ok");
  });
}
