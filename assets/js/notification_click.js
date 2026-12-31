// A clicked push notification, handed to an open tab by the service worker (`notificationclick` in pwabuilder-sw.js).

// How long the socket of a tab that was in the background gets to reconnect before the page is loaded instead
const RECONNECT_TIMEOUT_MS = 5000;
const RECONNECT_CHECK_MS = 100;

// Opens the notification in this tab. Returns whether the message was one to handle, so the caller can answer the worker, which otherwise reloads the tab.
export function openNotification(data, env) {
  const { currentUserId, location, liveSocket } = env;
  if (data?.type !== "NAVIGATE" || typeof data.url !== "string") return false;

  const url = new URL(data.url, location.origin);
  if (url.origin !== location.origin) return false;

  const href = url.pathname + url.search + url.hash;

  // the profile is in the session cookie, which only a page load can change
  if (data.user_id && data.user_id !== currentUserId) {
    // the worker builds the same address when no tab can take the notification
    location.assign(`/switch-user/${encodeURIComponent(data.user_id)}?go=${encodeURIComponent(href)}`);
  } else if (url.href !== location.href) {
    navigate(href, liveSocket, location, env.setTimeout, RECONNECT_TIMEOUT_MS);
  }

  return true;
}

// Phoenix reconnects by itself once the tab is visible, so this only waits for it
function navigate(href, liveSocket, location, setTimeout, timeLeft) {
  if (liveSocket.main && liveSocket.isConnected()) {
    liveSocket.js().navigate(href);
  } else if (liveSocket.main && timeLeft > 0) {
    setTimeout(
      () => navigate(href, liveSocket, location, setTimeout, timeLeft - RECONNECT_CHECK_MS),
      RECONNECT_CHECK_MS,
    );
  } else {
    location.assign(href);
  }
}
