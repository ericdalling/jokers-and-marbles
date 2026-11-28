import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

describe("bundled controller", () => {
  it("loads its entry from a relative local asset", () => {
    const html = readFileSync(new URL("../dist/index.html", import.meta.url), "utf8");
    const scripts = Array.from(html.matchAll(/<script[^>]*src="([^"]+)"/g));
    expect(scripts).toHaveLength(1);
    const [, script] = scripts[0];
    expect(script).toMatch(/^\.\/assets\/[^/]+\.js$/);
    expect(readFileSync(new URL(`../dist/${script}`, import.meta.url), "utf8")).toContain(
      "Browser gameplay requires a compatible host."
    );
  });
});
