import { mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import {
  assertPinnedConfigMatchesGateway,
  loadPinnedConfig,
  parsePinnedConfig,
  PinnedConfigMismatchError,
  PinnedConfigValidationError,
} from "../src/config.js";

const validPin = {
  provider: "OpenCode Go",
  model: "Muse Ember 1.1",
  modelVersion: "1.1",
  temperature: 0,
  topP: 1,
  seed: 0,
};

const temporaryDirectories: string[] = [];

afterEach(async () => {
  await Promise.all(
    temporaryDirectories.splice(0).map((directory) => rm(directory, { recursive: true, force: true })),
  );
});

describe("pinned evaluation configuration (NFR-020 to NFR-022)", () => {
  it("accepts and freezes a complete pin", () => {
    const parsed = parsePinnedConfig(validPin);
    expect(parsed).toEqual(validPin);
    expect(Object.isFrozen(parsed)).toBe(true);
  });

  it("rejects missing pins and out-of-range decoding values with variable names", () => {
    try {
      parsePinnedConfig({ provider: "OpenCode Go", temperature: 3, topP: 0, seed: -1 });
      expect.unreachable("expected invalid pin to throw");
    } catch (error) {
      expect(error).toBeInstanceOf(PinnedConfigValidationError);
      const issues = (error as PinnedConfigValidationError).issues.join("\n");
      expect(issues).toContain("model");
      expect(issues).toContain("modelVersion");
      expect(issues).toContain("temperature");
      expect(issues).toContain("topP");
      expect(issues).toContain("seed");
    }
  });

  it("rejects unknown pin fields", () => {
    expect(() => parsePinnedConfig({ ...validPin, fallbackModel: "other" })).toThrow(
      PinnedConfigValidationError,
    );
  });

  it("refuses to load a missing or malformed pin file without falling back", async () => {
    const directory = await mkdtemp(join(tmpdir(), "envoy-eval-config-"));
    temporaryDirectories.push(directory);
    const malformed = join(directory, "bad.json");
    await writeFile(malformed, "{ not json", "utf8");

    await expect(loadPinnedConfig(join(directory, "missing.json"))).rejects.toThrow(
      PinnedConfigValidationError,
    );
    await expect(loadPinnedConfig(malformed)).rejects.toThrow(PinnedConfigValidationError);
  });

  it("reports every field that differs from the Model Gateway pin", () => {
    const pinned = parsePinnedConfig(validPin);
    const gateway = parsePinnedConfig({
      ...validPin,
      modelVersion: "1.2",
      temperature: 0.7,
      topP: 0.9,
      seed: 42,
    });

    try {
      assertPinnedConfigMatchesGateway(pinned, gateway);
      expect.unreachable("expected mismatched pins to throw");
    } catch (error) {
      expect(error).toBeInstanceOf(PinnedConfigMismatchError);
      const differences = (error as PinnedConfigMismatchError).differences;
      expect(differences.map((difference) => difference.field)).toEqual([
        "modelVersion",
        "temperature",
        "topP",
        "seed",
      ]);
      expect((error as PinnedConfigMismatchError).message).toContain("Refusing to run");
    }
  });

  it("accepts identical evaluation and Model Gateway pins", () => {
    const pinned = parsePinnedConfig(validPin);
    expect(() => assertPinnedConfigMatchesGateway(pinned, parsePinnedConfig(validPin))).not.toThrow();
  });
});
