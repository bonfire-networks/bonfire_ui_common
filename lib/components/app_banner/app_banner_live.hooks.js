// Works out whether `Bonfire.UI.Common.AppBannerLive` should offer installing the app on this device, since only the browser knows, and handles the card's buttons. Rows from other extensions have their own hooks.
// bare, as Surface copies this file away from here: resolves to bonfire_ui_common's assets/js via the build's NODE_PATH
import { PWAUtils } from "pwa_utils.js";

// the install row's ✕ is for good on this device
const INSTALL_DISMISSED = "app-banner-install-dismissed";
const installDismissed = () => PWAUtils.dismissed(INSTALL_DISMISSED);

export default {
	mounted() {
		this.prompt = null;
		this.unsubscribeInstallable = PWAUtils.onInstallable((prompt) => {
			this.prompt = prompt;
			this.sendRows();
		});
		this.sendRows();

		this.onClick = (e) => {
			if (e.target.closest("[data-app-banner-reload-button]")) return window.location.reload();
			if (e.target.closest("[data-app-banner-install]")) return PWAUtils.promptInstall();
			if (e.target.closest('[data-app-banner-dismiss="install"]')) {
				PWAUtils.dismiss(INSTALL_DISMISSED);
				this.sendRows();
			}
		};
		this.el.addEventListener("click", this.onClick);
	},

	sendRows() {
		const ios = PWAUtils.isIOS();
		const install = !installDismissed() && !PWAUtils.isPWAMode() && (ios || !!this.prompt);

		this.pushEventTo(this.el, "rows", { install, ios });
	},

	destroyed() {
		this.unsubscribeInstallable?.();
		this.el.removeEventListener("click", this.onClick);
	},
};
