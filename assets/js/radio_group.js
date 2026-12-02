// Radio-button groups made of buttons (`role="radiogroup"` with `role="radio"` children, `aria-checked` set by JS commands): the site design Studio's tabs and preview size, Customize's tabs. One Tab stop for the group, on the checked button (roving tabindex), and the arrow keys, Home and End move between the buttons, choosing as they go, as native radios do.

let RadioGroupHooks = {};

const NEXT = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 };

RadioGroupHooks.RadioGroup = {
	mounted() {
		this.sync = this.sync.bind(this);

		this.onKeydown = (e) => {
			// Alt+Arrow is Back and Forward on some systems: leave modified keys to the browser
			if (e.altKey || e.ctrlKey || e.metaKey) return;
			const radios = this.radios();
			const current = radios.indexOf(e.target.closest('[role="radio"]'));
			if (current < 0) return;

			let next;
			if (e.key in NEXT) next = (current + NEXT[e.key] + radios.length) % radios.length;
			else if (e.key === "Home") next = 0;
			else if (e.key === "End") next = radios.length - 1;
			else return;

			e.preventDefault();
			radios[next].focus();
			// clicking runs the button's own JS commands, which move `aria-checked`
			radios[next].click();
		};

		this.el.addEventListener("keydown", this.onKeydown);
		// the JS commands set `aria-checked` after a click: follow them
		this.observer = new MutationObserver(this.sync);
		this.observer.observe(this.el, { subtree: true, attributes: true, attributeFilter: ["aria-checked"] });
		this.sync();
	},

	updated() {
		this.sync();
	},

	radios() {
		return [...this.el.querySelectorAll('[role="radio"]')];
	},

	// only the checked button is in the Tab order (the first, if none is)
	sync() {
		const radios = this.radios();
		const checked = radios.find((r) => r.getAttribute("aria-checked") === "true") || radios[0];
		radios.forEach((r) => r.setAttribute("tabindex", r === checked ? "0" : "-1"));
	},

	destroyed() {
		this.el.removeEventListener("keydown", this.onKeydown);
		this.observer?.disconnect();
	}
};

export { RadioGroupHooks };
