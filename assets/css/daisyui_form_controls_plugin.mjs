import plugin from "tailwindcss/plugin";
import fileinput from "daisyui/components/fileinput/object.js";
import input from "daisyui/components/input/object.js";
import select from "daisyui/components/select/object.js";
import textarea from "daisyui/components/textarea/object.js";
import toggle from "daisyui/components/toggle/object.js";

// daisyUI's own form controls, with the same look, minus the `:has()` shapes that make Chrome restyle the whole page each time an element is added (~50 ms each at 4x CPU). They style a wrapper by the field inside it, but some reach the field's placeholder, file button or icons through the wrapper's `:has()`; here those start from the field itself. `tests/costly-has-selectors.mjs` fails the build if a daisyUI upgrade brings such a shape back.
const disabledWrapper = /^&:has\(> (input|select|textarea)\[disabled\]\), (.+)$/;

// a list of values for one property is an array, not nested rules
const isNested = (value) => typeof value === "object" && !Array.isArray(value);

function withoutCostlyHas(rules) {
	const out = {};
	for (const [selector, value] of Object.entries(rules)) {
		const wrapper = selector.match(disabledWrapper);
		if (wrapper) {
			const [, field, itself] = wrapper;
			out[`&:has(> ${field}[disabled])`] = Object.fromEntries(
				Object.entries(value).filter(([, v]) => !isNested(v)),
			);
			// only the ones that also reach inside the wrapper: `&::x, ::x`, but not `&::x` alone
			for (const [inner, styles] of Object.entries(value)) {
				if (!isNested(styles) || !inner.includes(", ")) continue;
				const [own] = inner.split(", ");
				out[`& > ${field}[disabled]${own.startsWith("&::") ? own.slice(1) : ""}`] = styles;
			}
			out[itself] = value;
		} else if (selector === "&:has(:checked)") {
			for (const [icon, styles] of Object.entries(value)) {
				out[`& > :checked ~ ${icon.replace("> ", "")}`] = styles;
			}
		} else {
			out[selector] = isNested(value) ? withoutCostlyHas(value) : value;
		}
	}
	return out;
}

export default plugin(({ addComponents }) => {
	for (const component of [fileinput, input, select, textarea, toggle]) {
		addComponents(withoutCostlyHas(component));
	}
});
