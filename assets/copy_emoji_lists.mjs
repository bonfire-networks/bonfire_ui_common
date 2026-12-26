// Copies each language's emoji list next to the bundles, so the picker reads it from this server instead of the library's CDN. A language has one or more shortcode sets: Emojibase's where there is one (as the library's default), else CLDR's.
import { copyFileSync, existsSync, mkdirSync, readFileSync } from "node:fs";

const from = new URL("./node_modules/emoji-picker-element-data/", import.meta.url);
const to = new URL("../../../priv/static/assets/emoji/", import.meta.url);
const languages = JSON.parse(readFileSync(new URL("./emoji_languages.json", import.meta.url), "utf8"));

mkdirSync(to, { recursive: true });
copyFileSync(new URL("LICENSE", from), new URL("LICENSE", to));
for (const language of languages) {
  const set = ["emojibase", "cldr"].map(name => new URL(`${language}/${name}/data.json`, from)).find(existsSync);
  if (!set) throw new Error(`emoji-picker-element-data has no list for ${language}`);
  copyFileSync(set, new URL(`${language}.json`, to));
}
