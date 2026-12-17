// V-01: the two drivers run the same ledger interactions. A restart creates
// a new Wasm instance or React module, carrying only stored strings over.
import assert from "node:assert/strict";

function scenario(test, upgrade = false) {
  return async (mount, file, previous) => {
    if (upgrade && !previous) throw Error("No base build to upgrade");
    let store = new Map();
    let ui = await mount(upgrade ? previous : file, store);
    const tap = id => ui.tap(id);
    const type = (id, text) => ui.type(text, id);
    const read = (id, text) => assert.equal(ui.read(id), text, id);
    const visible = (id, show = true) => assert.equal(ui.exists(id), show, id);
    function row(name, category, amount) {
      for (const prefix of ["row", "edit", "delete"]) {
        visible(`${prefix}:${name}`, category !== undefined);
      }
      if (category) read(`row:${name}`, `${name} | ${category} | ${amount}`);
    }
    async function add(name, amount, category = "food") {
      await tap("new");
      await type("title", name);
      await type("amount", amount);
      await tap(category);
      await tap("save");
      visible("new");
    }
    async function restart() {
      await ui.close?.();
      const data = store.get("ledger");
      assert.equal(typeof data, "string", "missing ledger string");
      store = new Map([...store].filter(([key]) => ["ledger", "budgets"].includes(key)));
      ui = await mount(file, store);
      visible("new");
    }
    try {
      await test({ tap, type, read, visible, row, add, restart });
    } finally {
      await ui.close?.();
    }
  };
}

const base = {
  navigation: scenario(async ({ tap, type, read, visible, row }) => {
    visible("new");
    visible("save", false);
    await tap("new");
    visible("summary", false);
    read("title", "");
    read("amount", "");
    await type("title", "  Soup ");
    await type("amount", "125");
    await tap("save");
    row("Soup", "food", 125);
    visible("save", false);
    await tap("summary");
    visible("new", false);
    read("balance", "-125");
    await tap("back");
    row("Soup", "food", 125);
    visible("balance", false);
  }),
  validation: scenario(async ({ add, tap, type, read, row }) => {
    await add("Rent", "999999", "travel");
    await tap("feb");
    await tap("new");
    for (const [name, amount] of [["  ", "7"], [" Rent ", "7"], ["rent", ""],
      ["rent", "-1"], ["rent", "0"], ["rent", "1.2"], ["rent", "1000000"],
      ["rent", "12x"], ["rent", " 8"], ["rent", "３"]]) {
      await type("title", name);
      await type("amount", amount);
      await tap("save");
      read("error", "Invalid");
    }
    await type("amount", "000012");
    await tap("save");
    row("rent", "food", 12);
    await tap("jan");
    row("Rent", "travel", 999999);
  }),
  editing: scenario(async ({ add, tap, type, read, row }) => {
    await add("Bus", "210", "travel");
    await add("Tea", "45");
    await tap("edit:Bus");
    read("title", "Bus");
    read("amount", "210");
    await type("amount", "400");
    await tap("cancel");
    row("Bus", "travel", 210);
    await tap("edit:Bus");
    await type("amount", "300");
    await tap("save");
    row("Bus", "travel", 300);
    await tap("edit:Bus");
    await type("title", "Tea");
    await tap("save");
    read("error", "Invalid");
    await type("title", "Refund");
    await tap("pay");
    await tap("save");
    row("Bus");
    row("Refund", "pay", 300);
    await tap("delete:Tea");
    row("Tea");
    row("Refund", "pay", 300);
  }),
  filters: scenario(async ({ add, tap, row }) => {
    await add("Meal", "500");
    await add("Train", "350", "travel");
    await tap("food");
    row("Train");
    row("Meal", "food", 500);
    await tap("edit:Meal");
    await tap("pay");
    await tap("save");
    row("Meal");
    row("Train");
    await tap("pay");
    row("Meal", "pay", 500);
    await tap("new");
    await tap("cancel");
    row("Train");
    await tap("travel");
    row("Meal");
    row("Train", "travel", 350);
    await tap("all");
    row("Meal", "pay", 500);
    row("Train", "travel", 350);
  }),
  summary: scenario(async ({ add, tap, read, row }) => {
    await tap("summary");
    for (const id of ["income", "expenses", "balance"]) read(id, "0");
    await tap("back");
    await add("Jan", "1234", "pay");
    await tap("feb");
    row("Jan");
    await add("Salary", "4000", "pay");
    await add("Toll", "160", "travel");
    await add("Lunch", "525");
    await tap("food");
    await tap("summary");
    read("income", "4000");
    read("expenses", "685");
    read("balance", "3315");
    await tap("back");
    row("Lunch", "food", 525);
    row("Salary");
    row("Toll");
  }),
  restore: scenario(async ({ add, tap, type, row, restart }) => {
    await add("Coffee", "50");
    await add("Taxi", "800", "travel");
    await tap("edit:Coffee");
    await type("amount", "75");
    await tap("save");
    await tap("feb");
    await add("Bonus", "1200", "pay");
    await restart();
    row("Coffee", "food", 75);
    row("Taxi", "travel", 800);
    row("Bonus");
    await tap("delete:Coffee");
    await restart();
    row("Coffee");
    row("Taxi", "travel", 800);
    await tap("feb");
    row("Bonus", "pay", 1200);
  }),
};

const change = {
  breakdown: scenario(async ({ add, tap, read, visible }) => {
    await add("Groceries", "400");
    await add("Dinner", "199");
    await add("Bus", "85", "travel");
    await add("Income", "45", "pay");
    await tap("travel");
    await tap("summary");
    await tap("breakdown");
    visible("balance", false);
    read("foodTotal", "599");
    read("travelTotal", "85");
    await tap("back");
    read("balance", "-639");
    await tap("back");
    await tap("feb");
    await tap("summary");
    await tap("breakdown");
    read("foodTotal", "0");
    read("travelTotal", "0");
  }),
  upgrade: scenario(async ({ add, tap, row, restart, read }) => {
    await add("Rail", "543", "travel");
    await tap("feb");
    await add("Cake", "32");
    await restart();
    row("Rail", "travel", 543);
    await tap("feb");
    row("Cake", "food", 32);
    await tap("summary");
    await tap("breakdown");
    read("foodTotal", "32");
    read("travelTotal", "0");
  }, true),
};

const features = {
  search: scenario(async ({ add, tap, type, row, read }) => {
    await add("Rail", "40", "travel");
    await add("Trail", "70");
    await type("search", "Rail");
    row("Rail", "travel", 40);
    row("Trail");
    await tap("food");
    row("Rail");
    await tap("summary");
    read("expenses", "110");
    await tap("back");
    read("search", "Rail");
    await type("search", "");
    row("Trail", "food", 70);
  }),
  duplicate: scenario(async ({ add, tap, type, row, read }) => {
    await add("Taxi", "300", "travel");
    await tap("copy:Taxi");
    read("title", "");
    read("amount", "300");
    await type("title", "Train");
    await tap("save");
    row("Train", "travel", 300);
    row("Taxi", "travel", 300);
  }),
  undo: scenario(async ({ add, tap, row, visible, restart }) => {
    visible("undo", false);
    await add("A", "3");
    await add("B", "4", "pay");
    await tap("delete:A");
    await tap("delete:B");
    await tap("undo");
    visible("undo", false);
    await restart();
    row("A");
    row("B", "pay", 4);
  }),
  march: scenario(async ({ add, tap, row, restart, read }) => {
    await tap("mar");
    await add("M", "15");
    await restart();
    row("M");
    await tap("mar");
    row("M", "food", 15);
    await tap("summary");
    read("balance", "-15");
  }),
  statistics: scenario(async ({ add, tap, read }) => {
    await add("A", "25");
    await add("B", "26", "travel");
    await add("C", "999", "pay");
    await tap("pay");
    await tap("summary");
    read("count", "3");
    read("largest", "26");
    read("average", "25");
    await tap("back");
    await tap("feb");
    await tap("summary");
    for (const id of ["count", "largest", "average"]) read(id, "0");
  }),
  budget: scenario(async ({ add, tap, type, read, restart }) => {
    await add("A", "110");
    await tap("summary");
    read("remaining", "Unset");
    await type("limit", "100");
    await tap("setLimit");
    read("remaining", "-10");
    await type("limit", "0");
    await tap("setLimit");
    read("limitError", "Invalid");
    read("remaining", "-10");
    await tap("back");
    await tap("mar");
    await tap("summary");
    read("remaining", "Unset");
    await type("limit", "456");
    await tap("setLimit");
    await restart();
    await tap("summary");
    read("remaining", "-10");
    await tap("back");
    await tap("mar");
    await tap("summary");
    read("remaining", "456");
  }),
  comparison: scenario(async ({ add, tap, read }) => {
    await add("A", "10");
    await tap("feb");
    await add("B", "200", "pay");
    await tap("mar");
    await add("C", "40", "travel");
    await tap("food");
    await tap("summary");
    await tap("compare");
    read("janNet", "-10");
    read("febNet", "200");
    read("marNet", "-40");
    read("totalNet", "150");
    await tap("back");
    read("balance", "-40");
  }),
  move: scenario(async ({ add, tap, type, row, restart }) => {
    await add("Cab", "600", "travel");
    await tap("edit:Cab");
    await tap("toFeb");
    await tap("cancel");
    row("Cab", "travel", 600);
    await tap("edit:Cab");
    await tap("toMar");
    await type("amount", "400");
    await tap("save");
    row("Cab");
    await restart();
    row("Cab");
    await tap("mar");
    row("Cab", "travel", 400);
  }),
  large: scenario(async ({ add, tap, type, row, read }) => {
    await add("Pay", "10000", "pay");
    await add("Rent", "9999");
    await tap("large");
    row("Pay", "pay", 10000);
    row("Rent");
    read("visibleCount", "1");
    await type("search", "Rent");
    read("visibleCount", "0");
    await tap("large");
    read("visibleCount", "1");
    await tap("summary");
    read("balance", "1");
  }),
  reset: scenario(async ({ add, tap, type, row, read, visible }) => {
    read("empty", "No transactions");
    await tap("feb");
    await add("A", "3", "travel");
    await tap("food");
    await tap("large");
    await type("search", "xyz");
    read("empty", "No matches");
    await tap("resetFilters");
    read("search", "");
    row("A", "travel", 3);
    visible("empty", false);
  }),
};

export function cases(stage, step = 0) {
  const extra = Object.fromEntries(Object.entries(features).slice(0, step));
  return stage === "change" ? { ...base, ...change, ...extra } : base;
}
