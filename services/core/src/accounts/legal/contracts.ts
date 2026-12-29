import { z } from "zod";

/** Legal document types from docs/Envoy/schema.md LegalDocument/LegalAcceptance. */
export const LegalDocumentTypeSchema = z.enum(["terms", "privacy", "aiDisclosure"]);

/** `documentType` query parameter on GET /legal-documents (C-007). */
export const ListLegalDocumentsQuerySchema = z
  .object({
    documentType: LegalDocumentTypeSchema.optional(),
  })
  .strict();

/** POST /account/legal-acceptances request body (C-008, C-007). */
export const AcceptLegalDocumentRequestSchema = z
  .object({
    documentType: LegalDocumentTypeSchema,
    documentVersion: z.string().min(1).max(50),
  })
  .strict();

export type AcceptLegalDocumentRequest = z.infer<typeof AcceptLegalDocumentRequestSchema>;
