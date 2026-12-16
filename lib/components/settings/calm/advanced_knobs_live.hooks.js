// What a person opened or typed in a <details> lives only in the browser, so every LiveView patch (e.g. the re-render after another setting is saved) would fold it and put the saved text back. `JS.ignore_attributes("open")` would keep it open, but not its text, and the settings sidebar couldn't unfold its sections for a search.
// With `data-fold-on-save`, submitting its own form folds it. Lists don't set it, as they take one item after another.
const DRAFTS = ":is(input:not([type=hidden], [type=checkbox], [type=radio], [type=file]), textarea)";

let PersistDetails = {
	mounted() {
		// only what the person does counts, not a section the server opens for a search
		this.el.addEventListener("click", (e) => {
			if (e.target.closest("summary")?.parentElement === this.el)
				this.keepOpen = !this.el.open;
		});
		this.el.addEventListener("input", () => {
			this.keepOpen = true;
			this.submitted = false;
		});
		this.el.addEventListener("submit", () => {
			this.submitted = true;
			if ("foldOnSave" in this.el.dataset) this.keepOpen = false;
		});
	},
	beforeUpdate() {
		// folded by Cancel
		if (!this.el.open) this.keepOpen = false;
		// a form that saves on change has no drafts: what the server sends back is what it kept
		this.drafts = this.submitted
			? []
			: [...this.el.querySelectorAll(`form[phx-submit]:not([phx-change]) ${DRAFTS}`)]
					.filter((field) => field.value !== field.defaultValue)
					.map((field) => [field, field.value]);
	},
	updated() {
		if (this.keepOpen) this.el.open = true;
		this.drafts?.forEach(([field, value]) => {
			if (field.value !== value) field.value = value;
		});
		this.submitted = false;
	},
};

export { PersistDetails };
