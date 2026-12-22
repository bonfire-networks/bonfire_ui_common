// Fails when the built CSS holds a `:has()` selector in a shape that makes Chrome restyle the whole page each time an element is added (~50 ms each at 4x CPU, and one is enough). The match is rarely the problem, only how it's written:
//   .x:is(:where(.group):has(…) *)   →  :where(.group):has(…) .x
//   .x:has(…) > *                    →  give the styled child a class
//   .x:has(> input)::placeholder     →  .x > input::placeholder
import { readFileSync } from "node:fs";

const css = readFileSync(
	new URL("../../../../priv/static/assets/bonfire_basic.css", import.meta.url),
	"utf8",
).replace(/\/\*[^]*?\*\//g, "");

// cuts at a character outside of parentheses, brackets, strings and escapes, and says which one ended each part
function cutTop(text, isSeparator) {
	const parts = [""];
	const ends = [];
	let depth = 0;
	let quote = null;
	for (let i = 0; i < text.length; i++) {
		const c = text[i];
		if (c === "\\") {
			parts[parts.length - 1] += c + (text[++i] ?? "");
			continue;
		}
		if (quote) {
			if (c === quote) quote = null;
		} else if (c === '"' || c === "'") quote = c;
		else if (c === "(" || c === "[") depth++;
		else if (c === ")" || c === "]") depth--;
		else if (depth === 0 && isSeparator(c)) {
			parts.push("");
			ends.push(c);
			continue;
		}
		parts[parts.length - 1] += c;
	}
	return parts.map((part, i) => ({ text: part.trim(), end: ends[i] }));
}

const splitTop = (text, isSeparator) =>
	cutTop(text, isSeparator)
		.map(({ text }) => text)
		.filter(Boolean);

// the dev build keeps rules nested: writes each selector in full, as the minified build does
function unnest(selectors, parents) {
	if (parents.length === 0) return selectors;
	const parent = parents.length === 1 ? parents[0] : `:is(${parents.join(",")})`;
	const parentRef = /\\.|&/gs;
	return selectors.map((selector) => {
		const refersToParent = selector.match(parentRef)?.includes("&");
		return (refersToParent ? selector : `& ${selector}`).replace(parentRef, (m) =>
			m === "&" ? parent : m,
		);
	});
}

// what's left of a compound without the arguments of its pseudo-classes
const withoutArguments = (compound) => {
	let text = compound;
	for (let previous; previous !== text; ) {
		previous = text;
		text = text.replace(/\((?:\\.|[^()\\])*\)/g, "");
	}
	return text;
};

// nothing (tag, class, id or attribute) narrows down which elements to restyle
function stylesAnyElement(compound) {
	const either = compound.match(/^:(?:is|where)\((.*)\)$/);
	if (either) {
		return splitTop(either[1], (c) => c === ",").some((branch) =>
			stylesAnyElement(splitTop(branch, (c) => /[\s>+~]/.test(c)).at(-1)),
		);
	}
	return !/^[a-z]|[.#[]/i.test(withoutArguments(compound));
}

function costly(selector) {
	// browsers drop a rule with an empty `:has()`, what the build leaves of an invalid one
	if (!selector.includes(":has(") || selector.includes(":has()")) return false;
	// `:has()` on an ancestor, written inside `:is()` or `:where()`
	if (/:(?:is|where)\(.*:has\(.*\) \*\)/.test(selector)) return true;
	const compounds = splitTop(selector, (c) => /[\s>+~]/.test(c));
	const styled = compounds.at(-1);
	if (/:has\(.*::(?:placeholder|file-selector-button)$/.test(styled)) return true;
	return (
		compounds.slice(0, -1).some((compound) => compound.includes(":has(")) &&
		stylesAnyElement(styled)
	);
}

const hits = new Set();
const open = [[]];
for (const { text, end } of cutTop(css, (c) => c === "{" || c === "}" || c === ";")) {
	if (end === "}") open.pop();
	if (end !== "{") continue;
	const parents = open.at(-1);
	const selectors = text.startsWith("@")
		? parents
		: unnest(splitTop(text, (c) => c === ","), parents);
	open.push(selectors);
	if (text.startsWith("@")) continue;
	for (const selector of selectors) {
		if (costly(selector)) hits.add(selector);
	}
}

if (hits.size > 0) {
	console.error([...hits].join("\n"));
	console.error(
		`${hits.size} :has() selectors would restyle the whole page on every change. See assets/tests/costly-has-selectors.mjs for how to write them.`,
	);
	process.exit(1);
}

console.log("No costly :has() selectors");
