import { defineConfig } from "@playwright/test";

export default defineConfig({
  testDir: "./e2e",
  use: {
    baseURL: "http://127.0.0.1:8766",
    launchOptions: { executablePath: process.env.JOKERS_TEST_CHROMIUM },
  },
  webServer: {
    command: "npm exec vite preview -- --host 127.0.0.1 --port 8766 --strictPort",
    url: "http://127.0.0.1:8766",
  },
});
