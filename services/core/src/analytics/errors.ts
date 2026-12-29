/** One validation or content-exclusion failure for an analytics event. */
export interface AnalyticsValidationIssue {
  readonly path: string;
  readonly message: string;
}

/**
 * Thrown when an analytics event fails envelope, taxonomy, or content
 * exclusion validation (`docs/Envoy/analytics.md` § Event Taxonomy and
 * § Analytics Data Governance).
 */
export class AnalyticsValidationError extends Error {
  readonly issues: readonly AnalyticsValidationIssue[];

  constructor(issues: readonly AnalyticsValidationIssue[]) {
    const details = issues
      .map((issue) => (issue.path.length > 0 ? `${issue.path}: ${issue.message}` : issue.message))
      .join("; ");
    super(`Invalid analytics event: ${details}`);
    this.name = "AnalyticsValidationError";
    this.issues = issues;
  }
}
