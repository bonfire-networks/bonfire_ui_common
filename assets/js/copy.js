let CopyHooks = {};

const canShare = typeof navigator.share === "function";

// rows with `data-share` render both labels; app.css shows "Share" under this class (<html> is never patched, so it stays)
if (canShare) document.documentElement.classList.add("can-share");

CopyHooks.Copy = {
	mounted() {
		let { to, clipboardText } = this.el.dataset;

		let share = canShare && "share" in this.el.dataset;

		this.el.addEventListener("click", (ev) => {
			ev.preventDefault();
			let el;
			let text;

			// read at click time: a re-render can change the text (eg. the address in the form the user picked) while the element stays mounted
			clipboardText = this.el.dataset.clipboardText;

			// Check for explicit clipboard text first
			if (clipboardText) {
				text = clipboardText;
			} else if (to) {
				el = document.getElementById(to);
			} else {
				el = this.el;
			}
			
			// If we don't have text yet, try to get it from the element
			if (!text && el) {
				let link = el.getAttribute("href");
				console.log(link);

				if (link) {
					// `el.href` is the browser-resolved absolute URL, so a relative href still copies a link that works when pasted elsewhere
					text = el.href || link;
				} else {
					text = el.value || el.textContent;
				}
			}

			if (text === undefined) return;

			let copy = () =>
				navigator.clipboard.writeText(text).then(() => {
					let msg = "Copied! 👀";
					console.log(msg);

					// an element with both icons shows the copied one from now on (until a re-render or reload)
					let copyIcon = this.el.querySelector('[data-role="copy-icon"]');
					let copiedIcon = this.el.querySelector('[data-role="copied-icon"]');
					if (copyIcon && copiedIcon) {
						copyIcon.classList.add("hidden");
						copiedIcon.classList.remove("hidden");
					}

					if (this.flash) {
						this.flash("success", msg);
					} else {
						let label = el && el.querySelector('[data-role="label"]');
						if (label) {
							// pressed again while it still says "Copied!": keep the first text, or that message would be put back for good
							if (!this.labelTimer) this.labelText = label.innerHTML;
							clearTimeout(this.labelTimer);
							label.innerHTML = msg;
							this.labelTimer = setTimeout(() => {
								label.innerHTML = this.labelText;
								this.labelTimer = null;
							}, 2000);
						} else {
							console.log("No flash or label to show copy message");
							// add a tooltip next the element that says "copied!" and disappear after 3 seconds
							this.el.setAttribute("data-tip", msg);
							this.el.classList.add("tooltip", "tooltip-open");

							setTimeout(() => {
								this.el.removeAttribute("data-tip");
								this.el.classList.remove("tooltip", "tooltip-open");
							}, 2000);
						}
					}
				}).catch((err) => {
					// e.g. after a failed share sheet the tap no longer counts, so the browser refuses the clipboard
					console.warn("Could not copy", err);
					if (this.flash) this.flash("error", "Could not copy the link");
				});

			if (share) {
				navigator.share({ url: text }).catch((err) => {
					if (err.name !== "AbortError") copy(); // AbortError: the sheet was dismissed
				});
			} else {
				copy();
			}
		});
	},
};

export { CopyHooks };
