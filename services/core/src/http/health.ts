/** Internal health state; `unavailable` maps to the contract 503 response. */
export type ServiceHealth = "ok" | "degraded" | "unavailable";

export type HealthCheck = () => ServiceHealth | Promise<ServiceHealth>;
