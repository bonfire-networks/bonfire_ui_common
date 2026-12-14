// A modal rendered in the page, for where there is no LiveView socket (guests). The dialog moves to the page's body before it opens: a dropdown panel holding it hides (display: none) as soon as its trigger loses focus, and would hide the dialog with it. Without LiveView no patch restores the dialog to its place, so it stays in the body, and the reference kept here still finds it.
export default {
  mounted() {
    const dialog = this.el.querySelector("dialog");
    const open = this.el.querySelector("[data-role=open_modal]");
    if (!dialog || !open) return;

    open.addEventListener("click", (event) => {
      event.preventDefault();
      if (dialog.parentElement !== document.body) document.body.appendChild(dialog);
      dialog.showModal();
    });

    dialog.querySelectorAll("[data-role=close_modal]").forEach((button) =>
      button.addEventListener("click", (event) => {
        event.preventDefault();
        dialog.close();
      })
    );
  },
};
