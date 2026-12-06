import { defineConfig } from "cf/config";

export default defineConfig({
  worker: {
    name: "bend-events",
    compatibilityDate: "2026-11-29",
  },
});
