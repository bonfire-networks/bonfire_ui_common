// Keeps the reader's place in a streamed list (a feed, a thread) when the socket reconnects. LiveView clears streamed entries on every join, so each list tells the server what it shows, the server brings that back in the join itself, and the list then scrolls it back to where it was.
//
// Page memory only: a rejoin is this same page, a reload starts over.

// how far below the top of the screen the first entry may start for the list to still count as being at its top
const TOP_TOLERANCE_PX = 10;

const lists = new Set();
const places = new Map();
// what `carryPlaces` keeps for the page the reader is taken to: param => { name: value }
const carried = new Map();

const placeKey = (param, name) => `${param}:${name}`;

// A list on the page:
// - param: the connection param its place is sent in, one per kind of list
// - name(): which list it is within that param (eg. the feed's name), nothing when it shouldn't be sent
// - visible(): what `findVisible` gives for its entries
// - entryId(el): the id of an entry
// - value(id): what to send for the entry on screen, "" when the list is at its top
export function trackPlace(list) {
  lists.add(list);
  // it is on the page now, so it speaks for itself from here on
  carried.delete(list.param);
}

export function untrackPlace(list) {
  lists.delete(list);
}

// The entries on screen, and whether the list is at its top. `elements` are in page order, without hidden ones: those have an empty rect, which would make the first one look like the top of the screen.
export function findVisible(elements) {
  const items = [];
  const first = elements[0];
  const isTop = !first || first.getBoundingClientRect().top >= -TOP_TOLERANCE_PX;

  for (const el of elements) {
    const rect = el.getBoundingClientRect();
    if (rect.bottom <= 0) continue;
    if (rect.top > window.innerHeight) break;
    items.push(el);
  }

  return { items, isTop };
}

// Read by bonfire_live.js for every join's params, so the place is the one at the reconnect, not at the drop. Sent on every join: the server uses it only when `_mounts` > 0 (a rejoin), so no client-side "socket dropped" flag is needed, which LiveView's `disconnected` callback could not reliably provide (skipped while the page counts as unloading).
export function rejoinParams() {
  const params = {};

  for (const list of lists) {
    const name = list.name();
    if (!name) continue;

    const { items, isTop } = list.visible();
    const id = isTop || !items.length ? "" : list.entryId(items[0]);
    const value = list.value(id);

    if (id) {
      const offset = items[0].getBoundingClientRect().top;
      places.set(placeKey(list.param, name), { param: list.param, name, id, offset, value });
    } else {
      places.delete(placeKey(list.param, name));
    }

    params[list.param] = { ...params[list.param], [name]: value };
  }

  for (const [param, values] of carried) {
    params[param] = { ...values, ...params[param] };
    params[`${param}_carried`] = true;
  }

  return params;
}

// For a list that a reconnect removed from the page, right before taking the reader to a page that has it: its place at the reconnect is sent with that page's first join, marked as carried because the server otherwise uses places only on a rejoin. Lasts until such a list is on the page.
export function carryPlaces(param) {
  const values = {};
  for (const place of places.values()) {
    if (place.param === param) values[place.name] = place.value;
  }
  if (Object.keys(values).length) carried.set(param, values);
}

// The place recorded for the list, if it is the entry the server brought back. Given once, so a later update doesn't move the reader again.
export function takePlace(param, name, id) {
  const key = placeKey(param, name);
  const place = places.get(key);
  if (!place || place.id !== id) return null;

  places.delete(key);
  return place;
}

export function scrollToOffset(el, offset) {
  const delta = el.getBoundingClientRect().top - offset;
  window.scrollTo({ top: window.scrollY + delta, behavior: "auto" });
}
