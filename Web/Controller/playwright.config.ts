import { defineConfig } from "@playwright/test";

const nativeFixture = process.env.JOKERS_NATIVE_FIXTURE;

export default defineConfig({
  testDir: "./e2e",
  use: {
    trace: "retain-on-failure",
    baseURL: "http://127.0.0.1:8766",
    launchOptions: { executablePath: process.env.JOKERS_TEST_CHROMIUM },
  },
  webServer: nativeFixture ? undefined : {
    command: "npm exec vite preview -- --host 127.0.0.1 --port 8766 --strictPort",
    url: "http://127.0.0.1:8766",
  },
});
