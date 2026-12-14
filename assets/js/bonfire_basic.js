import "./bonfire_common";

let Hooks = {};

// import { ImageHooks } from "./image"
import { CopyHooks } from "./copy";
import { TooltipHooks } from "./tooltip";
// carousel drag + prev/next buttons, for the Spotlight on static guest pages
import { ScrollHooks } from "./scroll.js";

// import { FeedHooks } from "./feed"
import * as c1 from "../../../../config/current_flavour/assets/hooks/Bonfire.UI.Common.PreviewContentLive.hooks";
// clamps long posts, bios and group descriptions, with Read more
import * as c2 from "../../../../config/current_flavour/assets/hooks/Bonfire.UI.Common.TruncatableLive.hooks";
// the guest header: inline links that don't fit go to the ☰ menu
import * as c3 from "../../../../config/current_flavour/assets/hooks/Bonfire.UI.Common.GuestBoardLive.hooks";
// moments: relative ("3 h ago", "in 3 h") and in the browser's time zone
import * as c4 from "../../../../config/current_flavour/assets/hooks/Bonfire.UI.Common.DateTimeLive.hooks";
// modals for guests (`OpenModalLive` with `enable_fallback`), eg. Subscribe in external app
import * as c5 from "../../../../config/current_flavour/assets/hooks/Bonfire.UI.Common.InlineModalLive.hooks";

// Universal JS executor - uses vanilla JS when there's no LiveView 
window.JS_exec = function (_lv_js, vanilla_js_b64) {
	// Execute vanilla JS using Function constructor (rather than eval)
	const vanilla_js = atob(vanilla_js_b64);
	new Function(vanilla_js).call(this);
};

function ns(hooks, nameSpace) {
	const updatedHooks = {};
	Object.keys(hooks).map(function (key) {
		updatedHooks[`${nameSpace}#${key}`] = hooks[key];
	});
	return updatedHooks;
}

let FeedHooks = ns(c1, "Bonfire.UI.Common.PreviewContentLive");
let TruncatableHooks = ns(c2, "Bonfire.UI.Common.TruncatableLive");
let GuestBoardHooks = ns(c3, "Bonfire.UI.Common.GuestBoardLive");
let DateTimeHooks = ns(c4, "Bonfire.UI.Common.DateTimeLive");
let InlineModalHooks = ns(c5, "Bonfire.UI.Common.InlineModalLive");

Object.assign(Hooks, CopyHooks, TooltipHooks, ScrollHooks, FeedHooks, TruncatableHooks, GuestBoardHooks, DateTimeHooks, InlineModalHooks);
// ImageHooks

// the part of a hook's `this.js()` our hooks use, done on the DOM directly: without LiveView there are no patches to survive
const plainJS = {
	setAttribute: (el, name, value) => el.setAttribute(name, value),
	removeAttribute: (el, name) => el.removeAttribute(name),
	addClass: (el, names) => el.classList.add(...String(names).split(/\s+/).filter(Boolean)),
	removeClass: (el, names) => el.classList.remove(...String(names).split(/\s+/).filter(Boolean)),
};

// run LiveView Hooks without LiveView
(function () {
	[...document.querySelectorAll("[phx-hook]")].map((hookEl) => {
		let hookName = hookEl.getAttribute("phx-hook");
		let hook = Hooks[hookName];

		if (hook) {
			let mountedFn = hook.mounted.bind({ ...hook, el: hookEl, js: () => plainJS });
			mountedFn();
		}
	});
})();

// attempt graceful degradation for LiveView click events without LiveView
// Collect all <meta name="session-param-*"> tags as extra params to pass with LiveHandler fallback requests.
// This lets server-rendered pages inject session-like context (e.g. go) for guests.
function getMetaParams() {
	return [...document.querySelectorAll("meta[name^='session-param-']")].reduce((obj, el) => {
		obj[el.getAttribute("name").substring(14)] = el.getAttribute("content");
		return obj;
	}, {});
}

function phxClick(event) {
	// event.preventDefault(); // Override the native event?
	let name = this.getAttribute("phx-click");
	if (name && typeof name === "string") {
		if (name.charAt(0) == "[") {
			name = JSON.parse(name)[0][1]["event"];
		}
		if (name && typeof name === "string") {
			let params = Object.assign(getMetaParams(), getPhxValues(this));
			window.top.location.href =
				"/LiveHandler/" +
				name.replace(":", "/") +
				"?" +
				new URLSearchParams(params).toString();
		}
	}
}

(function () {
	[...document.querySelectorAll("[phx-click]")].map((el) => {
		el.addEventListener("click", phxClick);
	});
})();

// attempt graceful degradation for LiveView submit events without LiveView

(function () {
	[...document.querySelectorAll("form[phx-submit]")].map((el) => {
		if (!el.getAttribute("action")) {
			let name = el.getAttribute("phx-submit");
			el.action = "/LiveHandler/" + name.replace(":", "/");
			if (!el.getAttribute("method")) {
				el.method = "get";
			}
		}
	});
})();

// keep the browser's time zone in a cookie, so the server knows it for requests that have no LiveView socket (a guest's, or a link followed from a page): only written when it changed
(function () {
	try {
		const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
		if (zone && !document.cookie.split("; ").includes("timezone=" + encodeURIComponent(zone))) {
			document.cookie =
				"timezone=" +
				encodeURIComponent(zone) +
				"; path=/; max-age=31536000; SameSite=Lax" +
				(location.protocol === "https:" ? "; Secure" : "");
		}
	} catch (e) {
		// no time zone support: the server falls back to the event's own zone
	}
})();

function getPhxValues(el) {
	// console.log(el);
	return el
		.getAttributeNames()
		.filter((name) => name.startsWith("phx-value-"))
		.reduce(
			(obj, name) => ({
				...obj,
				[name.substring(10)]: el.getAttribute(name),
			}),
			{},
		);
}
