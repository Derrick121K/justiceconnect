import { describe, expect, it } from "vitest";
import packageJson from "../package.json";

describe("dependency security overrides", () => {
  it("pins patched transitive Windows process and glob matcher dependencies", () => {
    expect(packageJson.overrides["cross-spawn"]).toBe("7.1.2");
    expect(packageJson.overrides["@typescript-eslint/typescript-estree"].minimatch).toBe("11.0.10");
  });
});
