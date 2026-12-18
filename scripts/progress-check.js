// C-12: exercise the same mounted view as the total becomes known and unknown again.
async function checkProgress(motion) {
  const { mount } = await import("./tide-preview.js");
  for (const skin of ["ios", "android"]) {
    const host = document.createElement("div");
    document.getElementById(skin).parentElement.append(host);
    const screen = { views: [] };
    try {
      for (const percent of [undefined, 0, 40, 100, undefined]) {
        const text = percent === undefined ? "Connecting" : "Downloading";
        screen.root = { kind: "Progress", children: [], props: { text, percent } };
        if (screen.views.length) screen.views[0]();
        else mount(screen, host);
        const control = host.querySelector('[role="progressbar"]');
        if (control?.getAttribute("aria-label") !== text || !control.innerText.includes(text)) {
          throw Error(`${skin}: missing visible or accessible progress label`);
        }
        if (percent === undefined) {
          const animation = getComputedStyle(control, "::before").animationName;
          if (control.hasAttribute("aria-valuenow") || control.innerText.includes("%") ||
              (animation !== "none") !== (motion === "no-preference")) {
            throw Error(`${skin}: unexpected spinner value or animation with ${motion}`);
          }
        } else if (control.getAttribute("aria-valuenow") !== String(percent) ||
                   !control.innerText.includes(`${percent}%`)) {
          throw Error(`${skin}: missing ${percent}% progress`);
        }
      }
    } finally {
      host.remove();
    }
  }
  return `ok   C-12 both skins, label, value, mode changes, motion: ${motion}`;
}
