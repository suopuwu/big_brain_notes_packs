import 'dart:convert';
import 'dart:io';

import 'package:json_schema/json_schema.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../smash/build.dart';
import '../../smash/frameData.dart';

// The app's own schemas, from the app repo beside this one.
JsonSchema schema(String name) => JsonSchema.create(
  jsonDecode(
        File(
          '../big_brain_notes/docs/packs/$name.schema.json',
        ).readAsStringSync(),
      )
      as Object,
);

/// The real Smash pack against the app's pack schemas.
void main() {
  group('the schemas', () {
    test('accept the real pack', () {
      final real =
          jsonDecode(File('smash/assets/ultimateGame.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(
        schema(
          'manifest',
        ).validate(buildPack(real, (_) => true).manifest).errors,
        isEmpty,
      );
    });

    test('accept the real pack\'s content pages', () {
      final real =
          jsonDecode(File('smash/assets/ultimateGame.json').readAsStringSync())
              as Map<String, dynamic>;
      final frames =
          jsonDecode(
                File(
                  frameDataSource,
                ).readAsStringSync().replaceFirst('\uFEFF', ''),
              )
              as Map<String, dynamic>;
      final ids = {
        for (final MapEntry(:key, :value)
            in (jsonDecode(File(moveIdsFile).readAsStringSync())
                    as Map<String, dynamic>)
                .entries)
          key: (value as Map<String, dynamic>).cast<String, String>(),
      };
      final built = buildFrameData(frames, unitIdsByName(real), ids);

      expect(built.files, isNotEmpty);
      final check = schema('content');
      built.files.forEach((path, text) {
        expect(check.validate(jsonDecode(text)).errors, isEmpty, reason: path);
      });
    });
  });
}
