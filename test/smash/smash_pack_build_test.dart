import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:big_brain_notes/data/legacyImport/legacyExport.dart';
import 'package:big_brain_notes/data/model/BundleManifest.dart';
import 'package:big_brain_notes/data/model/ModuleManifest.dart';
import 'package:big_brain_notes/data/model/addresses.dart';
import 'package:big_brain_notes/data/packs/moduleBundle.dart';
import 'package:big_brain_notes/data/model/PackManifest.dart';
import 'package:big_brain_notes/data/model/ResolvedGame.dart';
import 'package:big_brain_notes/data/model/resolveGame.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../big_brain_notes/tool/pack.dart';
import '../../smash/build.dart';
import '../../smash/hitboxAddOn.dart';
import '../../smash/unitIds.dart';
import '../../smash/smallSmashFixture.dart' show SmallSmash;
import '../../../big_brain_notes/test/model/resolve_game_test.dart'
    show describe;
import 'real_pack_schema_test.dart' show schema;

void main() {
  Map<String, dynamic> fighter({String number = '64'}) => {
    'number': number,
    'weight': 98,
    'run speed': 1.76,
    'fall speed': 1.5,
    'air speed': 1.208,
    'initial dash': 1.936,
    'theme': '#ff4026',
  };

  Map<String, dynamic> source(Map<String, dynamic> fighters) => {
    'categories': {'Characters': fighters},
  };

  const ids = {'64': 'inkling', '82': 'min-min'};

  group('stat IDs', () {
    const expected = {'run speed': 'run-speed', 'initial dash': 'initial-dash'};
    expected.forEach((name, id) {
      test('$name becomes $id', () => expect(idOf(name), id));
    });
  });

  group('pinned unit IDs', () {
    final real =
        jsonDecode(File('smash/assets/ultimateGame.json').readAsStringSync())
            as Map<String, dynamic>;
    final fighters =
        (real['categories'] as Map<String, dynamic>)['Characters']
            as Map<String, dynamic>;
    final numbers =
        fighters.values
            .map((f) => (f as Map<String, dynamic>)['number'].toString())
            .toSet();

    test('every fighter in the data has one', () {
      expect(unitIds.keys, containsAll(numbers));
    });

    test('no entry is left without a fighter', () {
      expect(numbers, containsAll(unitIds.keys));
    });

    // The snapshot only grows. When a new fighter's pack ships, add its ID.
    // Never edit or remove one, because notes are keyed by it.
    test('no released ID has changed or gone', () {
      final released =
          jsonDecode(
                File(
                  'test/smash/smash_released_unit_ids.json',
                ).readAsStringSync(),
              )
              as Map<String, dynamic>;

      released.forEach((number, id) {
        expect(unitIds[number], id, reason: 'fighter number $number');
      });
    });

    test('no two fighters share one', () {
      expect(unitIds.values.toSet(), hasLength(unitIds.length));
    });

    test('offers the boards and matchups, and stages for set history', () {
      final manifest = buildPack(real, (_) => true).manifest;

      final tools = {
        for (final tool in manifest['tools']! as List<Object?>)
          (tool! as Map)['id']: tool as Map,
      };
      expect(tools['tier-list']!['type'], 'board');
      expect(tools['stage-lists']!['multiple'], isTrue);
      expect(tools['stage-lists']!['strike'], isTrue);
      expect(tools['matchups']!['category'], 'characters');
      final categories = manifest['categories']! as List<Object?>;
      final stages =
          categories.firstWhere((c) => (c! as Map)['id'] == 'stages')! as Map;
      expect(stages['units'] as List, isNotEmpty);
      final players =
          categories.firstWhere((c) => (c! as Map)['id'] == 'players')! as Map;
      final history = (players['pages'] as List).firstWhere(
        (p) => (p as Map)['type'] == 'matchHistory',
      );
      expect((history as Map)['stageCategory'], 'stages');
    });

    test('starts the Players category with the owner as a player, and a '
        'welcome note', () {
      final welcome = File(welcomeFile).readAsStringSync();
      final result = buildPack(real, (_) => true, welcomeText: welcome);

      expect(result.errors, isEmpty);
      final manifest = PackManifest.parse(jsonEncode(result.manifest));
      final starter = manifest.category('players')!.starterUnits.single;
      expect(starter.name, 'Suop');
      expect(starter.color, '#54ab7f');
      expect(starter.fields['mains'], ['inkling', 'lucina']);
      // Min Min's image, which the pack already has, so no file is added.
      expect(starter.imageUnit, 'characters/min-min');
      expect(starter.imageFile, isNull);
      expect(result.images.keys, isNot(contains(contains('suop'))));
      final note = starter.notes['notes']!.single;
      expect(note.title, 'Welcome & Manual');
      expect(note.text, welcome);
      expect(
        note.text,
        contains('The full guide is in Settings → How it works.'),
      );
      expect(
        note.text.trimRight(),
        endsWith(
          'If this app helps anyone not go 0 - 2 at their locals, '
          'I\'ll consider it a success.',
        ),
      );
    });

    test('without the welcome text there is no starter', () {
      final manifest = PackManifest.parse(
        jsonEncode(buildPack(real, (_) => true).manifest),
      );

      expect(manifest.category('players')!.starterUnits, isEmpty);
    });

    test('the real data builds a valid pack with them', () {
      final result = buildPack(real, (_) => true);

      expect(result.errors, isEmpty);
      final manifest = PackManifest.parse(jsonEncode(result.manifest));
      expect(manifest.categories.first.units, hasLength(unitIds.length));
    });

    test('a fighter keeps its ID when its name is corrected', () {
      final before = buildPack(
        source({'Inkling': fighter(), 'Min Min': fighter(number: '82')}),
        (_) => true,
        ids: ids,
      );
      final after = buildPack(
        source({'Inkling': fighter(), 'Min-Min': fighter(number: '82')}),
        (_) => true,
        ids: ids,
      );

      String lastId(BuildResult r) =>
          PackManifest.parse(
            jsonEncode(r.manifest),
          ).categories.first.units.last.id;
      expect(lastId(after), lastId(before));
    });

    test('a fighter without one is an error, and is left out', () {
      final result = buildPack(
        source({'Inkling': fighter(), 'Newcomer': fighter(number: '99')}),
        (_) => true,
        ids: ids,
      );

      expect(result.errors, ['Newcomer: number 99 has no ID in unitIds.dart']);
      final units = result.manifest['categories']! as List<Object?>;
      expect(
        ((units.first! as Map<String, Object?>)['units']! as List<Object?>),
        hasLength(1),
      );
    });
  });

  group('image names', () {
    const expected = {
      'R.O.B.': 'r o b',
      'Bowser Jr.': 'bowser jr',
      'Mr. Game & Watch': 'mr game & watch',
    };
    expected.forEach((name, file) {
      test('$name uses "$file"', () => expect(imageNameOf(name), file));
    });
  });

  test('the output is a valid manifest', () {
    final result = buildPack(
      source({'Inkling': fighter(), 'Min Min': fighter(number: '82')}),
      (_) => true,
      ids: ids,
    );

    final manifest = PackManifest.parse(jsonEncode(result.manifest));

    expect(manifest.id, 'smash-ultimate');
    final units = manifest.categories.first.units;
    expect(units.map((u) => u.id), ['inkling', 'min-min']);
    expect(units.last.badge, '82');
    expect(units.last.stats['run-speed'], 1.76);
    expect(units.last.image, 'images/min-min.webp');
    expect(manifest.previewUnit, 'characters/min-min');
    expect(manifest.sampleUnit?.unit.name, 'Min Min');
  });

  test('a fighter without fetched art keeps the old portrait', () {
    final result = buildPack(
      source({'Inkling': fighter()}),
      (path) => !path.contains(artOutput),
      ids: ids,
    );

    final manifest = PackManifest.parse(jsonEncode(result.manifest));

    expect(manifest.categories.first.units.first.image, 'images/inkling.png');
    expect(
      result.problems,
      contains('Inkling: no fetched art, using the old portrait'),
    );
  });

  test('a stage with art gets its image, and the file is included', () {
    final result = buildPack(
      source({'Inkling': fighter()}),
      (_) => true,
      ids: ids,
    );

    final manifest = PackManifest.parse(jsonEncode(result.manifest));
    final stages = manifest.categories.firstWhere((c) => c.id == 'stages');

    expect(stages.units.first.image, 'stages/${stages.units.first.id}.webp');
    expect(result.images.keys, contains(stages.units.first.image));
  });

  test('a stage without art has no image, and it is reported', () {
    final result = buildPack(
      source({'Inkling': fighter()}),
      (path) => !path.contains('$artOutput/stages'),
      ids: ids,
    );

    final manifest = PackManifest.parse(jsonEncode(result.manifest));
    final stages = manifest.categories.firstWhere((c) => c.id == 'stages');

    expect(stages.units.first.image, isNull);
    expect(result.problems, anyElement(endsWith(': no fetched art')));
  });

  test('every file the manifest names is included', () {
    final result = buildPack(
      source({'Inkling': fighter()}),
      (_) => true,
      ids: ids,
    );

    final manifest = PackManifest.parse(jsonEncode(result.manifest));

    expect(result.images.keys, containsAll(manifest.referencedFiles));
  });

  test('a fighter missing a field the reference has is reported', () {
    final broken = fighter()..remove('weight');

    final result = buildPack(
      source({'Inkling': fighter(), 'Min Min': broken}),
      (_) => true,
      ids: ids,
    );

    expect(result.problems, contains('Min Min: missing weight'));
  });

  test('a missing image is reported and left out', () {
    final result = buildPack(
      source({'Inkling': fighter()}),
      (path) => !path.contains('stockIcons'),
      ids: ids,
    );

    final manifest = PackManifest.parse(jsonEncode(result.manifest));
    expect(manifest.categories.first.units.single.icon, isNull);
    expect(result.problems.single, contains('no file at'));
  });

  test('two fighters with the same ID are an error', () {
    final result = buildPack(
      source({'Inkling': fighter(), 'Min Min': fighter(number: '82')}),
      (_) => true,
      ids: {'64': 'inkling', '82': 'inkling'},
    );

    expect(
      result.errors,
      contains('Min Min (number 82): ID inkling is already used by Inkling'),
    );
  });

  test('no reference fighter is an error', () {
    expect(
      () => buildPack(source({'Min Min': fighter()}), (_) => true, ids: ids),
      throwsStateError,
    );
  });

  test('the game version is left unset until the data is checked', () {
    final result = buildPack(
      source({'Inkling': fighter()}),
      (_) => true,
      ids: ids,
    );

    expect(result.manifest.containsKey('gameVersion'), isFalse);
  });

  // The names the old app kept notes under, from `lib/data/characterData.dart`
  // in its last build, which its export uses as keys.
  test('every name in the old roster matches exactly one unit', () {
    final real =
        jsonDecode(File('smash/assets/ultimateGame.json').readAsStringSync())
            as Map<String, dynamic>;
    final manifest = PackManifest.parse(
      jsonEncode(buildPack(real, (_) => true).manifest),
    );
    final units = manifest.categories.first.units;
    final roster =
        (jsonDecode(File('test/smash/old_roster.json').readAsStringSync())
                as List)
            .cast<String>();

    expect(roster, hasLength(87));
    for (final name in roster) {
      final matches = [
        for (final unit in units)
          if (matchingName(unit.name) == matchingName(name)) unit.id,
      ];
      expect(matches, hasLength(1), reason: name);
    }
  });

  group('attributes', () {
    Map<String, Object?> characters(BuildResult r) =>
        (r.manifest['categories']! as List<Object?>).first!
            as Map<String, Object?>;

    List<Map<String, Object?>> declaredStats(BuildResult r) => [
      for (final s in characters(r)['stats']! as List<Object?>)
        s! as Map<String, Object?>,
    ];

    BuildResult build(Map<String, Map<String, Object>> attributes) => buildPack(
      source({'Inkling': fighter()}),
      (_) => true,
      ids: ids,
      attributes: attributes,
    );

    final withSome = build({
      'inkling': {'walk-speed': 1.2, 'fast-fall-increase': '60%'},
    });

    test('are added to the unit after the old five', () {
      final unit =
          (characters(withSome)['units']! as List<Object?>).single!
              as Map<String, Object?>;
      final stats = unit['stats']! as Map<String, Object?>;

      expect(stats['walk-speed'], 1.2);
      expect(stats['fast-fall-increase'], '60%');
      expect(stats['weight'], 98);
      expect(declaredStats(withSome).map((s) => s['id']).take(5), [
        'weight',
        'run-speed',
        'fall-speed',
        'air-speed',
        'initial-dash',
      ]);
    });

    test('declare text stats unsortable, and frame stats lower is better', () {
      final declared = {for (final s in declaredStats(withSome)) s['id']: s};

      expect(declared['fast-fall-increase']!['type'], 'text');
      expect(declared['fast-fall-increase']!.containsKey('sortable'), isFalse);
      expect(declared['oos-1']!['lowerIsBetter'], isTrue);
      expect(declared['walk-speed']!.containsKey('lowerIsBetter'), isFalse);
    });

    test('leave the old five alone when there are none', () {
      final result = build(const {});

      expect(declaredStats(result), hasLength(5));
    });

    test('for an ID no fighter has are an error', () {
      final result = build({
        'nobody': {'walk-speed': 1.0},
      });

      expect(result.errors, ['$attributesFile: no fighter has the ID nobody']);
    });

    test('with an unknown stat are an error', () {
      final result = build({
        'inkling': {'wingspan': 3},
      });

      expect(result.errors, [
        '$attributesFile: inkling has the unknown stat wingspan',
      ]);
    });

    test('a fighter missing a value is reported, naming the stat', () {
      expect(
        withSome.problems.single,
        allOf(startsWith('Inkling: no '), contains('gravity')),
      );
      expect(withSome.problems.single, isNot(contains('walk-speed')));
    });

    group('for stages', () {
      Map<String, Object?> stageCategory(BuildResult r) =>
          (r.manifest['categories']! as List<Object?>)[1]!
              as Map<String, Object?>;

      Map<String, Object?> stageUnit(BuildResult r, String id) =>
          (stageCategory(r)['units']! as List<Object?>)
              .cast<Map<String, Object?>>()
              .firstWhere((u) => u['id'] == id);

      BuildResult buildStages(Map<String, Map<String, Object>> stages) =>
          buildPack(
            source({'Inkling': fighter()}),
            (_) => true,
            ids: ids,
            stageAttributes: stages,
          );

      final withSome = buildStages({
        'battlefield': {'blast-zone-left': -240, 'camera-top': 130},
      });

      test('are declared on the stages category, none lower is better', () {
        final declared = stageCategory(withSome)['stats']! as List<Object?>;

        expect(declared, hasLength(11));
        expect(declared.first, containsPair('id', 'blast-zone-left'));
        for (final s in declared.cast<Map<String, Object?>>()) {
          expect(s['type'], 'number');
          expect(s.containsKey('lowerIsBetter'), isFalse);
        }
      });

      test('go on their stage, and a stage without any gets none', () {
        expect(stageUnit(withSome, 'battlefield')['stats'], {
          'blast-zone-left': -240,
          'camera-top': 130,
        });
        expect(stageUnit(withSome, 'kalos').containsKey('stats'), isFalse);
        expect(
          withSome.problems,
          contains('Kalos Pokémon League: no stage attributes in the source'),
        );
        expect(
          withSome.problems,
          isNot(anyElement(startsWith('Battlefield:'))),
        );
      });

      test('for an ID no stage has are an error', () {
        final result = buildStages({
          'nowhere': {'floor-height': 0},
        });

        expect(result.errors, ['$attributesFile: no stage has the ID nowhere']);
      });

      test('with an unknown stat are an error', () {
        final result = buildStages({
          'battlefield': {'wingspan': 3},
        });

        expect(result.errors, [
          '$attributesFile: stage battlefield has the unknown stat wingspan',
        ]);
      });

      test('leave the stages category without stats when there are none', () {
        final result = buildStages(const {});

        expect(stageCategory(result).containsKey('stats'), isFalse);
        expect(
          result.problems,
          isNot(anyElement(contains('stage attributes'))),
        );
      });

      test('in the real data: 7 stages have all of them, 3 have none', () {
        final stages = readStageAttributes(
          File(attributesFile).readAsStringSync(),
        );
        final real =
            jsonDecode(
                  File('smash/assets/ultimateGame.json').readAsStringSync(),
                )
                as Map<String, dynamic>;
        final result = buildPack(real, (_) => true, stageAttributes: stages);
        final all = stageAttributeStats.map((s) => s.id).toSet();

        expect(result.errors, isEmpty);
        expect(stages.keys.toSet(), {
          'battlefield',
          'final-destination',
          'kalos',
          'lylat-cruise',
          'pokemon-stadium-2',
          'smashville',
          'town-and-city',
        });
        for (final values in stages.values) {
          expect(values.keys.toSet(), all);
        }
        expect(stages['battlefield']!['blast-zone-top'], 192.000092);
        expect(stages['smashville']!['ledge-right'], 70.246376);
        for (final id in [
          'small-battlefield',
          'hollow-bastion',
          'yoshis-story',
        ]) {
          expect(
            stageUnit(result, id).containsKey('stats'),
            isFalse,
            reason: id,
          );
        }
        expect(
          result.problems,
          contains('Hollow Bastion: no stage attributes in the source'),
        );
        PackManifest.parse(jsonEncode(result.manifest));
      });

      test('credit Kuroganehammer for them', () {
        expect(
          withSome.manifest['credits'],
          contains('kuroganehammer.com/Ultimate/Stages'),
        );
      });
    });

    group('real data', () {
      final real =
          jsonDecode(File('smash/assets/ultimateGame.json').readAsStringSync())
              as Map<String, dynamic>;
      final attributes = readAttributes(
        File(attributesFile).readAsStringSync(),
      );
      final result = buildPack(real, (_) => true, attributes: attributes);

      test('builds with no errors, for pinned fighters only', () {
        expect(result.errors, isEmpty);
        expect(unitIds.values, containsAll(attributes.keys));
        PackManifest.parse(jsonEncode(result.manifest));
      });

      test('has the values the work order checks', () {
        expect(attributes['mario']!['walk-speed'], 1.155);
        expect(attributes['byleth']!['walk-speed'], 0.78);
        expect(attributes['ken']!['oos-1'], 6);
        expect(attributes['byleth']!.containsKey('gravity'), isFalse);
      });

      test('credit Ultimate Frame Data', () {
        expect(result.manifest['credits'], contains('Ultimate Frame Data'));
      });
    });
  });

  test('without a hitbox folder the bundle is built without its hitboxes '
      'module, with a warning', () async {
    final dir = Directory.systemTemp.createTempSync('bbn_no_hitboxes');
    addTearDown(() => dir.deleteSync(recursive: true));
    final zip = '${dir.path}/smash.zip';
    final result = await Process.run('dart', [
      'smash/build.dart',
      '--hitboxes=${dir.path}/missing',
      zip,
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(result.stderr, contains('WARNING'));
    expect(result.stderr, contains('NO hitbox animations'));
    expect(result.stdout, isNot(contains(hitboxModuleId)));
    final names =
        ZipDecoder()
            .decodeBytes(File(zip).readAsBytesSync())
            .files
            .map((f) => f.name)
            .toList();
    expect(names, containsAll(['manifest.json', 'bundle.json']));
    expect(
      {
        for (final n in names)
          if (n.endsWith('/module.json')) n,
      },
      {
        'modules/smash-ultimate/module.json',
        'modules/frame-data/module.json',
        'modules/players/module.json',
      },
    );
    expect(await runPack(['check', zip]), 0);
  });

  group('the bundle', () {
    final real =
        jsonDecode(File('smash/assets/ultimateGame.json').readAsStringSync())
            as Map<String, dynamic>;
    final framePages = {
      for (final id in unitIds.values) id: 'content/$id-frames.json',
    };
    final whole = buildPack(
      real,
      (_) => true,
      framePages: framePages,
      attributes: readAttributes(File(attributesFile).readAsStringSync()),
      stageAttributes: readStageAttributes(
        File(attributesFile).readAsStringSync(),
      ),
      welcomeText: File(welcomeFile).readAsStringSync(),
    );
    final framePage = jsonEncode({
      'blocks': [
        {'type': 'group', 'id': 'f-smash', 'title': 'Forward Smash'},
      ],
    });
    final hitboxes = buildHitboxModule(
      files: {
        'mario': ['f-smash.webp'],
      },
      pages: {'mario': framePage},
      indexes: {
        'mario': jsonEncode([
          {'move': 'f-smash', 'file': 'f-smash.webp'},
        ]),
      },
      game: gameId,
      requires: frameDataModuleId,
      requiredVersion: hitboxRequiredFrameDataVersion,
      category: 'characters',
      page: frameDataPageId,
      sourceOf: (unit, file) => 'src/$unit/$file',
    );
    final modules = splitIntoModules(
      whole,
      frameFiles: {for (final path in framePages.values) path: framePage},
      hitboxes: hitboxes,
    );
    final manifests = [
      for (final m in modules) ModuleManifest.fromJson(m.manifest),
    ];
    ModuleManifest module(String id) => manifests.firstWhere((m) => m.id == id);

    test('is version 1.6.2, going on from the pack\'s 1.5.0', () {
      expect(bundleVersion, '1.6.2');
      expect(bundleJson, {
        'bundleFormat': 1,
        'id': 'smash-ultimate',
        'version': '1.6.2',
        'game': 'smash-ultimate',
        'name': 'Smash Ultimate',
        'updateUrl': null,
      });
      expect(BundleManifest.fromJson(bundleJson).id, gameId);
    });

    test('has the game, frame data, players, and hitboxes modules, each in '
        'its folder', () {
      expect(
        [for (final m in modules) (m.folder, m.manifest['id'])],
        [
          ('smash-ultimate', 'smash-ultimate'),
          ('frame-data', 'frame-data'),
          ('players', 'players'),
          ('hitboxes', 'suop.hitboxes'),
        ],
      );
      for (final m in manifests) {
        expect(m.game, gameId);
        expect(
          m.version.toString(),
          m.id == hitboxModuleId ? hitboxModuleVersion : bundleVersion,
          reason: m.id,
        );
      }
    });

    test('the game\'s module holds the game, characters, stages, and tools, '
        'and is essential', () {
      final game = module(gameId);

      expect(game.essential, isTrue);
      expect(game.defines.game!.name, 'Smash Ultimate');
      expect(game.defines.game!.previewUnit, 'characters/min-min');
      expect(game.defines.categories.map((c) => c.id), [
        'characters',
        'stages',
      ]);
      expect(game.defines.tools.map((t) => t.id), [
        'brackets',
        'tier-list',
        'stage-lists',
        'matchups',
      ]);
      expect(game.defines.legacyImport, {
        'character': 'characters',
        'player': 'players',
      });
      expect(game.defines.legacyFiles.keys, ['character', 'player']);
      expect(game.defines.legacyFiles['character']!.note, '{}.txt');
      expect(game.defines.legacyFiles['player']!.note, '{}Player.txt');
      expect(game.defines.legacyFiles['player']!.nameField, 'name');
      // What else a player has is brought too, but not brackets.
      final json = game.defines.json!['legacyFiles'] as Map;
      final player = json['player'] as Map;
      expect(player['image'], 'image');
      expect(player['color'], 'theme');
      expect(player['fields'], {'mains': 'characters'});
      expect((player['matches'] as Map)['page'], 'sets');
      expect(json.containsKey('brackets'), isFalse);
      final characters = game.defines.categories.first;
      expect(characters.pages.map((p) => p.id), ['notes']);
      expect(characters.units.every((u) => u.pageFiles.isEmpty), isTrue);
      expect(game.uses, isEmpty);
      expect(game.requires, isEmpty);
      expect(modules.first.files, whole.images);
    });

    test('frame data only adds the page and each fighter\'s file, and uses '
        'the game\'s module', () {
      final frames = module(frameDataModuleId);

      expect(frames.defines.categories, isEmpty);
      expect(frames.defines.game, isNull);
      expect(frames.uses.map((l) => (l.module, '${l.minVersion}')), [
        (gameId, bundleVersion),
      ]);
      expect(frames.requires, isEmpty);
      expect(frames.extending.categories.keys, ['characters']);
      expect(
        frames.extending.categories['characters']!.pages.single.id,
        frameDataPageId,
      );
      expect(frames.extending.units, hasLength(unitIds.length));
      expect(frames.extending.units['characters/mario']!.pageFiles, {
        frameDataPageId: 'content/mario-frames.json',
      });
      expect(modules[1].texts.keys.toSet(), framePages.values.toSet());
    });

    test('players defines Players with Suop, and uses the game\'s module', () {
      final players = module(playersModuleId);

      expect(players.defines.categories.single.id, 'players');
      expect(players.defines.categories.single.starterUnits.single.id, 'suop');
      expect(players.uses.single.module, gameId);
      expect(players.requires, isEmpty);
      expect(modules[2].files, isEmpty);
    });

    test('hitboxes require frame data, whose pages they only add to, at a '
        'version of their own, not the bundle\'s, so a bundle release '
        'leaves them alone, and are stored as they are', () {
      final module = modules.last;

      expect(manifests.last.requires.single.module, frameDataModuleId);
      expect(manifests.last.defines.categories, isEmpty);
      expect(hitboxModuleVersion, '1.1.0');
      expect(hitboxRequiredFrameDataVersion, '1.6.0');
      expect(module.storeFiles, isTrue);
      expect(module.files, hitboxes.images);
      expect(module.texts, hitboxes.contents);
    });

    test('defines each address once, and every one the whole game did', () {
      expect(firstClash(manifests), isNull);
      expect(moduleWarnings(manifests), isEmpty);
      final pack = ModuleManifest.fromPackSource(jsonEncode(whole.manifest));
      expect({
        for (final m in manifests) ...moduleAddresses(m).defines,
      }, moduleAddresses(pack).defines);
      final count =
          [for (final m in manifests) ...moduleAddresses(m).defines].length;
      expect(count, moduleAddresses(pack).defines.length);
    });

    // So notes, sets, boards, and remembered states all stay put.
    test('resolves to exactly the game as one pack, every module active', () {
      final r = resolveGame(
        gameId: gameId,
        modules: [for (final m in manifests) ModuleInput(m)],
      );

      expect(
        describe(r.active.manifest),
        describe(PackManifest.parse(jsonEncode(whole.manifest))),
      );
      expect(r.problems, isEmpty);
      for (final m in manifests) {
        expect(r.statusOf(m.id)!.state, ModuleState.active, reason: m.id);
      }
      expect(
        r.active.contentFiles['units/characters/mario/pages/frame-data']!.map(
          (c) => c.module,
        ),
        [hitboxModuleId],
      );
    });

    test('without frame data, there is no frame-data module, and the '
        'characters keep only their notes', () {
      final alone = splitIntoModules(buildPack(real, (_) => true));

      expect(alone.map((m) => m.manifest['id']), [gameId, playersModuleId]);
      final r = resolveGame(
        gameId: gameId,
        modules: [
          for (final m in alone)
            ModuleInput(ModuleManifest.fromJson(m.manifest)),
        ],
      );
      expect(r.problems, isEmpty);
      expect(r.active.manifest.category('characters')!.pages.map((p) => p.id), [
        'notes',
      ]);
    });

    test('the update file is written beside the zip, naming it', () async {
      final dir = Directory.systemTemp.createTempSync('bbn_smash_update');
      addTearDown(() => dir.deleteSync(recursive: true));
      final zip = await SmallSmash.build(
        dir,
      ).writeBundleZip('${dir.path}/smash-ultimate.zip');

      final path = await writeUpdateFile(zip);

      expect(path, '${dir.path}/smash-ultimate.update.json');
      expect(jsonDecode(File(path).readAsStringSync()), {
        'version': bundleVersion,
        'formatVersion': 3,
        'url': 'smash-ultimate.zip',
        'sha256': sha256.convert(File(zip).readAsBytesSync()).toString(),
      });
    });

    test('written small, checks as installing reads it, and matches the '
        'schemas', () async {
      final dir = Directory.systemTemp.createTempSync('bbn_smash_bundle');
      addTearDown(() => dir.deleteSync(recursive: true));
      final small = SmallSmash.build(dir);
      final zip = await small.writeBundleZip('${dir.path}/smash.zip');

      expect(await runPack(['check', zip]), 0);
      final archive = ZipDecoder().decodeBytes(File(zip).readAsBytesSync());
      Map<String, Object?> json(String name) =>
          jsonDecode(utf8.decode(archive.findFile(name)!.content))
              as Map<String, Object?>;
      expect(json('manifest.json'), {'formatVersion': 3});
      expect(schema('bundle').validate(json('bundle.json')).errors, isEmpty);
      for (final folder in ['smash-ultimate', 'frame-data', 'players']) {
        expect(
          schema('module').validate(json('modules/$folder/module.json')).errors,
          isEmpty,
          reason: folder,
        );
      }
      expect(
        schema('module').validate(json('modules/hitboxes/module.json')).errors,
        isEmpty,
      );
      expect(
        archive.files.where(
          (f) => f.name.startsWith('modules/hitboxes/images/'),
        ),
        hasLength(4),
      );
    });
  });
}
