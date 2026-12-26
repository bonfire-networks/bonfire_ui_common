// Lazily-loaded emoji picker bundle, fetched by emoji_picker_live.hooks.js the first time a picker opens, so pages without one don't pay for it. Built as a standalone ESM module (`build.emoji`/`watch.emoji` in package.json).
import "emoji-picker-element";
import ar from "emoji-picker-element/i18n/ar.js";
import de from "emoji-picker-element/i18n/de.js";
import en from "emoji-picker-element/i18n/en.js";
import es from "emoji-picker-element/i18n/es.js";
import fa from "emoji-picker-element/i18n/fa.js";
import fr from "emoji-picker-element/i18n/fr.js";
import hi from "emoji-picker-element/i18n/hi.js";
import hu from "emoji-picker-element/i18n/hu.js";
import id from "emoji-picker-element/i18n/id.js";
import it from "emoji-picker-element/i18n/it.js";
import ja from "emoji-picker-element/i18n/ja.js";
import ms from "emoji-picker-element/i18n/ms_MY.js";
import nl from "emoji-picker-element/i18n/nl.js";
import pl from "emoji-picker-element/i18n/pl.js";
import ptBR from "emoji-picker-element/i18n/pt_BR.js";
import pt from "emoji-picker-element/i18n/pt_PT.js";
import ru from "emoji-picker-element/i18n/ru_RU.js";
import tr from "emoji-picker-element/i18n/tr.js";
import vi from "emoji-picker-element/i18n/vi.js";
import zh from "emoji-picker-element/i18n/zh_CN.js";

// the library's own translations of its labels
const LABELS = { ar, de, en, es, fa, fr, hi, hu, id, it, ja, ms, nl, pl, "pt-br": ptBR, pt, ru, tr, vi, zh };

// Too short for every row (a phone held sideways with its keyboard open): the search and its results get the room. In the shadow root, as page styles don't reach the library's rows.
const SHORT_PANEL = ":host{container-type:size}@container (max-height: 14rem){.nav,.indicator-wrapper,.favorites{display:none}}";

// `labels` is the language of the text around the picker: the page's own `lang` can differ from it
export function createPicker({ labels, language, dataSource }) {
  const wanted = (labels || "en").toLowerCase();
  const i18n = LABELS[wanted] || LABELS[wanted.split("-")[0]] || en;
  // not `new Picker()`, which throws when another bundle (eg. the reactions picker) registered the element first
  const picker = Object.assign(document.createElement("emoji-picker"), { locale: language, dataSource, i18n });
  const style = document.createElement("style");
  style.textContent = SHORT_PANEL;
  picker.shadowRoot.append(style);
  return picker;
}
