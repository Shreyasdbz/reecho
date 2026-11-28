// Exercise the same static export served in production.
import { defineConfig } from "@playwright/test";

export default defineConfig({
  testDir: "./tests",
  use: { baseURL: "http://127.0.0.1:3419" },
  webServer: {
    command: "node_modules/.bin/serve out --listen tcp://127.0.0.1:3419",
    url: "http://127.0.0.1:3419",
  },
});
