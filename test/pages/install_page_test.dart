import 'dart:io';

import 'package:big_brain_notes/data/packs/installLinks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final install = File('docs/install/index.html').readAsStringSync();
  final index = File('docs/index.html').readAsStringSync();
  final readme = File('README.md').readAsStringSync();

  test('the install page builds the app\'s own link form', () {
    expect(install, contains("'$installLinkScheme://$installLinkHost?link='"));
  });

  test('the install page checks the link the way the app does', () {
    expect(install, contains('2048'));
    expect(install, contains("u.protocol === 'https:'"));
    expect(install, contains('!u.username && !u.password'));
  });

  for (final (name, text) in [
    ('docs/index.html', index),
    ('README.md', readme),
  ]) {
    test('every install link in $name is one the app accepts', () {
      final hrefs =
          RegExp(r'install/\?link=(https%3A[^"\s)]+)').allMatches(text).toList();
      expect(hrefs, isNotEmpty);
      for (final m in hrefs) {
        final link = Uri.decodeComponent(m.group(1)!);
        final wrapped = Uri(
          scheme: installLinkScheme,
          host: installLinkHost,
          queryParameters: {'link': link},
        );
        final read = readInstallLink(wrapped);
        expect(read, isA<InstallLinkOk>(), reason: link);
      }
    });
  }

  test('the pages load no external script', () {
    expect(install, isNot(contains('<script src=')));
    expect(index, isNot(contains('<script src=')));
  });

  test('Pages serves the files as they are', () {
    expect(File('docs/.nojekyll').existsSync(), isTrue);
  });
}
