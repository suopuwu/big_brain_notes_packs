import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../smash/smallSmashFixture.dart';

/// The app keeps a frozen copy of the small Smash bundle for its update test
/// (`test/fixtures/smallSmashUpdate/` in big_brain_notes). This keeps the
/// copy in step with what the tool writes now. The app's folder can be
/// elsewhere with BBN_APP_DIR.
void main() {
  test("the tool's output matches the app's frozen small bundle", () async {
    final app = Platform.environment['BBN_APP_DIR'] ?? '../big_brain_notes';
    final frozen = Directory('$app/test/fixtures/smallSmashUpdate');
    final fresh = await Directory.systemTemp.createTemp('bbn_fixture_');
    addTearDown(() => fresh.delete(recursive: true));
    await writeFixture(fresh);

    // Image bytes are ignored: they're only a tiny PNG or a stand-in.
    List<String> jsonFiles(Directory d) =>
        d
            .listSync(recursive: true)
            .whereType<File>()
            .map((f) => p.relative(f.path, from: d.path))
            .where((n) => n.endsWith('.json'))
            .toList()
          ..sort();
    List<String> allFiles(Directory d) =>
        d
            .listSync(recursive: true)
            .whereType<File>()
            .map((f) => p.relative(f.path, from: d.path))
            .toList()
          ..sort();

    const regenerate =
        "The tool's output changed; regenerate the app's fixture with "
        '`dart run smash/smallSmashFixture.dart '
        '../big_brain_notes/test/fixtures/smallSmashUpdate` and check its '
        'update test.';
    expect(allFiles(frozen), allFiles(fresh), reason: regenerate);
    for (final name in jsonFiles(fresh)) {
      expect(
        jsonDecode(File(p.join(frozen.path, name)).readAsStringSync()),
        jsonDecode(File(p.join(fresh.path, name)).readAsStringSync()),
        reason: '$name: $regenerate',
      );
    }
  });
}
