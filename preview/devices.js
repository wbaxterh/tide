// Logical points/dp. The frame and insets approximate each model, not physical pixels.
const profiles = {
  ios: [
    { id: "iphone16", name: "iPhone 16", w: 393, h: 852, top: 59, bottom: 34, edge: 59 },
    { id: "se", name: "iPhone SE 3", w: 375, h: 667, top: 20, bottom: 0, edge: 0 },
    { id: "max", name: "iPhone 16 Pro Max", w: 440, h: 956, top: 62, bottom: 34, edge: 62 },
  ],
  android: [
    { id: "pixel8", name: "Pixel 8", w: 412, h: 915, top: 36, bottom: 24, edge: 36 },
    { id: "pixel4a", name: "Pixel 4a", w: 393, h: 851, top: 32, bottom: 24, edge: 32 },
    { id: "compact", name: "Compact 320", w: 320, h: 640, top: 24, bottom: 48, edge: 0 },
  ],
};

export function configureDevices(params, theme, setTheme, dark) {
  const bar = document.getElementById("devices");
  const controls = Object.fromEntries([...bar.querySelectorAll("select")].map(el => [el.name, el]));
  const main = document.querySelector("main");
  for (const [skin, choices] of Object.entries(profiles)) {
    for (const { id, name } of choices) controls[skin].add(new Option(name, id));
  }
  const defaults = {};
  for (const [key, input] of Object.entries(controls)) {
    if (key === "text") for (const option of input.options) option.value = option.text.slice(0, -1);
    defaults[key] = input.value;
    if ([...input.options].some(option => option.value === params.get(key))) input.value = params.get(key);
  }
  bar.hidden = false;

  function draw() {
    const { orientation, text, locale, dir } = controls;
    const rotated = orientation.value === "landscape";
    const rtl = dir.value === "auto" ? /^(ar|he)-/.test(locale.value) : dir.value === "rtl";
    main.classList.toggle("rotated", rotated);
    main.style.setProperty("--text-size", Number(text.value) / 100);
    main.classList.toggle("large-text", Number(text.value) > 100);
    const clock = new Intl.DateTimeFormat(locale.value, { hour: "numeric", minute: "2-digit" })
      .formatToParts(new Date(2000, 0, 1, 9, 41)).filter(part => part.type !== "dayPeriod")
      .map(part => part.value).join("").trim();
    for (const [skin, choices] of Object.entries(profiles)) {
      const model = choices[controls[skin].selectedIndex];
      const phone = document.querySelector(`.phone.${skin}`);
      const [width, height] = rotated ? [model.h, model.w] : [model.w, model.h];
      const ios = skin === "ios";
      const top = rotated ? (ios ? 0 : 24) : model.top;
      const bottom = rotated ? (ios ? Math.min(21, model.bottom) : 24) : model.bottom;
      phone.dataset.model = model.id;
      phone.lang = locale.value;
      phone.dir = rtl ? "rtl" : "ltr";
      phone.querySelector(".status span").textContent = clock;
      phone.querySelector(".status").setAttribute("aria-hidden", "true");
      phone.closest("figure").querySelector("figcaption").textContent = `${model.name} · ${width} × ${height}`;
      for (const [key, value] of Object.entries({ width, height, top, bottom, edge: rotated ? model.edge : 0 })) {
        phone.style.setProperty(`--screen-${key}`, `${value}px`);
      }
    }
    fit();
  }

  function fit() {
    const phones = [...main.querySelectorAll(".phone")];
    const height = Math.max(...phones.map(phone => phone.offsetHeight));
    const width = Math.max(...phones.map(phone => phone.offsetWidth));
    const room = main.clientWidth - 40;
    const pair = innerWidth > 980 && !main.classList.contains("rotated");
    const available = pair ? (room - parseFloat(getComputedStyle(main).columnGap)) / 2 : room;
    const vertical = Math.max(0.5, (innerHeight - main.offsetTop - 92) / height);
    main.style.setProperty("--scale", Math.max(0.1, Math.min(1, vertical, available / width)).toFixed(3));
  }

  function save() {
    for (const [key, input] of Object.entries(controls)) {
      if (input.value === defaults[key]) params.delete(key);
      else params.set(key, input.value);
    }
    if (dark()) params.set("theme", "dark");
    else params.delete("theme");
    const url = new URL(location.href);
    url.search = params.toString();
    history.replaceState(null, "", url);
    draw();
  }
  bar.addEventListener("change", save);
  theme.addEventListener("click", () => { setTheme(!dark()); save(); });
  document.getElementById("defaults").addEventListener("click", () => {
    for (const [key, input] of Object.entries(controls)) input.value = defaults[key];
    setTheme(false);
    save();
  });
  draw();
  new ResizeObserver(fit).observe(bar);
  addEventListener("resize", fit);
}
