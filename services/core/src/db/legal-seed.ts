import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";

import type { NodePgDatabase } from "drizzle-orm/node-postgres";

import { legalDocuments, type LegalDocument, type schema } from "./schema.js";

/**
 * Versioned legal content lives beside the migrations so both development and
 * compiled builds resolve the same files. Copy is never embedded in code or
 * code comments; bump the version and add a new file for each legal revision
 * (FEAT-012, FEAT-014, NFR-039).
 */
const legalContentDirectory = new URL("../../drizzle/legal/", import.meta.url);

export type LegalDocumentType = LegalDocument["documentType"];

export interface LegalDocumentSource {
  readonly id: string;
  readonly documentType: LegalDocumentType;
  readonly version: string;
  readonly title: string;
  readonly sourceFile: string;
  readonly effectiveAt: Date;
}

export interface LegalDocumentSeed extends LegalDocumentSource {
  readonly bodyText: string;
}

export const legalDocumentSources: readonly LegalDocumentSource[] = Object.freeze([
  {
    id: "legal_document_terms_v1",
    documentType: "terms",
    version: "v1",
    title: "Envoy Terms of Service",
    sourceFile: "terms.v1.md",
    effectiveAt: new Date("2026-12-29T00:00:00.000Z"),
  },
  {
    id: "legal_document_privacy_v1",
    documentType: "privacy",
    version: "v1",
    title: "Envoy Privacy Policy",
    sourceFile: "privacy.v1.md",
    effectiveAt: new Date("2026-12-29T00:00:00.000Z"),
  },
  {
    id: "legal_document_ai_disclosure_v1",
    documentType: "aiDisclosure",
    version: "v1",
    title: "Envoy AI Disclosure",
    sourceFile: "ai-disclosure.v1.md",
    effectiveAt: new Date("2026-12-29T00:00:00.000Z"),
  },
]);

/** Read every published legal document version from its versioned content file. */
export async function loadLegalDocumentSeeds(): Promise<LegalDocumentSeed[]> {
  return Promise.all(
    legalDocumentSources.map(async (source) => {
      const bodyText = await readFile(
        fileURLToPath(new URL(source.sourceFile, legalContentDirectory)),
        "utf8",
      );
      if (bodyText.trim().length === 0) {
        throw new Error(`Legal document content is empty: ${source.sourceFile}`);
      }
      if (bodyText.length > 100_000) {
        throw new Error(`Legal document content exceeds 100000 characters: ${source.sourceFile}`);
      }
      return { ...source, bodyText };
    }),
  );
}

/**
 * Seed Terms, Privacy, and AI disclosure versions idempotently.
 *
 * Published versions are immutable, so a repeated run leaves existing rows
 * untouched. A revision ships as a new versioned content file instead.
 */
export async function seedLegalDocuments(
  database: NodePgDatabase<typeof schema>,
): Promise<readonly LegalDocumentSeed[]> {
  const seeds = await loadLegalDocumentSeeds();
  await database
    .insert(legalDocuments)
    .values(
      seeds.map((seed) => ({
        id: seed.id,
        documentType: seed.documentType,
        version: seed.version,
        title: seed.title,
        bodyText: seed.bodyText,
        effectiveAt: seed.effectiveAt,
      })),
    )
    .onConflictDoNothing({
      target: [legalDocuments.documentType, legalDocuments.version],
    });
  return seeds;
}
