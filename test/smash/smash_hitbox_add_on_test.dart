import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:big_brain_notes/data/model/ModuleManifest.dart';
import 'package:big_brain_notes/data/model/PackManifest.dart';

import '../../smash/hitboxAddOn.dart';

void main() {
  String page(List<(String, String)> groups) => jsonEncode({
    'blocks': [
      {'type': 'text', 'text': 'Hi'},
      for (final (id, title) in groups)
        {'type': 'group', 'id': id, 'title': title, 'blocks': <Object?>[]},
    ],
  });

  // An index with one entry per file, the move taken from the name the way
  // the old rule did, unless [moves] says otherwise.
  String moveOf(String file) {
    final stem = file.replaceAll('.webp', '');
    return stem.startsWith('f-smash-') ? 'f-smash' : stem;
  }

  String index(
    List<String> files, {
    Map<String, String> moves = const {},
    Map<String, String> labels = const {},
  }) => jsonEncode([
    for (final f in files)
      {
        'move': moves[f] ?? moveOf(f),
        'file': f,
        'label': labels[f],
        'site': 'Some move',
      },
  ]);

  HitboxModule build(
    Map<String, List<String>> files,
    Map<String, String> pages, {
    Map<String, String>? indexes,
    String? Function(String, String)? bad,
  }) => buildHitboxModule(
    files: files,
    pages: pages,
    indexes: indexes ?? {for (final e in files.entries) e.key: index(e.value)},
    game: 'smash-ultimate',
    requires: 'frame-data',
    requiredVersion: '1.6.0',
    category: 'characters',
    page: 'frame-data',
    sourceOf: (unit, file) => 'src/$unit/$file',
    imageProblem: bad,
  );

  List<Object?> pagesOf(HitboxModule module) =>
      (module.manifest['extends']! as Map)['content']! as List<Object?>;

  final marioPage = page([('f-smash', 'Forward Smash'), ('jab-1', 'Jab 1')]);

  // Its ID is the add-on's it was, so its blocks keep the `+suop.hitboxes/`
  // prefix, and it requires the module whose pages it adds into.
  test('the manifest names the module, its game, what it requires, and its '
      'pages', () {
    final add = build(
      {
        'mario': ['f-smash.webp'],
      },
      {'mario': marioPage},
    );
    expect(add.manifest, {
      'formatVersion': 3,
      'id': 'suop.hitboxes',
      'game': 'smash-ultimate',
      'name': 'Hitbox animations',
      'version': hitboxModuleVersion,
      'credits': hitboxModuleCredits,
      'requires': [
        {'module': 'frame-data', 'minVersion': '1.6.0'},
      ],
      'extends': {
        'content': [
          {
            'category': 'characters',
            'unit': 'mario',
            'page': 'frame-data',
            'file': 'content/mario.json',
          },
        ],
      },
    });
    expect(
      ModuleManifest.fromJson(add.manifest).blockPrefix,
      '+suop.hitboxes/',
    );
  });

  test('its version is above the add-on\'s last, 1.0.2, so it replaces it', () {
    expect(
      PackVersion.tryParse(
        hitboxModuleVersion,
      )!.compareTo(PackVersion.tryParse('1.0.2')!),
      greaterThan(0),
    );
  });

  test('images go into the group with their move ID, with alt text', () {
    final add = build(
      {
        'mario': ['f-smash.webp'],
      },
      {'mario': marioPage},
    );
    final into =
        (jsonDecode(add.contents['content/mario.json']!) as Map)['into'];
    expect(into, {
      'f-smash': [
        {
          'type': 'image',
          'id': 'f-smash',
          'src': 'images/mario/f-smash.webp',
          'alt': 'Forward Smash hitboxes',
        },
      ],
    });
    expect(add.images, {'images/mario/f-smash.webp': 'src/mario/f-smash.webp'});
  });

  test('several images keep the index order under one group', () {
    final add = build(
      {
        'mario': ['f-smash-10.webp', 'f-smash-2.webp', 'f-smash-1.webp'],
      },
      {'mario': marioPage},
      indexes: {
        'mario': index(['f-smash-1.webp', 'f-smash-2.webp', 'f-smash-10.webp']),
      },
    );
    final into =
        (jsonDecode(add.contents['content/mario.json']!) as Map)['into'] as Map;
    expect(
      [for (final b in into['f-smash'] as List) (b as Map)['id']],
      ['f-smash-1', 'f-smash-2', 'f-smash-10'],
    );
  });

  test('an ID that is itself numbered is matched whole', () {
    final add = build(
      {
        'mario': ['jab-1.webp'],
      },
      {'mario': marioPage},
    );
    expect(add.problems, isEmpty);
    expect(add.images.keys, ['images/mario/jab-1.webp']);
  });

  test('a fighter without a page is skipped and reported', () {
    final add = build(
      {
        'mario': ['f-smash.webp'],
        'fox': ['jab-1.webp'],
      },
      {'mario': marioPage},
    );
    expect(pagesOf(add), hasLength(1));
    expect(add.problems.single, contains('fox: no frame-data page'));
  });

  test('a file missing from the index is left out and reported', () {
    final add = build(
      {
        'mario': ['f-smash.webp', 'mystery.webp'],
      },
      {'mario': marioPage},
      indexes: {
        'mario': index(['f-smash.webp']),
      },
    );
    expect(add.images.keys, ['images/mario/f-smash.webp']);
    expect(add.problems.single, contains('mario/mystery.webp'));
    expect(add.problems.single, contains('not in index.json'));
  });

  test('an over-limit image is dropped and reported', () {
    final add = build(
      {
        'mario': ['f-smash.webp', 'jab-1.webp'],
      },
      {'mario': marioPage},
      bad: (unit, file) => file == 'jab-1.webp' ? 'too big' : null,
    );
    expect(add.images.keys, ['images/mario/f-smash.webp']);
    expect(add.problems.single, contains('mario/jab-1.webp: too big'));
  });

  test('a fighter whose images are all dropped has no page entry', () {
    final add = build(
      {
        'mario': ['jab-1.webp'],
      },
      {'mario': marioPage},
      bad: (_, _) => 'bad',
    );
    expect(pagesOf(add), isEmpty);
    expect(add.contents, isEmpty);
  });

  test('the index decides the move, even when the names are ambiguous', () {
    // f-tilt-2.webp is the second image of f-tilt, and f-tilt-2-1.webp the
    // first of the move f-tilt-2. The name rule would put f-tilt-2.webp under
    // the move f-tilt-2.
    final ambiguous = page([
      ('f-tilt', 'Forward Tilt'),
      ('f-tilt-2', 'Tilt 2'),
    ]);
    final files = ['f-tilt-1.webp', 'f-tilt-2.webp', 'f-tilt-2-1.webp'];
    final add = build(
      {'bayonetta': files},
      {'bayonetta': ambiguous},
      indexes: {
        'bayonetta': index(
          files,
          moves: {
            'f-tilt-1.webp': 'f-tilt',
            'f-tilt-2.webp': 'f-tilt',
            'f-tilt-2-1.webp': 'f-tilt-2',
          },
        ),
      },
    );
    final into =
        (jsonDecode(add.contents['content/bayonetta.json']!) as Map)['into']
            as Map;
    List<Object?> ids(String move) => [
      for (final b in into[move] as List) (b as Map)['id'],
    ];
    expect(ids('f-tilt'), ['f-tilt-1', 'f-tilt-2']);
    expect(ids('f-tilt-2'), ['f-tilt-2-1']);
    expect(add.problems, isEmpty);
  });

  test('labels become captions, and no label means none', () {
    final add = build(
      {
        'mario': ['f-smash-1.webp', 'f-smash-2.webp'],
      },
      {'mario': marioPage},
      indexes: {
        'mario': index(
          ['f-smash-1.webp', 'f-smash-2.webp'],
          moves: {'f-smash-1.webp': 'f-smash', 'f-smash-2.webp': 'f-smash'},
          labels: {'f-smash-2.webp': 'Early'},
        ),
      },
    );
    final blocks =
        ((jsonDecode(add.contents['content/mario.json']!) as Map)['into']
                as Map)['f-smash']
            as List;
    expect((blocks[0] as Map).containsKey('caption'), isFalse);
    expect((blocks[1] as Map)['caption'], 'Early');
  });

  test('an index entry for a move the page lacks is left out', () {
    final add = build(
      {
        'mario': ['f-smash.webp', 'ghost.webp'],
      },
      {'mario': marioPage},
      indexes: {
        'mario': index(['f-smash.webp', 'ghost.webp']),
      },
    );
    expect(add.images.keys, ['images/mario/f-smash.webp']);
    expect(
      add.problems.single,
      contains('no move on the page has the ID ghost'),
    );
  });

  test('a unit with no index is skipped and reported', () {
    final add = build(
      {
        'mario': ['f-smash.webp'],
      },
      {'mario': marioPage},
      indexes: {},
    );
    expect(pagesOf(add), isEmpty);
    expect(add.problems.single, contains('mario: no index.json'));
  });
}
