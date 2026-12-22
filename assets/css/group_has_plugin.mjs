import plugin from "tailwindcss/plugin";

// Replaces Tailwind's own `group-has-[…]` variant, which matches the same elements with the same specificity but as `.x:is(:where(.group):has(…) *)`: with that shape Chrome restyles the whole page each time an element is added (~52 ms against ~3 ms at 4x CPU, many times per feed load). Only the bracket form is covered: `group-has-checked` and the like need `group-has-[:checked]`.
export default plugin(({ matchVariant }) => {
	matchVariant(
		"group-has",
		(value, { modifier }) => `:where(.group${modifier ? `\\/${modifier}` : ""}):has(${value}) &`,
	);
});
