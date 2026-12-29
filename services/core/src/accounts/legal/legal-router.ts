import { Hono } from "hono";

import type { AppEnv } from "../../http/context.js";
import {
  authenticateBearer,
  getRequestCorrelationId,
  parseRequest,
  readJsonBody,
} from "../auth/http.js";
import type { SessionAuthenticator } from "../auth/types.js";
import {
  AcceptLegalDocumentRequestSchema,
  ListLegalDocumentsQuerySchema,
} from "./contracts.js";
import type { LegalService } from "./legal-service.js";

export interface LegalRouterDependencies {
  readonly legalService: LegalService;
  readonly authenticator: SessionAuthenticator;
}

/**
 * HTTP routes for C-007 (published legal documents), C-008 (owner legal
 * acceptance status and acceptance), mounted at their exact contract paths.
 */
export function createLegalRouter(dependencies: LegalRouterDependencies): Hono<AppEnv> {
  const app = new Hono<AppEnv>();
  const { legalService, authenticator } = dependencies;

  app.get("/legal-documents", async (c) => {
    const rawType = c.req.query("documentType");
    const query = parseRequest(ListLegalDocumentsQuerySchema, {
      ...(rawType === undefined ? {} : { documentType: rawType }),
    });
    const items = await legalService.listCurrentDocuments(query.documentType);
    return c.json({ items }, 200);
  });

  app.get("/account/legal-acceptances", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const items = await legalService.listAcceptanceStatuses(owner.accountId);
    return c.json({ items }, 200);
  });

  app.post("/account/legal-acceptances", async (c) => {
    const owner = await authenticateBearer(c, authenticator);
    const correlationId = getRequestCorrelationId(c);
    const input = parseRequest(AcceptLegalDocumentRequestSchema, await readJsonBody(c));
    const acceptance = await legalService.acceptDocument(owner.accountId, input, {
      correlationId,
      sessionId: owner.session.id,
      platform: owner.session.platform,
      locale: owner.account.locale,
    });
    return c.json(acceptance, 201);
  });

  return app;
}
