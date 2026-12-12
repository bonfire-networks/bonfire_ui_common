function browserLocale() {
	return navigator.languages && navigator.languages.length
		? navigator.languages[0]
		: navigator.language; // TODO: use app local instead of browser locale
}

// "3 h ago" for a past moment and "in 3 h" for a future one
function timeAgo(input) {
	const date = input instanceof Date ? input : new Date(input);
	// short style to match the server-rendered DatesTimes.relative_date
	const formatter = new Intl.RelativeTimeFormat(browserLocale(), { style: "short" });
	const ranges = {
		years: 3600 * 24 * 365,
		months: 3600 * 24 * 30,
		weeks: 3600 * 24 * 7,
		days: 3600 * 24,
		hours: 3600,
		minutes: 60,
		seconds: 1,
	};
	const secondsElapsed = (date.getTime() - Date.now()) / 1000;
	for (let key in ranges) {
		if (ranges[key] < Math.abs(secondsElapsed)) {
			const delta = secondsElapsed / ranges[key];
			return formatter.format(Math.round(delta), key);
		}
	}
}

// the moment in the browser's zone, with the zone's name, or null when the browser's zone is the one the server wrote it in (so the server's text is right)
function absoluteText(input, format, serverZone, hourCycle) {
	const date = input instanceof Date ? input : new Date(input);
	if (isNaN(date.getTime())) return null;
	const browserZone = Intl.DateTimeFormat().resolvedOptions().timeZone;
	if (!browserZone || browserZone === serverZone) return null;
	const options = {
		weekday: "short",
		year: "numeric",
		month: "short",
		day: "numeric",
		timeZoneName: "short",
	};
	if (format === "datetime") {
		options.hour = "numeric";
		options.minute = "2-digit";
		// "h12" or "h24" as the viewer chose, else the browser locale's own default
		if (hourCycle === "h12") options.hourCycle = "h12";
		if (hourCycle === "h24") options.hourCycle = "h23";
	}
	return new Intl.DateTimeFormat(browserLocale(), options).format(date);
}

export default {
	timeAgo,
	absoluteText,
	setTimeAgo(el, the_date) {
		var date_ago = timeAgo(the_date);

		if (date_ago) {
			el.innerHTML = date_ago;

			setTimeout(() => {
				this.setTimeAgo(el, the_date);
			}, 60_000);
		}
	},
	mounted() {
		var the_date = this.el.getAttribute("data-date");
		if (!the_date) return;

		var format = this.el.getAttribute("data-format");
		if (format === "date" || format === "datetime") {
			var text = absoluteText(
				the_date,
				format,
				this.el.getAttribute("data-timezone"),
				this.el.getAttribute("data-hour-cycle"),
			);
			if (text) this.el.textContent = text;
		} else {
			setTimeout(() => {
				this.setTimeAgo(this.el, the_date);
			}, 60_000);
		}
	},
};
