// as `.delayed-reveal` for the page's own notice: a short drop shows nothing. Not that class, since its element takes up room before it is seen
const SHOW_AFTER = 1500;

export default {
  // called again at every failed attempt to rejoin
  disconnected() {
    this.submitButton()?.setAttribute("aria-disabled", "true");
    this.timer ??= setTimeout(() => this.showLine(true), SHOW_AFTER);
  },

  // the composer itself is back, with its text and audience: later than the socket opening
  reconnected() {
    this.stopTimer();
    this.showLine(false);
    this.submitButton()?.removeAttribute("aria-disabled");
  },

  destroyed() {
    this.stopTimer();
  },

  stopTimer() {
    clearTimeout(this.timer);
    this.timer = null;
  },

  showLine(shown) {
    const line = this.el.querySelector("[data-role=composer_connection]");
    if (line) line.hidden = !shown;
  },

  submitButton() {
    return this.el.closest("form")?.querySelector("#submit_btn");
  },
};
