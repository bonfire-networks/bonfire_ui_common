let pickerModule;
function loadPickerModule(url) {
  return (pickerModule ||= import(url).catch((error) => {
    pickerModule = null; // the next opening tries again
    throw error;
  }));
}

// as the library, which searches from two characters
const MIN_SEARCH_LENGTH = 2;

export default {
  mounted() {
    this.status = this.el.querySelector("[data-role=emoji_status]");
    // the panel is `display: none` while closed, whichever way it opens or closes
    this.sizeObserver = new ResizeObserver(() => {
      const open = this.el.offsetHeight > 0;
      if (open === !!this.isOpen) return;
      this.isOpen = open;
      if (open) this.load();
      else this.reset();
    });
    this.sizeObserver.observe(this.el);
    // the dropdown focuses this element on opening, which also closes the on-screen keyboard
    this.el.addEventListener("focus", () => this.focusSearch());
  },

  destroyed() {
    this.gone = true;
    this.sizeObserver?.disconnect();
    this.resultsObserver?.disconnect();
    this.picker?.remove();
  },

  async load() {
    if (this.loading) return;
    // asked at every opening: emojis can be added or archived while this composer stays open
    if (this.picker) return this.loadCustomEmojis();
    this.loading = true;
    this.say(null);
    try {
      const { createPicker } = await loadPickerModule(this.el.dataset.pickerBundle);
      if (this.gone) return;
      this.picker = createPicker({
        labels: this.el.dataset.language,
        language: this.el.dataset.emojiLanguage,
        dataSource: this.el.dataset.emojiList,
      });
      this.picker.addEventListener("emoji-click", (event) => this.pick(event.detail));
      this.el.prepend(this.picker);
      this.watchResults();
      this.watchList(this.picker);
      this.loadCustomEmojis();
      if (document.activeElement === this.el) this.focusSearch();
    } catch (error) {
      console.error("emoji picker: failed to load", error);
      this.say(this.el.dataset.failed);
    } finally {
      this.loading = false;
    }
  },

  // the library doesn't retry a list that failed to load: without its picker, the next opening starts again
  watchList(picker) {
    picker.database.ready().then(() => {
      if (picker !== this.picker) return;
      this.listReady = true;
      this.updateStatus();
    }, () => {
      if (this.gone || picker !== this.picker) return;
      this.resultsObserver?.disconnect();
      picker.remove();
      this.picker = null;
      this.shownEmojis = null;
      this.say(this.el.dataset.failed);
    });
  },

  loadCustomEmojis() {
    this.pushEventTo(this.el.getAttribute("phx-target") || this.el, "Bonfire.UI.Common.SmartInput:custom_emojis", {}, (reply) => {
      const emojis = reply?.custom_emojis;
      if (!emojis) return; // not answered: keep the ones already shown
      const received = JSON.stringify(emojis);
      if (!this.picker || received === (this.shownEmojis || "[]")) return;
      this.shownEmojis = received;
      // without its colons, or a search for its first letters would miss it
      this.picker.customEmoji = emojis.map(({ name, shortcode, url }) => ({
        name,
        shortcodes: [shortcode.replace(/^:|:$/g, "")],
        url,
      }));
    });
  },

  pick({ unicode, emoji }) {
    const shortcode = emoji?.shortcodes?.[0];
    const text = unicode || (shortcode && `:${shortcode}:`);
    if (!text) return;
    const panel = this.el.closest(".dropdown-panel");
    // a sheet covers the text; the floating panel stays, for adding several
    if (panel?.classList.contains("dropdown-sheet")) {
      document.getElementById(panel.getAttribute("aria-labelledby"))?.click();
    }
    this.el.dispatchEvent(new CustomEvent("bonfire:insert_at_cursor", { detail: { text: `${text} ` }, bubbles: true }));
  },

  searchField() {
    return this.picker?.shadowRoot?.querySelector("input[type=search]");
  },

  focusSearch() {
    if (window.matchMedia("(pointer: fine)").matches) this.searchField()?.focus({ preventScroll: true });
  },

  reset() {
    const field = this.searchField();
    if (field?.value) {
      field.value = "";
      field.dispatchEvent(new Event("input", { bubbles: true }));
    }
    this.say(null);
  },

  // the library shows an empty grid when a search finds nothing, and also while its list loads
  updateStatus() {
    if (!this.picker) return;
    const root = this.picker.shadowRoot;
    const searching = (this.searchField()?.value || "").trim().length >= MIN_SEARCH_LENGTH;
    const empty = this.listReady && searching && !root.querySelector(".message:not(.gone)") && !root.querySelector(".tabpanel .emoji");
    this.say(empty ? this.el.dataset.noResults : null);
  },

  watchResults() {
    const update = () => this.updateStatus();
    this.resultsObserver = new MutationObserver(update);
    this.resultsObserver.observe(this.picker.shadowRoot, { childList: true, subtree: true });
    this.searchField()?.addEventListener("input", update);
  },

  say(message) {
    if (!this.status || (this.status.textContent === (message || "") && this.status.hidden === !message)) return;
    this.status.textContent = message || "";
    this.status.hidden = !message;
  },
};
