// Fails when a UI template uses a class that compiles to no CSS in this theme.
// The theme keeps only three weights and sizes up to 3xl (app.css `--font-weight-*: initial`,
// `--text-*: initial`), and Tailwind v2 / Tailwind UI colour names never existed in v4 or daisyUI 5,
// so these classes silently render the inherited weight, size or colour.
// Reads the templates itself: Tailwind's scan skips the gitignored extensions/ (see app.css @source).
import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const extensionsDir = fileURLToPath(new URL("../../../", import.meta.url));

const banned = [
	{ pattern: /font-semibold/, use: "font-bold (the theme's 600)" },
	{ pattern: /font-regular/, use: "font-normal" },
	{ pattern: /text-[4-9]xl/, use: "text-3xl or type-feature" },
	{ pattern: /[a-z]+-(?:blue|cool|true|warm)Gray-\d+/, use: "a colour role (text-muted, bg-fill…)" },
	{ pattern: /[a-z]+-primary-content-\d+/, use: "text-muted or text-base-content" },
];

// a class token: not preceded or followed by a class-name character
const token = (pattern) => new RegExp(`(?<![\\w-])(?:[\\w-]+:)*${pattern.source}(?![\\w-])`, "g");

const templateFile = /\.(sface|heex|ex)$/;

function* templates(dir) {
	for (const entry of readdirSync(dir, { withFileTypes: true })) {
		const path = join(dir, entry.name);
		if (entry.isDirectory()) {
			// retired templates kept for reference (Ivan, 2026-11-29)
			if (entry.name !== "old") yield* templates(path);
		} else if (templateFile.test(entry.name)) {
			yield path;
		}
	}
}

const hits = [];

for (const ext of readdirSync(extensionsDir, { withFileTypes: true })) {
	if (!ext.isDirectory() || !ext.name.startsWith("bonfire_ui_")) continue;
	let lib;
	try {
		lib = templates(join(extensionsDir, ext.name, "lib"));
		for (const file of lib) {
			readFileSync(file, "utf8")
				.split("\n")
				.forEach((line, i) => {
					for (const { pattern, use } of banned) {
						for (const [match] of line.matchAll(token(pattern))) {
							hits.push(`${file.slice(extensionsDir.length)}:${i + 1}: ${match} → ${use}`);
						}
					}
				});
		}
	} catch (e) {
		if (e.code !== "ENOENT") throw e;
	}
}

if (hits.length > 0) {
	throw new Error(`Classes that compile to no CSS (${hits.length}):\n${hits.join("\n")}`);
}

console.log("No-op class check passed");

// Ratchet: classes that bypass the theme's tokens may only get fewer, per extension (counts in class-ratchet.json).
// Fixed radii where the theme sets `rounded-box/field/selector`; base-content opacities where it sets `text-muted`,
// `text-subtle`, `border-divider`, `bg-fill`. When a count falls, lower it in the file so it can't creep back.
const ratchetFile = new URL("./class-ratchet.json", import.meta.url);
const limits = JSON.parse(readFileSync(ratchetFile, "utf8"));

const ratchet = {
	radius: token(/rounded(?:-[trblse]{1,2})?-(?:sm|md|lg|xl|2xl|3xl)/),
	opacity: token(/(?:text|bg|border)-base-content\/\d+|text-base-content opacity-\d+/),
};

const counts = {};

for (const ext of readdirSync(extensionsDir, { withFileTypes: true })) {
	if (!ext.isDirectory() || !ext.name.startsWith("bonfire_ui_")) continue;
	try {
		for (const file of templates(join(extensionsDir, ext.name, "lib"))) {
			const source = readFileSync(file, "utf8");
			for (const [family, pattern] of Object.entries(ratchet)) {
				const n = [...source.matchAll(pattern)].length;
				if (n > 0) {
					counts[ext.name] ??= {};
					counts[ext.name][family] = (counts[ext.name][family] || 0) + n;
				}
			}
		}
	} catch (e) {
		if (e.code !== "ENOENT") throw e;
	}
}

const over = [];
const under = [];

for (const ext of new Set([...Object.keys(counts), ...Object.keys(limits)])) {
	for (const family of Object.keys(ratchet)) {
		const count = counts[ext]?.[family] || 0;
		const limit = limits[ext]?.[family] || 0;
		if (count > limit) over.push(`${ext} ${family}: ${count} (limit ${limit})`);
		else if (count < limit) under.push(`${ext} ${family}: ${count} (limit ${limit})`);
	}
}

if (over.length > 0) {
	throw new Error(
		`More classes that bypass the theme's tokens than allowed (use rounded-box/field/selector, text-muted, text-subtle, border-divider, bg-fill):\n${over.join("\n")}`,
	);
}

if (under.length > 0) console.log(`Fewer than the ratchet allows, lower class-ratchet.json:\n${under.join("\n")}`);

console.log("Class ratchet check passed");
