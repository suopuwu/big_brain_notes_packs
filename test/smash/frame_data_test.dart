import 'dart:convert';
import 'dart:io';

import 'package:big_brain_notes/data/content/ContentPage.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../smash/build.dart';
import '../../smash/frameData.dart';

/// Turning the old frame data into content pages. See "Frame data" in
/// `docs/specs/parity.md`.
void main() {
  String? idOf(String name) => switch (name) {
    'joker' => 'joker',
    'mario' => 'mario',
    _ => null,
  };

  Map<String, dynamic> move(
    String name, [
    Map<String, Object?> more = const {},
  ]) => {'name': name, 'Startup': '5', ...more};

  ContentPage pageOf(FrameDataResult result, String unit) => parseContent(
    result.files[result.pages[unit]!]!,
    strict: true,
    imageExists: (_) => false,
  );

  test('one collapsed, coloured group per move, with its fields in order', () {
    final result = buildFrameData(
      {
        'mario': [
          move('Jab 1', {'Total Frames': '24', 'Additional Notes': 'Fast.'}),
          move('F-Air'),
        ],
      },
      idOf,
      {
        'mario': {'Jab 1': 'jab-1', 'F-Air': 'f-air'},
      },
    );

    expect(result.errors, isEmpty);
    final page = pageOf(result, 'mario');
    expect(page.blocks.first, isA<TextBlock>());
    final jab = page.blocks[1] as GroupBlock;
    expect(jab.id, 'jab-1');
    expect(jab.collapsed, isTrue);
    expect(jab.color, '#880e4f');
    final fields = (jab.blocks.single as FieldsBlock).items;
    expect(fields.map((f) => f.name), [
      'Startup',
      'Total Frames',
      'Additional Notes',
    ]);
    expect((page.blocks[2] as GroupBlock).color, '#01579b');
  });

  test('colours follow the old rules, with later ones winning', () {
    expect(colourOf('Forward Throw'), '#004d40');
    expect(colourOf('Up-Tilt'), '#4a148c');
    expect(colourOf('Grab'), '#bf360c');
    expect(colourOf('Spot Dodge'), '#212121');
    expect(colourOf('Neutral Special'), defaultMoveColour);
  });

  test('a move the map lacks stops the build, unless updating it', () {
    final frames = {
      'mario': [move('Jab 1'), move('Jab 1'), move('Up B')],
    };

    final strict = buildFrameData(frames, idOf, {});
    expect(strict.errors, hasLength(3));

    final updated = buildFrameData(frames, idOf, {}, update: true);
    expect(updated.errors, isEmpty);
    expect(updated.moveIds['mario'], {
      'Jab 1': 'jab-1',
      'Jab 1#2': 'jab-1-2',
      'Up B': 'up-b',
    });
  });

  test('IDs come from the map, never from position', () {
    final ids = {
      'mario': {'Jab 1': 'jab-1', 'F-Air': 'f-air'},
    };
    final one = buildFrameData(
      {
        'mario': [move('Jab 1'), move('F-Air')],
      },
      idOf,
      ids,
    );
    final two = buildFrameData(
      {
        'mario': [move('F-Air'), move('Jab 1')],
      },
      idOf,
      ids,
    );

    String idsOf(FrameDataResult r) => [
      for (final b in pageOf(r, 'mario').blocks.whereType<GroupBlock>()) b.id,
    ].join(',');
    expect(idsOf(one), 'jab-1,f-air');
    expect(idsOf(two), 'f-air,jab-1');
  });

  test('a row with no name shows at the top of the page, and is reported', () {
    final result = buildFrameData(
      {
        'mario': [
          move('Jab 1'),
          {'Additional Notes': 'Armour on frame 1-44'},
        ],
      },
      idOf,
      {
        'mario': {'Jab 1': 'jab-1'},
      },
    );

    expect(result.problems.single, contains('shows at the top'));
    final page = pageOf(result, 'mario');
    expect(
      page.blocks.whereType<TextBlock>().map((b) => b.text),
      contains('**Additional Notes:** Armour on frame 1-44'),
    );
    expect(page.blocks.whereType<GroupBlock>(), hasLength(1));
  });

  test('a first row of column names renames the columns, and a long note '
      'column shows once', () {
    final note = 'Note: ${'about both of them ' * 6}';
    final result = buildFrameData(
      {
        'mario': [
          {
            'undefined': '<-Which hitbox?',
            note: 'Additional Notes',
            'Player | AI': 'Shieldstun',
          },
          {
            'name': 'Jab 1',
            'undefined': '3',
            note: 'Fast.',
            'Player | AI': '9 | 7',
          },
          {'name': 'Jab 2', note: 'Slower.'},
        ],
      },
      idOf,
      {
        'mario': {'Jab 1': 'jab-1', 'Jab 2': 'jab-2'},
      },
    );

    expect(result.problems, isEmpty);
    final page = pageOf(result, 'mario');
    expect(
      page.blocks.whereType<TextBlock>().where(
        (b) => b.text.startsWith('Note:'),
      ),
      hasLength(1),
    );
    final jab = page.blocks.whereType<GroupBlock>().first;
    expect((jab.blocks.single as FieldsBlock).items.map((i) => i.name), [
      '<-Which hitbox?',
      'Additional Notes',
      'Shieldstun',
    ]);
  });

  test('column names: "undefined" is Other, and a header joins the name', () {
    final result = buildFrameData(
      {
        'mario': [
          move('Jab 1', {
            'undefined': '1',
            'Base Damage\r\nR/Y/B': '2',
            'Advantage \r\n(One Wing difference)': '-3',
          }),
        ],
      },
      idOf,
      {
        'mario': {'Jab 1': 'jab-1'},
      },
    );

    final fields =
        ((pageOf(result, 'mario').blocks[1] as GroupBlock).blocks.single
                as FieldsBlock)
            .items;
    expect(fields.map((f) => f.name), [
      'Startup',
      'Other',
      'Base Damage (R/Y/B)',
      'Advantage (One Wing difference)',
    ]);
  });

  test('values and titles have their whitespace tidied', () {
    final result = buildFrameData(
      {
        'mario': [
          {'name': ' Jab\r\n(followup) ', 'Startup': ' 5\r\n/7 '},
        ],
      },
      idOf,
      {
        'mario': {'Jab\r\n(followup)': 'jab'},
      },
    );

    final group = pageOf(result, 'mario').blocks[1] as GroupBlock;
    expect(group.title, 'Jab (followup)');
    expect(
      ((group.blocks.single as FieldsBlock).items.single.value as TextValue)
          .text,
      '5 /7',
    );
  });

  test('a value that doesn\'t fit its variants is reported and shown as '
      'written', () {
    final result = buildFrameData(
      {
        'joker': [
          move('F-Tilt', {'Base Damage\r\nNormal | Arsene': '1 | 2 | 3'}),
        ],
      },
      idOf,
      {
        'joker': {'F-Tilt': 'f-tilt'},
      },
    );

    expect(result.problems.single, contains('doesn\'t split'));
  });

  test('the pack gets a Frame Data page, and each fighter its file', () {
    final pack = buildPack(
      {
        'categories': {
          'Characters': {
            'Inkling': {
              'number': '64',
              'weight': 98,
              'run speed': 1.76,
              'fall speed': 1.5,
              'air speed': 1.208,
              'initial dash': 1.936,
            },
          },
        },
      },
      (_) => true,
      ids: const {'64': 'inkling'},
      framePages: const {'inkling': 'content/inkling-frames.json'},
    );

    final category =
        (pack.manifest['categories']! as List).first as Map<String, Object?>;
    expect((category['pages']! as List).last, {
      'id': 'frame-data',
      'name': 'Frame Data',
      'type': 'content',
    });
    final unit = (category['units']! as List).single as Map<String, Object?>;
    expect(unit['pages'], {'frame-data': 'content/inkling-frames.json'});
    expect(pack.manifest['credits'], contains('Frame data'));
  });

  test('a listed fighter\'s values split into variants, others as written', () {
    final result = buildFrameData(
      {
        'joker': [
          move('F-Tilt', {
            'Base Damage\r\nNormal | Arsene': '3.0 | 5.0',
            'Pummel\r\nNormal | Arsene': '1.3',
          }),
        ],
      },
      idOf,
      {
        'joker': {'F-Tilt': 'f-tilt'},
      },
    );

    final page = pageOf(result, 'joker');
    expect(page.variants.keys, ['variant']);
    final fields =
        ((page.blocks[2] as GroupBlock).blocks.single as FieldsBlock).items;
    final damage = fields.firstWhere((f) => f.name == 'Base Damage').value;
    expect((damage as VariantValue).values.length, 2);
    expect(
      fields.firstWhere((f) => f.name.startsWith('Pummel')).value,
      isA<TextValue>(),
    );
    expect(result.problems, isEmpty);
  });

  test('a note written as a column name shows once at the top, and its '
      'values in each move', () {
    final result = buildFrameData(
      {
        'mario': [
          move('Jab 1', {'Note: ${'long ' * 20}': 'more'}),
        ],
      },
      idOf,
      {
        'mario': {'Jab 1': 'jab-1'},
      },
    );

    final page = pageOf(result, 'mario');
    expect((page.blocks[1] as TextBlock).text, startsWith('Note: long'));
    final group = page.blocks.whereType<GroupBlock>().single;
    expect((group.blocks.last as TextBlock).text, 'more');
  });

  group('the real data', () {
    final bytes = File(frameDataSource).readAsBytesSync();

    test('is the file its hash says, so a change is noticed', () {
      expect(sha256.convert(bytes).toString(), frameDataSha256);
    });

    test('every fighter is a unit, and every move has an ID', () {
      final source =
          jsonDecode(File('smash/assets/ultimateGame.json').readAsStringSync())
              as Map<String, dynamic>;
      final frames =
          jsonDecode(utf8.decode(bytes).replaceFirst('﻿', ''))
              as Map<String, dynamic>;
      final ids = {
        for (final MapEntry(:key, :value)
            in (jsonDecode(File(moveIdsFile).readAsStringSync())
                    as Map<String, dynamic>)
                .entries)
          key: (value as Map<String, dynamic>).cast<String, String>(),
      };

      final result = buildFrameData(frames, unitIdsByName(source), ids);

      expect(result.errors, isEmpty);
      expect(result.pages, hasLength(89));
      for (final text in result.files.values) {
        parseContent(text, strict: true, imageExists: (_) => false);
      }
    });
  });
}
