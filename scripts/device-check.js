// T-15: resize a running Sudoku screen without dispatching an app event.
(() => {
  const check = (condition, what) => { if (!condition) throw new Error(`T-15: ${what}`); };
  const change = (key, value) => {
    const control = document.querySelector(`#devices [name=${key}]`);
    control.value = value;
    check(control.value === value, key);
    control.dispatchEvent(new Event("change", { bubbles: true }));
  };
  const before = tide.outline(), version = tide.version;
  const android = document.getElementById("android");
  const title = android.querySelector(".t-text");
  const size = () => parseFloat(getComputedStyle(title).fontSize);
  const normal = size();
  for (const [key, model, width, height, top, bottom, edge] of [
    ["ios", "se", 375, 667, 20, 0, 0],
    ["ios", "max", 440, 956, 62, 34, 62],
    ["ios", "iphone16", 393, 852, 59, 34, 59],
    ["android", "pixel4a", 393, 851, 32, 24, 32],
    ["android", "compact", 320, 640, 24, 48, 0],
    ["android", "pixel8", 412, 915, 36, 24, 36],
  ]) {
    change(key, model);
    const app = document.getElementById(key), display = app.parentElement;
    const status = display.querySelector(".status");
    check(display.clientWidth === width && display.clientHeight === height, `${model} portrait`);
    check(app.offsetTop === top && app.clientHeight === height - top - bottom, `${model} safe area`);
    check(status.offsetHeight === top, `${model} status bar`);
    change("orientation", "landscape");
    check(display.clientWidth === height && display.clientHeight === width, `${model} landscape`);
    check(app.offsetLeft === edge && app.clientWidth === height - edge * 2, `${model} cutout`);
    check(app.offsetTop === status.offsetHeight && app.clientHeight === width - (key === "android" ? 48 : bottom ? 21 : 0), `${model} bars`);
    change("orientation", "portrait");
  }
  change("text", "150");
  check(size() === normal * 1.5, "text size");
  change("locale", "ar-EG");
  for (const phone of document.querySelectorAll(".phone")) {
    check(phone.lang === "ar-EG" && getComputedStyle(phone.querySelector(".app")).direction === "rtl", "Arabic layout");
    check(phone.querySelector(".status").textContent.includes("٩"), "localized clock");
  }
  change("dir", "ltr");
  check(getComputedStyle(android).direction === "ltr", "explicit direction");
  document.getElementById("theme").click();
  const params = new URLSearchParams(location.search);
  check(params.has("still") && params.get("theme") === "dark" && params.get("text") === "150", "shareable settings");
  document.getElementById("defaults").click();
  check(size() === normal && !document.body.classList.contains("dark"), "restore defaults");
  check(tide.version === version && tide.outline() === before && title.isConnected, "preserve app and DOM");
  return "ok   T-15 six profiles, both orientations, insets, text, locale, RTL, theme and reset";
})()
