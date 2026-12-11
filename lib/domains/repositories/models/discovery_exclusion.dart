/// A directory name, path, glob, or explicitly identified regular expression.
class DiscoveryExclusion {
  DiscoveryExclusion(String value)
    : _pattern = _compile(value, caseSensitive: true),
      _foldedPattern = _compile(value, caseSensitive: false);

  final RegExp _pattern;
  final RegExp _foldedPattern;

  bool matches(String path, {required bool ignoreCase}) =>
      (ignoreCase ? _foldedPattern : _pattern).hasMatch(
        path.replaceAll('\\', '/'),
      );

  static RegExp _compile(String input, {required bool caseSensitive}) {
    if (input.startsWith('regex:') || input.startsWith('^')) {
      final expression = input.startsWith('regex:')
          ? input.substring(6)
          : input;
      if (expression.isEmpty) {
        throw const FormatException('Enter a regular expression.');
      }
      final rule = expression.startsWith('^')
          ? '(?:^|/)(?:${expression.substring(1)})'
          : expression;
      return RegExp(rule, caseSensitive: caseSensitive);
    }
    final normalized = input
        .replaceAll('\\', '/')
        .replaceFirst(RegExp(r'/+$'), '');
    final absolute =
        normalized.startsWith('/') ||
        RegExp(r'^[A-Za-z]:/').hasMatch(normalized);
    final pattern = StringBuffer(absolute ? '^' : r'(?:^|/)');
    for (var index = 0; index < normalized.length; index++) {
      if (normalized.startsWith('/**', index) &&
          index + 3 == normalized.length) {
        pattern.write(r'(?:/.*)?');
        break;
      }
      if (normalized.startsWith('**/', index)) {
        pattern.write(r'(?:.*/)?');
        index += 2;
      } else if (normalized.startsWith('**', index)) {
        pattern.write('.*');
        index++;
      } else if (normalized[index] == '*') {
        pattern.write('[^/]*');
      } else if (normalized[index] == '?') {
        pattern.write('[^/]');
      } else {
        pattern.write(RegExp.escape(normalized[index]));
      }
    }
    pattern.write(absolute ? r'(?:$|/)' : r'$');
    return RegExp(pattern.toString(), caseSensitive: caseSensitive);
  }
}
