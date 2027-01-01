import { randomUUID } from "node:crypto";

import { Hono, type Handler } from "hono";

import { createAuthRouter } from "./accounts/auth/auth-router.js";
import {
  createAuthService,
  type AuthService,
  type AuthServiceDependencies,
} from "./accounts/auth/auth-service.js";
import { InMemoryAuthArtifactStore } from "./accounts/auth/artifact-store.js";
import type {
  AccountsDatabase,
  AuthArtifactStore,
  AuthSecurityPolicy,
  IdentityAssertionVerifier,
} from "./accounts/auth/types.js";
import { createLegalRouter } from "./accounts/legal/legal-router.js";
import { createLegalService, type LegalService } from "./accounts/legal/legal-service.js";
import { createOnboardingRouter } from "./accounts/onboarding/onboarding-router.js";
import {
  createOnboardingService,
  type OnboardingService,
} from "./accounts/onboarding/onboarding-service.js";
import { createProvisioningRouter } from "./accounts/provisioning/provisioning-router.js";
import {
  createProvisioningService,
  type ProvisioningService,
} from "./accounts/provisioning/provisioning-service.js";
import {
  createAccountSettingsService,
  type AccountSettingsService,
} from "./accounts/self-service/account-settings-service.js";
import { InMemoryEmailChangeCodeStore } from "./accounts/self-service/email-change-code-store.js";
import {
  createEmailChangeService,
  type EmailChangeService,
} from "./accounts/self-service/email-change-service.js";
import {
  createOwnerProfileService,
  type OwnerProfileService,
} from "./accounts/self-service/owner-profile-service.js";
import { createSelfServiceRouter } from "./accounts/self-service/self-service-router.js";
import type {
  AuthenticationServiceAccountManager,
  EmailChangeCodeStore,
} from "./accounts/self-service/types.js";
import type { AnalyticsDispatcher } from "./analytics/index.js";
import {
  createApprovalsRouter,
  createApprovalsService,
  type ApprovalsService,
} from "./approvals/index.js";
import type { ModelGatewayConfig } from "./config/index.js";
import { HealthResponseSchema } from "./contracts/health.js";
import {
  createControlsRouter,
  createControlsService,
  type ControlsService,
} from "./controls/index.js";
import type { EmailDelivery, PushDelivery } from "./delivery/index.js";
import { createFriendsRouter } from "./friends/friends-router.js";
import { createFriendsService, type FriendsService } from "./friends/friends-service.js";
import type { AppEnv } from "./http/context.js";
import { buildErrorResponse, HttpError, mapError } from "./http/errors.js";
import type { HealthCheck } from "./http/health.js";
import { createLogger, type Logger } from "./http/logger.js";
import {
  correlationMiddleware,
  requestLoggerMiddleware,
  requireCorrelationId,
} from "./http/middleware.js";
import {
  createMemoryRouter,
  createMemoryService,
  type MemoryService,
} from "./memory/index.js";
import {
  createModelGateway,
  type ModelGateway,
  type ModelTransport,
  type ModelUsageStore,
} from "./model-gateway/index.js";
import { createNotificationRouter } from "./notifications/notification-router.js";
import {
  createNotificationService,
  type NotificationService,
} from "./notifications/notification-service.js";
import { createOwnerSessionTurnProcessor } from "./orchestrator/index.js";
import { createPolicyEngine, type PolicyEngine } from "./policy/index.js";
import { createPrivacyRouter } from "./privacy/privacy-router.js";
import { createPrivacyService, type PrivacyService } from "./privacy/privacy-service.js";
import {
  createRetrievalService,
  type RetrievalService,
} from "./retrieval/index.js";
import { createSafetyRouter } from "./safety/safety-router.js";
import { createSafetyService, type SafetyService } from "./safety/safety-service.js";
import {
  createProposalDraftStore,
  createSessionsRouter,
  createSessionsService,
  type OwnerSessionTurnProcessor,
  type ProposalDraftStore,
  type SessionsService,
} from "./sessions/index.js";

/** Shared domain services mounted by the composed Core Service HTTP app. */
export interface CoreServices {
  readonly authService: AuthService;
  readonly legalService: LegalService;
  readonly provisioningService: ProvisioningService;
  readonly onboardingService: OnboardingService;
  readonly accountSettingsService: AccountSettingsService;
  readonly emailChangeService: EmailChangeService;
  readonly ownerProfileService: OwnerProfileService;
  readonly privacyService: PrivacyService;
  readonly friendsService: FriendsService;
  readonly notificationService: NotificationService;
  readonly safetyService: SafetyService;
  readonly modelGateway: ModelGateway;
  readonly policyEngine: PolicyEngine;
  readonly controlsService: ControlsService;
  readonly approvalsService: ApprovalsService;
  readonly memoryService: MemoryService;
  readonly retrievalService: RetrievalService;
  readonly proposalDraftStore: ProposalDraftStore;
  readonly ownerSessionTurnProcessor: OwnerSessionTurnProcessor;
  readonly sessionsService: SessionsService;
}

/** External adapter boundary consumed when building the shared domain services. */
export interface CoreServiceDependencies {
  readonly db: AccountsDatabase;
  readonly identityVerifier: IdentityAssertionVerifier;
  readonly emailDelivery: EmailDelivery;
  readonly pushDelivery: PushDelivery;
  readonly authAccountManager: AuthenticationServiceAccountManager;
  readonly analytics: AnalyticsDispatcher;
  readonly logger: Logger;
  readonly modelGatewayConfig: ModelGatewayConfig;
  readonly clock?: () => Date;
  readonly artifactStore?: AuthArtifactStore;
  readonly emailChangeCodeStore?: EmailChangeCodeStore;
  readonly authPolicy?: Partial<AuthSecurityPolicy>;
  /** Injectable provider transport and usage store for zero-network composition tests. */
  readonly modelGatewayTransport?: ModelTransport;
  readonly modelGatewayUsageStore?: ModelUsageStore;
}

/**
 * Build the shared Core Service domain services once so every router receives
 * the same owner session authenticator, private artifact stores, analytics
 * dispatcher, logger, policy engine, model gateway, retrieval, and orchestrator
 * turn processor (architecture.md § System Components, § Cross-Cutting
 * Concerns).
 */
export function createCoreServices(dependencies: CoreServiceDependencies): CoreServices {
  const clock = dependencies.clock ?? (() => new Date());
  const logger = dependencies.logger;
  const analytics = dependencies.analytics;
  const db = dependencies.db;
  const artifactStore =
    dependencies.artifactStore ?? new InMemoryAuthArtifactStore();
  const emailChangeCodeStore =
    dependencies.emailChangeCodeStore ?? new InMemoryEmailChangeCodeStore();

  const legalService = createLegalService({ db, analytics, logger, clock });
  const provisioningService = createProvisioningService({
    db,
    legalService,
    analytics,
    logger,
    clock,
  });
  const authDependencies: AuthServiceDependencies = {
    db,
    identityVerifier: dependencies.identityVerifier,
    emailDelivery: dependencies.emailDelivery,
    legalService,
    provisioner: provisioningService,
    analytics,
    artifactStore,
    logger,
    clock,
    ...(dependencies.authPolicy === undefined ? {} : { policy: dependencies.authPolicy }),
  };
  const authService = createAuthService(authDependencies);
  const onboardingService = createOnboardingService({
    db,
    legalService,
    analytics,
    logger,
    clock,
  });
  const accountSettingsService = createAccountSettingsService({
    db,
    analytics,
    authAccountManager: dependencies.authAccountManager,
    artifactStore,
    emailChangeCodeStore,
    logger,
    clock,
  });
  const emailChangeService = createEmailChangeService({
    db,
    emailDelivery: dependencies.emailDelivery,
    authAccountManager: dependencies.authAccountManager,
    analytics,
    codeStore: emailChangeCodeStore,
    logger,
    clock,
  });
  const ownerProfileService = createOwnerProfileService({ db, clock });
  const notificationService = createNotificationService({
    db,
    analytics,
    pushDelivery: dependencies.pushDelivery,
    logger,
    clock,
  });
  const friendsService = createFriendsService({
    db,
    notificationService,
    analytics,
    logger,
    clock,
  });
  const privacyService = createPrivacyService({ db, analytics, logger, clock });
  const safetyService = createSafetyService({
    db,
    notificationService,
    clock,
  });

  const modelGateway = createModelGateway({
    config: dependencies.modelGatewayConfig,
    analytics,
    db,
    logger,
    clock,
    ...(dependencies.modelGatewayTransport === undefined
      ? {}
      : { transport: dependencies.modelGatewayTransport }),
    ...(dependencies.modelGatewayUsageStore === undefined
      ? {}
      : { usageStore: dependencies.modelGatewayUsageStore }),
  });
  const policyEngine = createPolicyEngine({ db, clock });
  const controlsService = createControlsService({ db, clock });
  const approvalsService = createApprovalsService({ db, analytics, logger, clock });
  const memoryService = createMemoryService({ db, clock });
  const retrievalService = createRetrievalService({ db });
  const proposalDraftStore = createProposalDraftStore(db, { clock });
  const ownerSessionTurnProcessor = createOwnerSessionTurnProcessor({
    db,
    modelGateway,
    analytics,
    proposalDraftStore,
    retrieval: retrievalService,
    policyEngine,
    logger,
    clock,
  });
  const sessionsService = createSessionsService({
    db,
    analytics,
    logger,
    clock,
    turnProcessor: ownerSessionTurnProcessor,
    proposalDraftStore,
  });

  return {
    authService,
    legalService,
    provisioningService,
    onboardingService,
    accountSettingsService,
    emailChangeService,
    ownerProfileService,
    privacyService,
    friendsService,
    notificationService,
    safetyService,
    modelGateway,
    policyEngine,
    controlsService,
    approvalsService,
    memoryService,
    retrievalService,
    proposalDraftStore,
    ownerSessionTurnProcessor,
    sessionsService,
  };
}

export interface AppOptions {
  readonly logger?: Logger;
  readonly healthCheck?: HealthCheck;
  /**
   * Domain services to mount. Omit only for the Phase 0 health/middleware
   * baseline; the Core Service entrypoint always supplies the full runtime.
   */
  readonly services?: CoreServices;
}

const SERVICE_UNAVAILABLE_MESSAGE = "The service is temporarily unavailable. Try again shortly.";

/**
 * Mount every frozen Phase 1 contract route group exactly once:
 * - C-002–C-006 public auth provider route group and owner sign-out
 * - C-007–C-010 published legal documents, owner legal acceptance, onboarding,
 *   and personal-agent provisioning/status with their legal and agent gates
 * - C-011–C-018 owner self-service, privacy, and profile
 * - C-019–C-024 friendships, consent, blocking, and friend groups
 * - C-050–C-053 notifications and device registrations
 * - C-054 safety reports
 * Retired C-001 is intentionally not exposed.
 */
function mountPhase1Routers(app: Hono<AppEnv>, services: CoreServices): void {
  const authenticator = services.authService;

  app.route("/", createAuthRouter({ authService: services.authService }));
  app.route(
    "/",
    createLegalRouter({ legalService: services.legalService, authenticator }),
  );
  app.route(
    "/",
    createProvisioningRouter({
      provisioningService: services.provisioningService,
      authenticator,
    }),
  );
  app.route(
    "/",
    createOnboardingRouter({
      onboardingService: services.onboardingService,
      authenticator,
    }),
  );
  app.route(
    "/",
    createSelfServiceRouter({
      accountSettingsService: services.accountSettingsService,
      emailChangeService: services.emailChangeService,
      ownerProfileService: services.ownerProfileService,
      authenticator,
    }),
  );
  app.route(
    "/",
    createPrivacyRouter({ privacyService: services.privacyService, authenticator }),
  );
  app.route(
    "/",
    createFriendsRouter({ friendsService: services.friendsService, authenticator }),
  );
  app.route(
    "/",
    createNotificationRouter({
      notificationService: services.notificationService,
      authenticator,
    }),
  );
  app.route(
    "/",
    createSafetyRouter({ safetyService: services.safetyService, authenticator }),
  );
}

/**
 * Mount every frozen Phase 2 contract route group exactly once:
 * - C-025–C-027 owner sessions, session detail, messages, search, and turns
 * - C-035–C-038 policy rules, conflict validation, and response design
 * - C-043–C-044 confirmed memory list/create, correction, and deletion
 * - C-045–C-046 approval requests list, detail, and decision
 * Later-phase contract paths stay unmounted until their ships.
 */
function mountPhase2Routers(app: Hono<AppEnv>, services: CoreServices): void {
  const authenticator = services.authService;

  app.route(
    "/",
    createControlsRouter({ controlsService: services.controlsService, authenticator }),
  );
  app.route(
    "/",
    createApprovalsRouter({
      approvalsService: services.approvalsService,
      authenticator,
    }),
  );
  app.route(
    "/",
    createMemoryRouter({ memoryService: services.memoryService, authenticator }),
  );
  app.route(
    "/",
    createSessionsRouter({
      sessionsService: services.sessionsService,
      authenticator,
    }),
  );
}

/**
 * Build the Core Service HTTP app: correlation id enforcement, structured
 * request logs, the C-055 health interface, every Phase 1 and Phase 2 domain
 * router when services are supplied, and contract Error mapping for all
 * failures.
 */
export function createApp(options: AppOptions = {}): Hono<AppEnv> {
  const logger = options.logger ?? createLogger({ level: "info" });
  const healthCheck: HealthCheck = options.healthCheck ?? (() => "ok");
  const app = new Hono<AppEnv>();

  app.use("*", correlationMiddleware());
  app.use("*", requestLoggerMiddleware(logger));
  app.use("*", requireCorrelationId());

  const healthHandler: Handler<AppEnv> = async (c) => {
    let status: Awaited<ReturnType<HealthCheck>>;
    try {
      status = await healthCheck();
    } catch (error) {
      logger.child(c.get("correlationId")).error("health.check_failed", {
        errorName: error instanceof Error ? error.name : "UnknownError",
      });
      throw new HttpError(503, "service_unavailable", SERVICE_UNAVAILABLE_MESSAGE);
    }

    if (status === "unavailable" || (status !== "ok" && status !== "degraded")) {
      logger.child(c.get("correlationId")).warn("health.unavailable", {});
      throw new HttpError(503, "service_unavailable", SERVICE_UNAVAILABLE_MESSAGE);
    }

    const body = HealthResponseSchema.parse({ status });
    return c.json(body, 200);
  };

  // `/healthz` is the Phase 0 boot/readiness probe; `/health` is the exact
  // frozen C-055 path in `.contracts/api/openapi.yaml`.
  app.get("/healthz", healthHandler);
  app.get("/health", healthHandler);

  if (options.services !== undefined) {
    mountPhase1Routers(app, options.services);
    mountPhase2Routers(app, options.services);
  }

  app.notFound((c) => {
    const valid = (c.get("correlationValid") as boolean | undefined) ?? false;
    const correlationId = valid ? c.get("correlationId") : undefined;
    const body = buildErrorResponse(
      {
        status: 404,
        code: "not_found",
        message: "The requested resource was not found.",
      },
      correlationId,
    );
    return c.json(body, 404);
  });

  app.onError((error, c) => {
    const mapped = mapError(error);
    const valid = (c.get("correlationValid") as boolean | undefined) ?? false;
    const correlationId = valid ? c.get("correlationId") : undefined;
    const logCorrelationId = (c.get("correlationId") as string | undefined) ?? randomUUID();
    const fields = {
      code: mapped.code,
      status: mapped.status,
      errorName: error instanceof Error ? error.name : "UnknownError",
      method: c.req.method,
      path: c.req.path,
    };

    if (mapped.status >= 500) {
      logger.child(logCorrelationId).error("request.error", fields);
    } else {
      logger.child(logCorrelationId).warn("request.error", fields);
    }

    const body = buildErrorResponse(mapped, correlationId);
    return c.json(body, mapped.status);
  });

  return app;
}
