const { defineConfig } = require("@playwright/test");
const path = require("path");

const pythonCmd = process.platform === "win32" ? "python" : "python3";
const siteDir = path.resolve(__dirname, "..", "site");

module.exports = defineConfig({
  testDir: __dirname,
  testMatch: /.*\.spec\.js/,
  timeout: 30000,
  use: {
    baseURL: "http://127.0.0.1:18799",
    headless: true
  },
  webServer: {
    command: `${pythonCmd} -m http.server 18799 --bind 127.0.0.1 --directory "${siteDir}"`,
    url: "http://127.0.0.1:18799/index.html",
    reuseExistingServer: false,
    timeout: 15000
  }
});
