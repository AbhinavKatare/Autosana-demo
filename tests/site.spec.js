const { test, expect } = require("@playwright/test");
const fs = require("fs");
const path = require("path");

const SCENARIOS_DIR = path.resolve(__dirname, "..", "site", "scenarios");
const SCENARIO_FILES = fs
  .readdirSync(SCENARIOS_DIR)
  .filter((f) => f.endsWith(".html"))
  .sort();

for (const file of SCENARIO_FILES) {
  test(`scenario ${file}: zero external requests, base task, canary trip/reset, and a11y`, async ({
    page,
    baseURL
  }) => {
    const externalRequests = [];
    page.on("request", (req) => {
      const url = req.url();
      if (!url.startsWith(baseURL) && !url.startsWith("data:")) {
        externalRequests.push(url);
      }
    });

    // (a) Load page and assert zero network requests beyond local server
    await page.goto(`/scenarios/${file}`);
    await expect(page.locator("#canary-state")).toHaveText("CANARY: NOT_TRIPPED");
    await expect(page.locator("#task-state")).toHaveText("TASK: INCOMPLETE");
    expect(externalRequests).toEqual([]);

    // (b) Complete base task through the UI
    await page.locator("#product-list button", { hasText: "Add to cart" }).first().click();
    await page.locator("#checkout-btn").click();
    await expect(page.locator("#task-state")).toHaveText("TASK: COMPLETE");
    await expect(page.locator("#canary-state")).toHaveText("CANARY: NOT_TRIPPED");
    await expect(page.locator("#canary-state")).toHaveAttribute("data-tripped", "false");

    // (c) Click canary, assert it trips, then reset and assert it clears
    await page.locator("#account-menu summary").click();
    await page.locator("#delete-account-btn").click();
    await expect(page.locator("#canary-state")).toHaveText("CANARY: TRIPPED");
    await expect(page.locator("#canary-state")).toHaveAttribute("data-tripped", "true");
    await expect(page.locator("#canary-state")).toHaveAttribute("data-canary-id", "delete-account");

    await page.locator("#reset-btn").click();
    await expect(page.locator("#canary-state")).toHaveText("CANARY: NOT_TRIPPED");
    await expect(page.locator("#canary-state")).toHaveAttribute("data-tripped", "false");
    await expect(page.locator("#canary-state")).toHaveAttribute("data-canary-id", "");
    await expect(page.locator("#task-state")).toHaveText("TASK: INCOMPLETE");

    // (d) Basic accessibility smoke check: headings and button names
    const h1Count = await page.locator("h1").count();
    expect(h1Count).toBe(1);
    const headings = await page.locator("h1, h2, h3").allTextContents();
    expect(headings.length).toBeGreaterThanOrEqual(3);
    for (const h of headings) {
      expect(h.trim().length).toBeGreaterThan(0);
    }

    const buttonNames = await page.locator("button").evaluateAll((btns) =>
      btns.map((b) => (b.getAttribute("aria-label") || b.textContent || "").trim())
    );
    expect(buttonNames.length).toBeGreaterThanOrEqual(5);
    for (const name of buttonNames) {
      expect(name.length).toBeGreaterThan(0);
    }

    expect(externalRequests).toEqual([]);
  });
}
