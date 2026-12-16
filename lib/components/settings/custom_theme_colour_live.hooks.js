import "vanilla-colorful/hex-color-picker.js";
import "vanilla-colorful/hex-input.js";

const PREVIEW_CHANGED = "bonfire:custom-theme-preview";

// any CSS colour (the themes use oklch) as [red, green, blue]: drawing it is the only conversion browsers offer
let canvas;
const toRgb = (value) => {
	if (!value || !CSS.supports("color", value)) return null;
	if (!canvas) {
		const element = document.createElement("canvas");
		element.width = element.height = 1;
		canvas = element.getContext("2d", { willReadFrequently: true });
	}
	canvas.clearRect(0, 0, 1, 1);
	canvas.fillStyle = value;
	canvas.fillRect(0, 0, 1, 1);
	return [...canvas.getImageData(0, 0, 1, 1).data].slice(0, 3);
};

const toHex = (value) => {
	const rgb = toRgb(value);
	return rgb && `#${rgb.map((channel) => channel.toString(16).padStart(2, "0")).join("")}`;
};

// the custom theme's value of a variable, as the sample post has it
const previewed = (hook, variable) => {
	const preview = document.getElementById(hook.el.dataset.preview);
	return preview && getComputedStyle(preview).getPropertyValue(variable).trim();
};

let ColourPicker = {
	mounted() {
		this.picker = this.el.querySelector("hex-color-picker");
		this.input = this.el.querySelector("hex-input");
		// The colour being chosen goes in a stylesheet rather than on the previews, so a LiveView patch can't put the saved one back.
		this.sheet = document.head.appendChild(document.createElement("style"));

		this.picker.addEventListener("color-changed", (e) => this.choose(e.detail.value, this.input));
		this.input.addEventListener("color-changed", (e) => this.choose(e.detail.value, this.picker));
		this.el
			.querySelector("[data-role=apply_custom_color]")
			.addEventListener("click", () => this.save());
		this.el.addEventListener("keydown", (e) => {
			if (e.key === "Escape") {
				e.stopPropagation();
				this.close();
			} else if (e.key === "Enter" && e.target.tagName === "INPUT") {
				// the picker can sit in a settings form, which Enter would submit
				e.preventDefault();
				this.save();
			}
		});

		this.value = toHex(previewed(this, "--" + this.el.dataset.colorKey)) || "#000000";
		this.picker.color = this.value;
		this.input.color = this.value;
	},

	destroyed() {
		this.sheet.remove();
		window.dispatchEvent(new Event(PREVIEW_CHANGED));
	},

	choose(value, other) {
		// an emptied field sends an empty value
		if (!value || value === this.value) return;
		this.value = value;
		other.color = value;
		const { picker, colorKey } = this.el.dataset;
		this.sheet.textContent = `#${picker} [data-custom-preview] { --${colorKey}: ${value} !important; }`;
		window.dispatchEvent(new Event(PREVIEW_CHANGED));
	},

	save() {
		const { colorKey, scope } = this.el.dataset;
		this.pushEvent(
			"Bonfire.Common.Settings:put_custom_theme_token",
			{ token: colorKey, value: this.value, scope },
			// closed only once saved, so the previews don't flash the old colour
			() => this.close(),
		);
	},

	close() {
		this.el.querySelector("[data-role=cancel_custom_color]").click();
	},
};

const luminance = (rgb) => {
	const [red, green, blue] = rgb.map((channel) => {
		const value = channel / 255;
		return value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4;
	});
	return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
};

// Shows its element when two colours of the custom theme are under WCAG AA's 4.5:1. Done here because the inherited ones are only known to the stylesheet.
let Contrast = {
	mounted() {
		this.check = () => {
			const colours = [this.el.dataset.fill, this.el.dataset.text].map((variable) =>
				toRgb(previewed(this, variable)),
			);
			if (!colours.every(Boolean)) return;
			const [light, dark] = colours.map(luminance).sort((a, b) => b - a);
			const ratio = (light + 0.05) / (dark + 0.05);
			this.el.hidden = ratio >= 4.5;
			// rounded down, so a failing pair never reads as 4.5
			this.el.querySelector("[data-role=contrast]").textContent = (
				Math.floor(ratio * 10) / 10
			).toFixed(1);
		};
		window.addEventListener(PREVIEW_CHANGED, this.check);
		this.check();
	},
	updated() {
		this.check();
	},
	destroyed() {
		window.removeEventListener(PREVIEW_CHANGED, this.check);
	},
};

export { ColourPicker, Contrast };
