import 'dart:collection';

import 'errors.dart';

/// Content-exclusion checks for telemetry payloads (`docs/Envoy/analytics.md`
/// § Analytics Data Governance): properties carry record IDs and categorical
/// states only. Message bodies, thread purposes, memory text, report
/// descriptions, email, names, credentials, tokens, and unmasked identity never
/// enter an event.
const Set<String> _forbiddenKeyExact = <String>{
  'message',
  'body',
  'content',
  'text',
  'purpose',
  'memory',
  'summary',
  'description',
  'name',
  'email',
  'password',
  'passcode',
  'secret',
  'token',
  'authorization',
  'cookie',
  'credential',
  'credentials',
  'bearer',
  'phone',
  'address',
  'ssn',
  'iban',
  'cardnumber',
  'apikey',
  'privatekey',
};

const List<String> _forbiddenKeySuffixes = <String>[
  'body',
  'content',
  'purpose',
  'summary',
  'description',
  'text',
  'memory',
  'message',
  'name',
  'email',
  'token',
  'password',
  'passcode',
  'secret',
  'credential',
  'credentials',
  'authorization',
  'cookie',
  'bearer',
  'phone',
  'address',
  'ssn',
  'iban',
  'cardnumber',
  'apikey',
  'privatekey',
];

const List<String> _forbiddenKeyFragments = <String>[
  'email',
  'token',
  'password',
  'passcode',
  'secret',
  'credential',
  'authorization',
  'cookie',
  'phone',
  'address',
  'cardnumber',
  'apikey',
  'privatekey',
];

final RegExp _emailPattern = RegExp(
  r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}',
  caseSensitive: false,
);

final RegExp _authorizationCredentialPattern = RegExp(
  r'\b(?:Bearer|Basic)\s+\S+',
  caseSensitive: false,
);

final RegExp _jwtPattern = RegExp(
  r'\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b',
);

String _normalizeKey(String key) {
  return key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}

bool _isForbiddenKey(String key) {
  final String normalized = _normalizeKey(key);
  if (normalized.isEmpty) {
    return false;
  }
  if (_forbiddenKeyExact.contains(normalized)) {
    return true;
  }
  return _forbiddenKeySuffixes.any(normalized.endsWith) ||
      _forbiddenKeyFragments.any(normalized.contains);
}

void _scanValue(
  Object? value,
  String path,
  List<TelemetryValidationIssue> issues,
  Set<Object> seen,
) {
  if (value is String) {
    if (_emailPattern.hasMatch(value)) {
      issues.add(
        TelemetryValidationIssue(
          path: path,
          message: 'Event payloads must not contain email addresses.',
        ),
      );
    }
    if (_authorizationCredentialPattern.hasMatch(value)) {
      issues.add(
        TelemetryValidationIssue(
          path: path,
          message: 'Event payloads must not contain authorization credentials.',
        ),
      );
    }
    if (_jwtPattern.hasMatch(value)) {
      issues.add(
        TelemetryValidationIssue(
          path: path,
          message: 'Event payloads must not contain tokens.',
        ),
      );
    }
    return;
  }

  if (value is List) {
    if (!seen.add(value)) {
      return;
    }
    try {
      for (var index = 0; index < value.length; index++) {
        _scanValue(value[index], '$path[$index]', issues, seen);
      }
    } finally {
      seen.remove(value);
    }
    return;
  }

  if (value is Map) {
    if (!seen.add(value)) {
      return;
    }
    try {
      for (final MapEntry<Object?, Object?> entry in value.entries) {
        final String key = entry.key.toString();
        final String childPath = '$path.$key';
        if (_isForbiddenKey(key)) {
          issues.add(
            TelemetryValidationIssue(
              path: childPath,
              message: 'Event must not include forbidden content key "$key".',
            ),
          );
          continue;
        }
        _scanValue(entry.value, childPath, issues, seen);
      }
    } finally {
      seen.remove(value);
    }
  }
}

/// Return every forbidden content key or value in an event payload.
///
/// The scan walks the whole envelope recursively and never echoes raw values
/// into an issue, so diagnostics cannot leak the sensitive content they reject.
List<TelemetryValidationIssue> findForbiddenAnalyticsContent(Object? input) {
  if (input is! Map) {
    return <TelemetryValidationIssue>[];
  }

  final List<TelemetryValidationIssue> issues = <TelemetryValidationIssue>[];
  final Set<Object> seen = HashSet<Object>.identity();

  for (final MapEntry<Object?, Object?> entry in input.entries) {
    final String key = entry.key.toString();
    if (key == 'event_name') {
      continue;
    }
    if (_isForbiddenKey(key)) {
      issues.add(
        TelemetryValidationIssue(
          path: key,
          message: 'Event must not include forbidden content key "$key".',
        ),
      );
      continue;
    }
    _scanValue(entry.value, key, issues, seen);
  }

  return issues;
}
