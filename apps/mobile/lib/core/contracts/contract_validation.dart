/// Contract validation primitives for the frozen Core Service HTTP contracts
/// under `.contracts/api/paths/C-###-*.yaml`.
///
/// Every response and request payload crosses this layer before a feature
/// renders or sends it, so a shape drift is surfaced as a typed validation
/// failure instead of leaking an unvalidated map into product state
/// (`apps/mobile/AGENTS.md` contract conformance invariant).
library;

/// One shape or value violation found while parsing a Core Service payload.
class ContractValidationIssue {
  const ContractValidationIssue({required this.path, required this.message});

  /// Dot-separated location in the payload, such as `account.spendCurrency`.
  final String path;

  /// Human-readable reason the value was rejected. Never contains the value.
  final String message;

  @override
  String toString() => path.isEmpty ? message : '$path: $message';
}

/// Thrown when a payload does not conform to the contract it cites.
class ContractValidationException implements Exception {
  ContractValidationException(
    this.contractId,
    List<ContractValidationIssue> issues,
  ) : issues = List<ContractValidationIssue>.unmodifiable(issues),
      message =
          '$contractId payload does not conform: '
          '${issues.map((ContractValidationIssue issue) => issue.toString()).join('; ')}';

  /// Contract anchor, such as `C-002`.
  final String contractId;

  /// Every violation found while validating the payload.
  final List<ContractValidationIssue> issues;

  /// Combined diagnostic message. Never includes raw payload values.
  final String message;

  @override
  String toString() => 'ContractValidationException: $message';
}

/// Parser signature shared by every domain model. [path] and [contractId] are
/// carried into validation errors for nested records.
typedef JsonModelParser<T> = T Function(
  Object? json, {
  String path,
  String? contractId,
});

/// Strict reader over one JSON object from a frozen contract.
///
/// Reading checks the declared `additionalProperties: false` allow-list up
/// front, then exposes typed accessors with the schema constraints the model
/// cites. Values are never copied into error messages.
class ContractReader {
  ContractReader(
    Object? value, {
    required this.contractId,
    required this.path,
    required Set<String> allowedKeys,
  }) : _values = _readObject(
         value,
         contractId: contractId,
         path: path,
         allowedKeys: allowedKeys,
       );

  /// Contract anchor, such as `C-002`.
  final String contractId;

  /// Path of this object inside the enclosing payload.
  final String path;

  final Map<String, Object?> _values;

  static Map<String, Object?> _readObject(
    Object? value, {
    required String contractId,
    required String path,
    required Set<String> allowedKeys,
  }) {
    if (value is! Map) {
      throw ContractValidationException(contractId, <ContractValidationIssue>[
        ContractValidationIssue(path: path, message: 'Must be a JSON object.'),
      ]);
    }
    final Map<String, Object?> values = <String, Object?>{};
    for (final MapEntry<Object?, Object?> entry in value.entries) {
      final Object? rawKey = entry.key;
      if (rawKey is! String) {
        throw ContractValidationException(contractId, <ContractValidationIssue>[
          ContractValidationIssue(
            path: path,
            message: 'Property names must be strings.',
          ),
        ]);
      }
      if (!allowedKeys.contains(rawKey)) {
        throw ContractValidationException(contractId, <ContractValidationIssue>[
          ContractValidationIssue(
            path: _join(path, rawKey),
            message: 'Unknown property.',
          ),
        ]);
      }
      values[rawKey] = entry.value;
    }
    return values;
  }

  static String _join(String path, String key) =>
      path.isEmpty ? key : '$path.$key';

  Never _fail(String key, String message) {
    throw ContractValidationException(contractId, <ContractValidationIssue>[
      ContractValidationIssue(path: _join(path, key), message: message),
    ]);
  }

  bool _contains(String key) =>
      _values.containsKey(key) && _values[key] != null;

  /// Raw value of a required property, whether object, array, or scalar.
  Object? requiredRaw(String key) {
    if (!_contains(key)) {
      _fail(key, 'Required property is missing.');
    }
    return _values[key];
  }

  String _stringValue(
    String key,
    Object? raw, {
    int? minLength,
    int? maxLength,
    RegExp? pattern,
    String? patternMessage,
    bool allowEmpty = true,
  }) {
    if (raw is! String) {
      _fail(key, 'Must be a string.');
    }
    if (!allowEmpty && raw.isEmpty) {
      _fail(key, 'Must not be empty.');
    }
    if (minLength != null && raw.length < minLength) {
      _fail(key, 'Must be at least $minLength characters.');
    }
    if (maxLength != null && raw.length > maxLength) {
      _fail(key, 'Must be $maxLength characters or fewer.');
    }
    if (pattern != null && !pattern.hasMatch(raw)) {
      _fail(key, patternMessage ?? 'Has an invalid format.');
    }
    return raw;
  }

  String requiredString(
    String key, {
    int? minLength,
    int? maxLength,
    RegExp? pattern,
    String? patternMessage,
    bool allowEmpty = true,
  }) {
    if (!_contains(key)) {
      _fail(key, 'Required property is missing.');
    }
    return _stringValue(
      key,
      _values[key],
      minLength: minLength,
      maxLength: maxLength,
      pattern: pattern,
      patternMessage: patternMessage,
      allowEmpty: allowEmpty,
    );
  }

  String? optionalString(
    String key, {
    int? minLength,
    int? maxLength,
    RegExp? pattern,
    String? patternMessage,
    bool allowEmpty = true,
  }) {
    if (!_values.containsKey(key)) {
      return null;
    }
    return _stringValue(
      key,
      _values[key],
      minLength: minLength,
      maxLength: maxLength,
      pattern: pattern,
      patternMessage: patternMessage,
      allowEmpty: allowEmpty,
    );
  }

  bool requiredBoolean(String key) {
    if (!_contains(key)) {
      _fail(key, 'Required property is missing.');
    }
    final Object? raw = _values[key];
    if (raw is! bool) {
      _fail(key, 'Must be a boolean.');
    }
    return raw;
  }

  bool? optionalBoolean(String key) {
    if (!_values.containsKey(key)) {
      return null;
    }
    final Object? raw = _values[key];
    if (raw is! bool) {
      _fail(key, 'Must be a boolean.');
    }
    return raw;
  }

  int _intValue(String key, Object? raw, {int? minimum, int? maximum}) {
    if (raw is! int) {
      _fail(key, 'Must be an integer.');
    }
    if (minimum != null && raw < minimum) {
      _fail(key, 'Must be at least $minimum.');
    }
    if (maximum != null && raw > maximum) {
      _fail(key, 'Must be at most $maximum.');
    }
    return raw;
  }

  int requiredInt(String key, {int? minimum, int? maximum}) {
    if (!_contains(key)) {
      _fail(key, 'Required property is missing.');
    }
    return _intValue(key, _values[key], minimum: minimum, maximum: maximum);
  }

  int? optionalInt(String key, {int? minimum, int? maximum}) {
    if (!_values.containsKey(key)) {
      return null;
    }
    return _intValue(key, _values[key], minimum: minimum, maximum: maximum);
  }

  /// Reads an enum value using its exact wire token.
  T requiredEnum<T>(String key, Map<String, T> wireToValue) {
    if (!_contains(key)) {
      _fail(key, 'Required property is missing.');
    }
    final Object? raw = _values[key];
    if (raw is! String) {
      _fail(key, 'Must be a string.');
    }
    final T? value = wireToValue[raw];
    if (value == null) {
      _fail(key, 'Must be one of: ${wireToValue.keys.join(', ')}.');
    }
    return value;
  }

  T? optionalEnum<T>(String key, Map<String, T> wireToValue) {
    if (!_values.containsKey(key)) {
      return null;
    }
    final Object? raw = _values[key];
    if (raw is! String) {
      _fail(key, 'Must be a string.');
    }
    final T? value = wireToValue[raw];
    if (value == null) {
      _fail(key, 'Must be one of: ${wireToValue.keys.join(', ')}.');
    }
    return value;
  }

  static final RegExp _dateTimePattern = RegExp(
    r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,9})?(?:Z|[+-]\d{2}:\d{2})$',
  );

  DateTime _dateTimeValue(String key, Object? raw) {
    if (raw is! String || !_dateTimePattern.hasMatch(raw)) {
      _fail(key, 'Must be an ISO-8601 date-time string.');
    }
    final DateTime? parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      _fail(key, 'Must be a valid date-time.');
    }
    return parsed.toUtc();
  }

  DateTime requiredDateTime(String key) {
    if (!_contains(key)) {
      _fail(key, 'Required property is missing.');
    }
    return _dateTimeValue(key, _values[key]);
  }

  DateTime? optionalDateTime(String key) {
    if (!_values.containsKey(key)) {
      return null;
    }
    return _dateTimeValue(key, _values[key]);
  }

  /// Parses a required nested object with the supplied model parser.
  T requiredObject<T>(String key, JsonModelParser<T> parse) {
    final Object? raw = requiredRaw(key);
    return parse(raw, path: _join(path, key), contractId: contractId);
  }

  /// Parses an optional nested object; absent stays null.
  T? optionalObject<T>(String key, JsonModelParser<T> parse) {
    if (!_values.containsKey(key)) {
      return null;
    }
    final Object? raw = _values[key];
    if (raw == null) {
      _fail(key, 'Must be a JSON object.');
    }
    return parse(raw, path: _join(path, key), contractId: contractId);
  }

  /// Parses a required array of objects with the supplied model parser.
  List<T> requiredList<T>(
    String key,
    JsonModelParser<T> parse, {
    int? minItems,
  }) {
    final Object? raw = requiredRaw(key);
    if (raw is! List) {
      _fail(key, 'Must be an array.');
    }
    if (minItems != null && raw.length < minItems) {
      _fail(key, 'Must contain at least $minItems items.');
    }
    return List<T>.unmodifiable(<T>[
      for (var index = 0; index < raw.length; index++)
        parse(
          raw[index],
          path: '${_join(path, key)}[$index]',
          contractId: contractId,
        ),
    ]);
  }

  /// Parses an optional array of objects; absent stays null.
  List<T>? optionalList<T>(
    String key,
    JsonModelParser<T> parse, {
    int? minItems,
  }) {
    if (!_values.containsKey(key)) {
      return null;
    }
    final Object? raw = _values[key];
    if (raw is! List) {
      _fail(key, 'Must be an array.');
    }
    if (minItems != null && raw.length < minItems) {
      _fail(key, 'Must contain at least $minItems items.');
    }
    return List<T>.unmodifiable(<T>[
      for (var index = 0; index < raw.length; index++)
        parse(
          raw[index],
          path: '${_join(path, key)}[$index]',
          contractId: contractId,
        ),
    ]);
  }

  /// Requires an array of primitive strings.
  List<String> requiredStringList(
    String key, {
    int? minItems,
    int? maxLength,
    bool allowEmpty = true,
  }) {
    final Object? raw = requiredRaw(key);
    if (raw is! List) {
      _fail(key, 'Must be an array.');
    }
    if (minItems != null && raw.length < minItems) {
      _fail(key, 'Must contain at least $minItems items.');
    }
    return List<String>.unmodifiable(<String>[
      for (var index = 0; index < raw.length; index++)
        _stringValue(
          '$key[$index]',
          raw[index],
          maxLength: maxLength,
          allowEmpty: allowEmpty,
        ),
    ]);
  }
}

/// Parses a top-level JSON object through [allowedKeys] before handing the
/// reader to a model factory.
ContractReader readContractObject(
  Object? value, {
  required String contractId,
  required String path,
  required Set<String> allowedKeys,
}) {
  return ContractReader(
    value,
    contractId: contractId,
    path: path,
    allowedKeys: allowedKeys,
  );
}

/// Wraps an item list envelope `{ "items": [...] }` used by several list
/// contracts (C-007, C-008, C-014, C-016, C-019, C-023, C-054).
List<T> readItemsEnvelope<T>(
  Object? json, {
  required String contractId,
  required String path,
  required JsonModelParser<T> parse,
}) {
  final ContractReader reader = ContractReader(
    json,
    contractId: contractId,
    path: path,
    allowedKeys: const <String>{'items'},
  );
  return reader.requiredList<T>('items', parse);
}

/// Formats a UTC timestamp for a contract request payload.
String formatContractDateTime(DateTime value) =>
    value.toUtc().toIso8601String();

/// Throws a single-issue [ContractValidationException] for a request payload
/// that cannot satisfy its contract.
Never failContract(String contractId, String path, String message) {
  throw ContractValidationException(contractId, <ContractValidationIssue>[
    ContractValidationIssue(path: path, message: message),
  ]);
}

/// Standard email shape used by schema `format: email` fields.
final RegExp contractEmailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Serializes a request JSON map after validating it is finite JSON data.
void validateRequestJson(
  Map<String, Object?> json, {
  required String contractId,
}) {
  for (final MapEntry<String, Object?> entry in json.entries) {
    final Object? value = entry.value;
    final bool valid =
        value == null ||
        value is String ||
        value is num ||
        value is bool ||
        value is List ||
        value is Map;
    if (!valid) {
      throw ContractValidationException(contractId, <ContractValidationIssue>[
        ContractValidationIssue(
          path: entry.key,
          message: 'Must be JSON-serializable.',
        ),
      ]);
    }
  }
}

/// Rejects non-empty request fields that would violate a contract constraint.
String requireNonEmptyRequestString(
  String value, {
  required String contractId,
  required String field,
  int? maxLength,
}) {
  if (value.isEmpty) {
    throw ContractValidationException(contractId, <ContractValidationIssue>[
      ContractValidationIssue(path: field, message: 'Must not be empty.'),
    ]);
  }
  if (maxLength != null && value.length > maxLength) {
    throw ContractValidationException(contractId, <ContractValidationIssue>[
      ContractValidationIssue(
        path: field,
        message: 'Must be $maxLength characters or fewer.',
      ),
    ]);
  }
  return value;
}
