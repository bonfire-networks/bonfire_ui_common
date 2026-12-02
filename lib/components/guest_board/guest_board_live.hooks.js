// The guest header's inline links (`Bonfire.UI.Common.GuestBoardLive`, on `#guest-board-header-nav`, rendered only when the layout shows links inline): the ones that don't fit are hidden there and stay in the ☰ menu. Every link is in the menu by default, and this marks the ones shown inline (`data-inline` on the menu's copy), which the menu then hides on wide screens.

export default {
	mounted() {
		this.fit = this.fit.bind(this);
		this.observer = new ResizeObserver(this.fit);
		this.observer.observe(this.el);
		this.fit();
		// web fonts change the links' widths without resizing the row
		document.fonts?.ready.then(this.fit);
	},

	updated() {
		this.fit();
	},

	fit() {
		const row = this.el.querySelector("#guest-board-links");
		const items = row ? [...row.children] : [];
		// the menu's copies, in the same order as the row
		const copies = document.querySelectorAll("[data-role=guest-board-menu-link]");
		items.forEach((item) => (item.hidden = false));

		// hidden on phones (`max-md:hidden`): then nothing is inline and the menu keeps them all
		const shown = row && row.offsetParent !== null;
		const edge = shown ? row.getBoundingClientRect().right : 0;
		let full = false;

		items.forEach((item, index) => {
			// once one doesn't fit, the rest go too, so the order stays the same in the row and the menu
			if (shown && (full || item.getBoundingClientRect().right > edge + 0.5)) {
				full = true;
				item.hidden = true;
			}

			if (copies[index]) copies[index].dataset.inline = String(shown && !item.hidden);
		});
	},

	destroyed() {
		this.observer?.disconnect();
	}
};
