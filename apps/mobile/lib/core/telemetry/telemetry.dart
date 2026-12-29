/// Mobile telemetry client (`docs/Envoy/analytics.md` § Event Taxonomy,
/// § Analytics Data Governance; `NFR-040`; `apps/mobile/AGENTS.md`
/// correlation and telemetry invariant).
///
/// The library only defines the taxonomy, envelope builder, content checks,
/// and delivery seams. No product events are emitted until a later feature
/// wires an explicit dispatch call.
library;

export 'content.dart';
export 'dispatcher.dart';
export 'errors.dart';
export 'events.dart';
