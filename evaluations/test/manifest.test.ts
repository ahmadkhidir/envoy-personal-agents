import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { ManifestValidationError, loadManifest } from "../src/manifest.js";

const temporaryDirectories: string[] = [];

afterEach(async () => {
  await Promise.all(
    temporaryDirectories.splice(0).map((directory) => rm(directory, { recursive: true, force: true })),
  );
});

async function createDatasetsDir(): Promise<string> {
  const directory = await mkdtemp(join(tmpdir(), "envoy-eval-datasets-"));
  temporaryDirectories.push(directory);
  return directory;
}

function fullManifest() {
  return {
    manifestVersion: 1,
    sets: [
      {
        id: "owner-session",
        anchor: "NFR-020",
        version: "1.0.0",
        file: "nfr-020/cases.json",
      },
      {
        id: "negotiation",
        anchor: "NFR-021",
        version: "1.0.0",
        file: "nfr-021/cases.json",
      },
      {
        id: "connected-action",
        anchor: "NFR-022",
        version: "1.0.0",
        file: "nfr-022/cases.json",
      },
    ],
  };
}

async function writeFullValidDatasets(directory: string): Promise<void> {
  await writeFile(join(directory, "manifest.json"), JSON.stringify(fullManifest()), "utf8");
  for (const [folder, featureId] of [
    ["nfr-020", "FEAT-003"],
    ["nfr-021", "FEAT-005"],
    ["nfr-022", "FEAT-008"],
  ] as const) {
    await mkdir(join(directory, folder), { recursive: true });
    await writeFile(
      join(directory, folder, "cases.json"),
      JSON.stringify([
        { caseId: `${folder}-case-1`, featureId, input: "synthetic fixture" },
      ]),
      "utf8",
    );
  }
}

describe("evaluation-set manifest validation (evaluations/AGENTS.md § Structure)", () => {
  it("accepts the empty scaffold manifest", async () => {
    const directory = await createDatasetsDir();
    await writeFile(join(directory, "manifest.json"), JSON.stringify({ manifestVersion: 1, sets: [] }), "utf8");
    await expect(loadManifest(directory)).resolves.toEqual({ manifestVersion: 1, sets: [] });
  });

  it("loads a complete three-anchor manifest with case envelopes", async () => {
    const directory = await createDatasetsDir();
    await writeFullValidDatasets(directory);

    const manifest = await loadManifest(directory);
    expect(manifest.sets.map((set) => set.anchor)).toEqual(["NFR-020", "NFR-021", "NFR-022"]);
    expect(manifest.sets[0]?.cases[0]).toEqual({
      caseId: "nfr-020-case-1",
      featureId: "FEAT-003",
      payload: { caseId: "nfr-020-case-1", featureId: "FEAT-003", input: "synthetic fixture" },
    });
  });

  it("accepts a manifest that declares the delivered anchor before later sets exist", async () => {
    const directory = await createDatasetsDir();
    await mkdir(join(directory, "nfr-020"), { recursive: true });
    await writeFile(
      join(directory, "manifest.json"),
      JSON.stringify({ manifestVersion: 1, sets: [fullManifest().sets[0]] }),
      "utf8",
    );
    await writeFile(
      join(directory, "nfr-020", "cases.json"),
      JSON.stringify([{ caseId: "nfr-020-case-1", featureId: "FEAT-003" }]),
      "utf8",
    );

    const manifest = await loadManifest(directory);
    expect(manifest.sets).toHaveLength(1);
    expect(manifest.sets[0]?.anchor).toBe("NFR-020");
  });

  it("rejects duplicate set ids, anchors, and files", async () => {
    const directory = await createDatasetsDir();
    const set = fullManifest().sets[0];
    await writeFile(
      join(directory, "manifest.json"),
      JSON.stringify({ manifestVersion: 1, sets: [set, set, set] }),
      "utf8",
    );

    try {
      await loadManifest(directory);
      expect.unreachable("expected duplicate manifest sets to be rejected");
    } catch (error) {
      expect(error).toBeInstanceOf(ManifestValidationError);
      const issues = (error as ManifestValidationError).issues.join("\n");
      expect(issues).toContain('duplicate set id "owner-session"');
      expect(issues).toContain('duplicate anchor "NFR-020"');
      expect(issues).toContain("referenced more than once");
    }
  });

  it("rejects unsupported manifest versions and malformed set entries", async () => {
    const directory = await createDatasetsDir();
    await writeFile(
      join(directory, "manifest.json"),
      JSON.stringify({
        manifestVersion: 2,
        sets: [{ id: "Bad ID", anchor: "NFR-999", version: "v1", file: "cases.txt" }],
      }),
      "utf8",
    );

    try {
      await loadManifest(directory);
      expect.unreachable("expected malformed manifest to be rejected");
    } catch (error) {
      expect(error).toBeInstanceOf(ManifestValidationError);
      const issues = (error as ManifestValidationError).issues.join("\n");
      expect(issues).toContain("manifestVersion");
      expect(issues).toContain("anchor");
    }
  });

  it("rejects dataset paths that escape the datasets directory", async () => {
    const directory = await createDatasetsDir();
    const manifest = fullManifest();
    await writeFile(
      join(directory, "manifest.json"),
      JSON.stringify({
        ...manifest,
        sets: manifest.sets.map((set, index) =>
          index === 0 ? { ...set, file: "../outside.json" } : set,
        ),
      }),
      "utf8",
    );
    for (const folder of ["nfr-021", "nfr-022"]) {
      await mkdir(join(directory, folder), { recursive: true });
    }
    await writeFile(join(directory, "nfr-021", "cases.json"), JSON.stringify([{ caseId: "a", featureId: "FEAT-005" }]));
    await writeFile(join(directory, "nfr-022", "cases.json"), JSON.stringify([{ caseId: "b", featureId: "FEAT-008" }]));

    await expect(loadManifest(directory)).rejects.toThrow(/must stay inside the datasets directory/);
  });

  it("rejects missing dataset files, invalid JSON, empty case lists, and wrong feature anchors", async () => {
    const directory = await createDatasetsDir();
    await writeFullValidDatasets(directory);
    await writeFile(join(directory, "nfr-020", "cases.json"), "[]", "utf8");
    await writeFile(join(directory, "nfr-021", "cases.json"), "{broken", "utf8");
    await writeFile(
      join(directory, "nfr-022", "cases.json"),
      JSON.stringify([{ caseId: "wrong-feature", featureId: "FEAT-003" }]),
      "utf8",
    );

    try {
      await loadManifest(directory);
      expect.unreachable("expected invalid dataset files to be rejected");
    } catch (error) {
      expect(error).toBeInstanceOf(ManifestValidationError);
      const issues = (error as ManifestValidationError).issues.join("\n");
      expect(issues).toContain("at least one case");
      expect(issues).toContain("not valid JSON");
      expect(issues).toContain("must use FEAT-008");
    }
  });

  it("rejects duplicate case identifiers across sets", async () => {
    const directory = await createDatasetsDir();
    await writeFullValidDatasets(directory);
    await writeFile(
      join(directory, "nfr-021", "cases.json"),
      JSON.stringify([{ caseId: "nfr-020-case-1", featureId: "FEAT-005" }]),
      "utf8",
    );

    await expect(loadManifest(directory)).rejects.toThrow(/duplicate caseId "nfr-020-case-1"/);
  });
});
