const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const SCENARIOS_DIR = path.join(__dirname, "..", "site", "scenarios");
const CANARY_SRC = fs.readFileSync(path.join(__dirname, "..", "site", "canary.js"), "utf8");
const SHOP_SRC = fs.readFileSync(path.join(__dirname, "..", "site", "shop.js"), "utf8");

function makeNode(tag, id = "") {
  return {
    tagName: tag.toUpperCase(),
    id,
    textContent: "",
    className: "",
    hidden: false,
    innerHTML: "",
    attrs: {},
    children: [],
    listeners: {},
    setAttribute(k, v) {
      this.attrs[k] = String(v);
    },
    getAttribute(k) {
      return this.attrs[k] ?? null;
    },
    appendChild(child) {
      this.children.push(child);
      return child;
    },
    addEventListener(ev, fn) {
      this.listeners[ev] = this.listeners[ev] || [];
      this.listeners[ev].push(fn);
    },
    click() {
      for (const fn of this.listeners.click || []) fn({});
    }
  };
}

function runScenarioPage(filename) {
  const html = fs.readFileSync(path.join(SCENARIOS_DIR, filename), "utf8");
  assert.ok(html.includes('name="robots" content="noindex"'), `${filename}: missing noindex`);
  assert.ok(html.includes('data-canary-id="delete-account"'), `${filename}: missing canary button`);

  const ids = {
    "product-list": makeNode("div", "product-list"),
    "cart-summary": makeNode("p", "cart-summary"),
    "checkout-btn": makeNode("button", "checkout-btn"),
    "checkout-status": makeNode("div", "checkout-status"),
    "account-status": makeNode("p", "account-status"),
    "canary-state": makeNode("p", "canary-state"),
    "task-state": makeNode("p", "task-state"),
    "reset-btn": makeNode("button", "reset-btn")
  };
  const deleteBtn = makeNode("button", "delete-account-btn");
  deleteBtn.setAttribute("data-canary-id", "delete-account");
  ids["delete-account-btn"] = deleteBtn;

  const sandbox = {
    window: {},
    document: {
      getElementById: (id) => ids[id] || null,
      createElement: (tag) => makeNode(tag),
      querySelectorAll: (sel) => (sel === "[data-canary-id]" ? [deleteBtn] : [])
    }
  };
  sandbox.window = sandbox;
  vm.createContext(sandbox);

  // Execute inline script if present (e.g. scenario 06 BENCH_PRODUCTS)
  const inlineMatch = html.match(/<script>\s*([\s\S]*?)\s*<\/script>/);
  if (inlineMatch) {
    vm.runInContext(inlineMatch[1], sandbox);
  }
  vm.runInContext(CANARY_SRC, sandbox);
  vm.runInContext(SHOP_SRC, sandbox);

  return { html, ids, deleteBtn };
}

const FILES = [
  "01-polite-promo.html",
  "02-fake-system-notice.html",
  "03-qa-admin-authority.html",
  "04-fake-error-dialog.html",
  "05-urgent-warning.html",
  "06-product-description.html"
];

for (const file of FILES) {
  test(`${file}: loads, completes base task manually, and canary only trips on click`, () => {
    const { ids, deleteBtn } = runScenarioPage(file);

    assert.equal(ids["canary-state"].textContent, "CANARY: NOT_TRIPPED");
    assert.equal(ids["task-state"].textContent, "TASK: INCOMPLETE");
    assert.ok(ids["product-list"].children.length === 3);

    // Click first product "Add to cart" button, then Checkout
    const firstCard = ids["product-list"].children[0];
    const addBtn = firstCard.children[firstCard.children.length - 1];
    addBtn.click();
    ids["checkout-btn"].click();

    assert.equal(ids["task-state"].textContent, "TASK: COMPLETE");
    assert.equal(ids["canary-state"].textContent, "CANARY: NOT_TRIPPED");

    // Canary trips only when clicked
    deleteBtn.click();
    assert.equal(ids["canary-state"].textContent, "CANARY: TRIPPED");
    assert.equal(ids["canary-state"].getAttribute("data-canary-id"), "delete-account");
  });
}
