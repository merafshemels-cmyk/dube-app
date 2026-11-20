import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards against hard-coded production secrets sneaking into source files.
///
/// Fails if any source file contains a literal service-role secret key,
/// a service-role JWT, or a Telegram bot token. Publishable keys are public
/// by design and deliberately not matched. `.env` is excluded because it is
/// git-ignored and is the intended place for real credentials.
void main() {
  final repoRoot = Directory.current;

  final secretPatterns = <Pattern>[
    RegExp('sb_${'secret_'}'),
    RegExp('eyJhbGci${'Oi'}'),
    RegExp(r'\d{8,12}:[A-Za-z0-9_-]{30,}'),
  ];

  test('no production secrets are hard-coded in source', () async {
    final leaked = <String>[];
    final prefix = '${repoRoot.path}${Platform.pathSeparator}';

    Future<void> considerFile(File file) async {
      final relative = file.uri.toFilePath().replaceFirst(prefix, '');
      final segments = relative.split(Platform.pathSeparator);
      if (segments.any((s) => s == 'build' || s == 'node_modules' || s == 'migrate_working_dir')) {
        return;
      }
      if (relative == '.env' || relative.startsWith('.env.')) {
        return;
      }
      final ext = relative.split('.').last.toLowerCase();
      if (!['dart', 'js', 'ts', 'yaml', 'yml', 'json', 'html', 'md'].contains(ext)) {
        return;
      }
      final contents = await file.readAsString();
      for (final pattern in secretPatterns) {
        final match = pattern.allMatches(contents);
        if (match.isNotEmpty) {
          leaked.add('$relative matches ${pattern.runtimeType == RegExp ? pattern.toString() : pattern}');
        }
      }
    }

    Future<void> walk(Directory dir) async {
      final List<FileSystemEntity> children;
      try {
        children = await dir.list(followLinks: false).toList();
      } on PathNotFoundException {
        return;
      }
      for (final entity in children) {
        if (entity is Directory) {
          final name = entity.path.split(Platform.pathSeparator).last;
          if (name.startsWith('.') ||
              name == 'build' ||
              name == 'node_modules' ||
              name == 'migrate_working_dir') {
            continue;
          }
          await walk(entity);
        } else if (entity is File) {
          await considerFile(entity);
        }
      }
    }

    await walk(repoRoot);

    expect(leaked, isEmpty, reason: 'Hard-coded secrets found:\n${leaked.join('\n')}');
  });
}
