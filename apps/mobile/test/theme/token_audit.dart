import 'dart:io';

/// One raw-token pattern the audit rejects outside `lib/theme/`.
class TokenAuditRule {
  TokenAuditRule(this.category, String pattern)
    : pattern = RegExp(pattern, multiLine: true);

  final String category;
  final RegExp pattern;
}

/// One raw-token occurrence reported by the audit.
class TokenViolation {
  const TokenViolation({
    required this.file,
    required this.line,
    required this.category,
    required this.snippet,
  });

  final String file;
  final int line;
  final String category;
  final String snippet;

  @override
  String toString() => '$file:$line [$category] $snippet';
}

/// Raw colour, type, spacing, radius, elevation, and motion literals.
///
/// Token-based expressions such as `context.spacing.space4` are allowed.
final List<TokenAuditRule> tokenAuditRules = <TokenAuditRule>[
  // Colour literals.
  TokenAuditRule('color', r'\bColors\.[A-Za-z_]\w*'),
  TokenAuditRule('color', r'\bColor\s*\('),
  TokenAuditRule('color', r'\bColor\.from(?:ARGB|RGBO|ARGB32)?\s*\('),
  TokenAuditRule('color', r'\b0x[0-9A-Fa-f]{6,8}\b'),

  // Type literals.
  TokenAuditRule('type', r'\bTextStyle\s*\('),
  TokenAuditRule('type', r'\bfontSize\s*:\s*\d'),

  // Spacing literals.
  TokenAuditRule(
    'spacing',
    r'\bEdgeInsets(?:Directional)?\.(?:all|only|symmetric|fromLTRB|fromSTEB)\s*\([^)]*\b\d',
  ),
  TokenAuditRule('spacing', r'\bSizedBox\s*\([^)]*\b(?:width|height)\s*:\s*\d'),
  TokenAuditRule(
    'spacing',
    r'\bSizedBox\.square\s*\([^)]*\bdimension\s*:\s*\d',
  ),
  TokenAuditRule(
    'spacing',
    r'\b(?:mainAxisSpacing|crossAxisSpacing|runSpacing|spacing)\s*:\s*\d',
  ),

  // Radius literals.
  TokenAuditRule(
    'radius',
    r'\b(?:BorderRadius|Radius)(?:\.(?:circular|only|vertical|horizontal|elliptical|all))?\s*\([^)]*\b\d',
  ),

  // Elevation literals.
  TokenAuditRule('elevation', r'\belevation\s*:\s*\d'),
  TokenAuditRule('elevation', r'\b(?:BoxShadow|Shadow)\s*\('),

  // Motion literals.
  TokenAuditRule('motion', r'\bDuration\s*\('),
  TokenAuditRule('motion', r'\bCurves\.'),
  TokenAuditRule('motion', r'\bCubic\s*\('),
];

/// Audits one Dart source string, ignoring comments and string contents.
List<TokenViolation> auditDartSource(
  String source, {
  String file = '<source>',
}) {
  final code = _stripCommentsAndStrings(source);
  final originalLines = source.split('\n');
  final violations = <TokenViolation>[];
  for (final rule in tokenAuditRules) {
    for (final match in rule.pattern.allMatches(code)) {
      final line = _lineNumberAt(code, match.start);
      final snippet = line <= originalLines.length
          ? originalLines[line - 1].trim()
          : '';
      violations.add(
        TokenViolation(
          file: file,
          line: line,
          category: rule.category,
          snippet: snippet,
        ),
      );
    }
  }
  return violations;
}

/// Audits every Dart file under `<mobileRoot>/lib` except `lib/theme/`.
List<TokenViolation> auditMobileSources(Directory mobileRoot) {
  final libDir = Directory('${mobileRoot.path}${Platform.pathSeparator}lib');
  if (!libDir.existsSync()) {
    throw StateError('Mobile lib directory not found: ${libDir.path}');
  }
  final files =
      libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .where((file) {
            final normalized = file.path.replaceAll('\\', '/');
            return !normalized.contains('/lib/theme/');
          })
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  return <TokenViolation>[
    for (final file in files)
      ...auditDartSource(file.readAsStringSync(), file: file.path),
  ];
}

int _lineNumberAt(String source, int offset) {
  var line = 1;
  for (var index = 0; index < offset; index++) {
    if (source.codeUnitAt(index) == 0x0A) {
      line++;
    }
  }
  return line;
}

String _stripCommentsAndStrings(String source) {
  final out = StringBuffer();
  var index = 0;
  while (index < source.length) {
    final char = source.codeUnitAt(index);
    final next = index + 1 < source.length ? source[index + 1] : '';
    if (char == 0x2F && next == '/') {
      while (index < source.length && source[index] != '\n') {
        out.write(' ');
        index++;
      }
      continue;
    }
    if (char == 0x2F && next == '*') {
      out.write('  ');
      index += 2;
      while (index < source.length) {
        if (source[index] == '*' &&
            index + 1 < source.length &&
            source[index + 1] == '/') {
          out.write('  ');
          index += 2;
          break;
        }
        out.write(source[index] == '\n' ? '\n' : ' ');
        index++;
      }
      continue;
    }
    if ((char == 0x72 || char == 0x52) &&
        index + 1 < source.length &&
        (source[index + 1] == "'" || source[index + 1] == '"')) {
      out.write(' ');
      index++;
      index = _blankString(source, index, out, raw: true);
      continue;
    }
    if (char == 0x27 || char == 0x22) {
      index = _blankString(source, index, out, raw: false);
      continue;
    }
    out.write(source[index]);
    index++;
  }
  return out.toString();
}

int _blankString(
  String source,
  int start,
  StringBuffer out, {
  required bool raw,
}) {
  final quote = source[start];
  final triple =
      start + 2 < source.length &&
      source[start + 1] == quote &&
      source[start + 2] == quote;
  final delimiterLength = triple ? 3 : 1;
  for (var index = 0; index < delimiterLength; index++) {
    out.write(' ');
  }
  var index = start + delimiterLength;
  while (index < source.length) {
    final char = source[index];
    if (!raw && char == r'\' && index + 1 < source.length) {
      out.write(' ');
      out.write(source[index + 1] == '\n' ? '\n' : ' ');
      index += 2;
      continue;
    }
    if (char == quote) {
      if (!triple) {
        out.write(' ');
        return index + 1;
      }
      if (index + 2 < source.length &&
          source[index + 1] == quote &&
          source[index + 2] == quote) {
        out.write('   ');
        return index + 3;
      }
    }
    out.write(char == '\n' ? '\n' : ' ');
    index++;
  }
  return index;
}
