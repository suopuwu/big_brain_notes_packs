// Builds the Smash bundle from the data in smash/assets/.
//
//   dart run smash/build.dart [output.zip]
//
// The bundle holds game images, so its output stays out of the repo, and the
// app never ships it. See docs/smash.md, and "The Smash
// bundle" in big_brain_notes docs/specs/modules.md for its modules. Check what it wrote with
//
//   dart run ../big_brain_notes/tool/pack.dart check build/smash-ultimate.zip
//
// Frame data comes from the old app's last build, converted to content
// pages by frameData.dart. Add new moves to moveIds.json with
//
//   dart run smash/build.dart --update-move-ids

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:big_brain_notes/data/content/ContentPage.dart';
import 'package:big_brain_notes/data/model/BundleManifest.dart';
import 'package:big_brain_notes/data/model/PackManifest.dart';
import 'package:big_brain_notes/data/blobs/imageCheck.dart';
import 'package:crypto/crypto.dart';

import 'frameData.dart';
import 'hitboxAddOn.dart';
import 'unitIds.dart';

const moveIdsFile = 'smash/moveIds.json';

/// Where fetchArt.dart leaves the converted art. Never committed.
const artOutput = '.smash_art/out';

/// Where fetchHitboxes.dart leaves the converted hitbox animations.
const hitboxOutput = '.smash_hitboxes/out';

const attributesFile = 'smash/attributes.json';

/// The bundle's version, and that of each of its modules but the hitboxes,
/// which have their own (see hitboxAddOn.dart). Up to 1.5.0 this was a
/// format-1 pack, and a bundle's version goes on in the same series.
const bundleVersion = '1.6.2';

/// The game's ID, which is also its bundle's and its main module's.
const gameId = 'smash-ultimate';

/// The modules split off the game's own: one adding the frame-data pages,
/// and one defining the people the user plays.
const frameDataModuleId = 'frame-data';
const playersModuleId = 'players';

/// The page the frame-data module adds to every fighter, and the category
/// the players module defines. Their IDs are the ones 1.5.0 had.
const frameDataPageId = 'frame-data';
const playersCategoryId = 'players';

/// The text of the welcome note the pack starts the owner's player with.
const welcomeFile = 'smash/starter/welcome.md';

// The old app used Inkling as the source of truth for the schema, and it still
// does a real job here: every other fighter is checked against it.
const referenceFighter = 'Inkling';

const stats = [
  ('weight', 'Weight'),
  ('run speed', 'Run Speed'),
  ('fall speed', 'Fall Speed'),
  ('air speed', 'Air Speed'),
  ('initial dash', 'Initial Dash'),
];

typedef AttributeStat =
    ({String id, String name, String type, bool sortable, bool lowerIsBetter});

AttributeStat _number(String id, String name, {bool lowerIsBetter = false}) => (
  id: id,
  name: name,
  type: 'number',
  sortable: true,
  lowerIsBetter: lowerIsBetter,
);

AttributeStat _frames(String id, String name) =>
    _number(id, name, lowerIsBetter: true);

AttributeStat _text(String id, String name) => (
  id: id,
  name: name,
  type: 'text',
  sortable: false,
  lowerIsBetter: false,
);

// From attributes.json. After the stats above, so what a device has already
// chosen, and the defaults, stay as they were.
final attributeStats = <AttributeStat>[
  _number('walk-speed', 'Walk Speed'),
  _number('fast-fall-speed', 'Fast Fall Speed'),
  _text('fast-fall-increase', 'Fast Fall Increase'),
  _number('gravity', 'Gravity'),
  _number('air-acceleration', 'Air Acceleration'),
  _number('air-acceleration-base', 'Base Air Accel'),
  _number('air-acceleration-additional', 'Added Air Accel'),
  _number('full-hop-height', 'Full Hop Height'),
  _number('short-hop-height', 'Short Hop Height'),
  _number('air-jump-height', 'Air Jump Height'),
  _number('short-hop-frames', 'Short Hop Frames'),
  _number('full-hop-frames', 'Full Hop Frames'),
  _number('short-hop-fast-fall-frames', 'SH Fast Fall Frames'),
  _number('full-hop-fast-fall-frames', 'FH Fast Fall Frames'),
  _frames('hard-landing', 'Hard Landing Lag'),
  _number('dash-frames', 'Dash Frames'),
  _number('pivot-dash-frames', 'Pivot Dash Frames'),
  _frames('air-dodge-startup', 'Air Dodge Startup'),
  _number('air-dodge-intangible-until', 'Air Dodge Until'),
  _frames('air-dodge-total', 'Air Dodge Total'),
  _frames('back-roll-startup', 'Back Roll Startup'),
  _number('back-roll-intangible-until', 'Back Roll Until'),
  _frames('back-roll-total', 'Back Roll Total'),
  _frames('forward-roll-startup', 'Forward Roll Startup'),
  _number('forward-roll-intangible-until', 'Forward Roll Until'),
  _frames('forward-roll-total', 'Forward Roll Total'),
  _frames('spot-dodge-start', 'Spot Dodge Start'),
  _number('spot-dodge-last', 'Spot Dodge Until'),
  _frames('spot-dodge-total', 'Spot Dodge Total'),
  _frames('spot-dodge-total-uncancelled', 'Spot Dodge Uncancelled'),
  _number('grab-range', 'Grab Range'),
  _frames('oos-1', 'Fastest OOS'),
  _text('oos-1-move', 'Fastest OOS Move'),
  _frames('oos-2', '2nd Fastest OOS'),
  _text('oos-2-move', '2nd Fastest OOS Move'),
  _frames('oos-3', '3rd Fastest OOS'),
  _text('oos-3-move', '3rd Fastest OOS Move'),
  _frames('oos-grab', 'OOS Grab'),
  _frames('oos-grab-post-shieldstun', 'Post-Shieldstun Grab'),
  _frames('item-throw-forward', 'Item Throw Forward'),
  _frames('item-throw-back', 'Item Throw Back'),
  _frames('z-drop-front', 'Z-Drop Front'),
  _frames('z-drop-behind', 'Z-Drop Behind'),
];

// The stages' stats, in the order the source's tables give them: blast zones,
// then ledges and floor height, then camera bounds. These are coordinates and
// none is better when higher or lower, so none is `lowerIsBetter`.
final stageAttributeStats = <AttributeStat>[
  _number('blast-zone-left', 'Left Blast Zone'),
  _number('blast-zone-right', 'Right Blast Zone'),
  _number('blast-zone-top', 'Top Blast Zone'),
  _number('blast-zone-bottom', 'Bottom Blast Zone'),
  _number('ledge-left', 'Left Ledge'),
  _number('ledge-right', 'Right Ledge'),
  _number('floor-height', 'Floor Height'),
  _number('camera-left', 'Left Camera Bound'),
  _number('camera-right', 'Right Camera Bound'),
  _number('camera-top', 'Top Camera Bound'),
  _number('camera-bottom', 'Bottom Camera Bound'),
];

Map<String, Map<String, Object>> _readAttributeMap(String text, String key) => {
  for (final MapEntry(:key, :value)
      in ((jsonDecode(text) as Map<String, dynamic>)[key]
              as Map<String, dynamic>)
          .entries)
    key: (value as Map<String, dynamic>).cast<String, Object>(),
};

/// The fighters' stats from [attributesFile]'s text, by unit ID.
Map<String, Map<String, Object>> readAttributes(String text) =>
    _readAttributeMap(text, 'fighters');

/// The stages' stats from [attributesFile]'s text, by unit ID.
Map<String, Map<String, Object>> readStageAttributes(String text) =>
    _readAttributeMap(text, 'stages');

final idCleaner = RegExp(r'[^a-z0-9]+');

/// An ID made from a name, such as `run-speed`. Unit IDs don't use this, since
/// they're pinned in `unitIds.dart` so a corrected name can't change them.
String idOf(String name) => name
    .toLowerCase()
    .replaceAll(idCleaner, '-')
    .replaceAll(RegExp(r'^-|-$'), '');

/// The old image files use lowercase names without punctuation.
String imageNameOf(String name) =>
    name
        .toLowerCase()
        .replaceAll('.', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

class BuildResult {
  BuildResult(this.manifest, this.images, this.problems, this.errors);

  final Map<String, Object?> manifest;

  /// Source files by their path in the pack.
  final Map<String, String> images;

  /// Things to check, which still leave a usable pack.
  final List<String> problems;

  /// Things that stop the pack being written, such as a fighter with no
  /// pinned ID.
  final List<String> errors;
}

/// Turns the old data into the whole game as one format-1 manifest, which is
/// what the pack was up to 1.5.0, reporting anything it can't use.
/// [splitIntoModules] then splits it into the bundle's modules, so every ID
/// stays where this puts it. The old data's own version label isn't copied to `gameVersion`, as the plan says to
/// set that only once the data's been checked against the patch.
BuildResult buildPack(
  Map<String, dynamic> source,
  bool Function(String path) fileExists, {
  Map<String, String> ids = unitIds,
  Map<String, String> framePages = const {},
  Map<String, Map<String, Object>> attributes = const {},
  Map<String, Map<String, Object>> stageAttributes = const {},
  String? welcomeText,
}) {
  final categories = source['categories'] as Map<String, dynamic>;
  final css = categories['Characters'] as Map<String, dynamic>;
  final problems = <String>[];
  final errors = <String>[];

  final reference = css[referenceFighter] as Map<String, dynamic>?;
  if (reference == null) {
    throw StateError('The reference fighter $referenceFighter is missing');
  }

  final images = <String, String>{};
  final units = <Map<String, Object?>>[];
  final namesById = <String, String>{};
  css.forEach((name, raw) {
    final fighter = raw as Map<String, dynamic>;
    final number = fighter['number'].toString();
    final id = ids[number];
    if (id == null) {
      errors.add('$name: number $number has no ID in unitIds.dart');
      return;
    }
    if (namesById[id] case final other?) {
      errors.add('$name (number $number): ID $id is already used by $other');
    }
    namesById[id] = name;

    final missingKeys = reference.keys.where((k) => !fighter.containsKey(k));
    if (missingKeys.isNotEmpty) {
      problems.add('$name: missing ${missingKeys.join(', ')}');
    }

    final imageName = imageNameOf(name);
    String? packFile(String folder, String packFolder) {
      final path = 'smash/assets/$folder/$imageName.png';
      if (!fileExists(path)) {
        problems.add('$name: no file at $path');
        return null;
      }
      final inPack = '$packFolder/$id.png';
      images[inPack] = path;
      return inPack;
    }

    if (attributes.isNotEmpty) {
      final missing = [
        for (final stat in attributeStats)
          if (attributes[id]?[stat.id] == null) stat.id,
      ];
      if (missing.isNotEmpty) {
        problems.add('$name: no ${missing.join(', ')}');
      }
    }

    // The fetched art, or the old small portrait until it's been fetched.
    String? portrait() {
      final art = '$artOutput/characters/$id.webp';
      if (!fileExists(art)) {
        problems.add('$name: no fetched art, using the old portrait');
        return packFile('characters', 'images');
      }
      final inPack = 'images/$id.webp';
      images[inPack] = art;
      return inPack;
    }

    units.add({
      'id': id,
      'name': name,
      'badge': fighter['number'].toString(),
      if (fighter['theme'] != null) 'color': fighter['theme'],
      if (portrait() case final image?) 'image': image,
      if (packFile('stockIcons', 'icons') case final icon?) 'icon': icon,
      'stats': {
        for (final (key, _) in stats)
          if (fighter[key] != null) idOf(key): fighter[key],
        ...?attributes[id],
      },
      if (framePages[id] case final page?) 'pages': {frameDataPageId: page},
    });
  });

  final declared = {for (final stat in attributeStats) stat.id};
  attributes.forEach((id, values) {
    if (!namesById.containsKey(id)) {
      errors.add('$attributesFile: no fighter has the ID $id');
    }
    for (final stat in values.keys) {
      if (!declared.contains(stat)) {
        errors.add('$attributesFile: $id has the unknown stat $stat');
      }
    }
  });

  final stageIds = {for (final (id, _) in tournamentStages) id};
  final declaredStage = {for (final stat in stageAttributeStats) stat.id};
  stageAttributes.forEach((id, values) {
    if (!stageIds.contains(id)) {
      errors.add('$attributesFile: no stage has the ID $id');
    }
    for (final stat in values.keys) {
      if (!declaredStage.contains(stat)) {
        errors.add('$attributesFile: stage $id has the unknown stat $stat');
      }
    }
  });
  if (stageAttributes.isNotEmpty) {
    for (final (id, name) in tournamentStages) {
      if (stageAttributes[id] == null) {
        problems.add('$name: no stage attributes in the source');
      }
    }
  }

  String? stageImage(String id, String name) {
    final art = '$artOutput/stages/$id.webp';
    if (!fileExists(art)) {
      problems.add('$name: no fetched art');
      return null;
    }
    final inPack = 'stages/$id.webp';
    images[inPack] = art;
    return inPack;
  }

  if (welcomeText != null) {
    for (final id in ['inkling', 'lucina', 'min-min']) {
      if (!units.any((u) => u['id'] == id)) {
        errors.add('The starter player needs the unit $id, which is missing');
      }
    }
  }

  return BuildResult(
    {
      'formatVersion': 1,
      'id': gameId,
      'name': 'Smash Ultimate',
      'version': bundleVersion,
      'credits':
          'Fighter data from ssbwiki (CC BY-SA 3.0), Kuroganehammer, and '
          'Ultimate Frame Data (ultimateframedata.com). '
          'Stage blast zones, ledges, floor heights, and camera bounds from '
          'Kuroganehammer (kuroganehammer.com/Ultimate/Stages). '
          'Fighter and stage images belong to Nintendo and the other rights '
          'holders, and come from smashbros.com and ssbwiki. '
          'Frame data as the old Big Brain Notes app had it in its last '
          'version, 1.1.1, gathered by the Smash community. '
          'If this app helps anyone not go 0 - 2 at their locals, '
          "I'll consider it a success.",
      if (units.any((u) => u['id'] == 'min-min'))
        'previewUnit': 'characters/min-min',
      'categories': [
        {
          'id': 'characters',
          'name': 'Characters',
          'unitLabel': 'Character',
          'color': '#00acc1',
          'stats': [
            for (final (key, name) in stats)
              {
                'id': idOf(key),
                'name': name,
                'type': 'number',
                'sortable': true,
              },
            if (attributes.isNotEmpty)
              for (final stat in attributeStats)
                {
                  'id': stat.id,
                  'name': stat.name,
                  'type': stat.type,
                  if (stat.sortable) 'sortable': true,
                  if (stat.lowerIsBetter) 'lowerIsBetter': true,
                },
          ],
          'pages': [
            {'id': 'notes', 'name': 'Notes', 'type': 'notes'},
            if (framePages.isNotEmpty)
              {'id': frameDataPageId, 'name': 'Frame Data', 'type': 'content'},
          ],
          'units': units,
        },
        // Stages tournaments commonly use, to note and to strike from.
        {
          'id': 'stages',
          'name': 'Stages',
          'unitLabel': 'Stage',
          'color': '#00897b',
          if (stageAttributes.isNotEmpty)
            'stats': [
              for (final stat in stageAttributeStats)
                {
                  'id': stat.id,
                  'name': stat.name,
                  'type': stat.type,
                  if (stat.sortable) 'sortable': true,
                  if (stat.lowerIsBetter) 'lowerIsBetter': true,
                },
            ],
          'pages': [
            {'id': 'notes', 'name': 'Notes', 'type': 'notes'},
          ],
          'units': [
            for (final (id, name) in tournamentStages)
              {
                'id': id,
                'name': name,
                if (stageImage(id, name) case final image?) 'image': image,
                if (stageAttributes[id] case final values?) 'stats': values,
              },
          ],
        },
        // People the user plays, as the old app's Players page had. These
        // IDs are kept for good once published, since notes and sets are
        // keyed by them.
        {
          'id': playersCategoryId,
          'name': 'Players',
          'unitLabel': 'Player',
          'color': '#d81b60',
          'userCreated': true,
          // Made once for the person, who can then edit or delete it. Min Min
          // stands in for a picture of its own.
          if (welcomeText != null)
            'starterUnits': [
              {
                'id': 'suop',
                'name': 'Suop',
                'color': '#54ab7f',
                'image': {'unit': 'characters/min-min'},
                'fields': {
                  'mains': ['inkling', 'lucina'],
                },
                'notes': {
                  'notes': [
                    {'title': 'Welcome & Manual', 'text': welcomeText},
                  ],
                },
              },
            ],
          'fields': [
            {
              'id': 'mains',
              'name': 'Mains',
              'type': 'unitList',
              'category': 'characters',
            },
          ],
          'pages': [
            {'id': 'notes', 'name': 'Notes', 'type': 'notes'},
            {
              'id': 'sets',
              'name': 'Set History',
              'type': 'matchHistory',
              'category': 'characters',
              'stageCategory': 'stages',
            },
          ],
        },
      ],
      'tools': [
        {'id': 'brackets', 'name': 'Brackets', 'type': 'links'},
        {
          'id': 'tier-list',
          'name': 'Tier List',
          'type': 'board',
          'category': 'characters',
          'rows': [
            {'id': 's', 'name': 'S', 'color': '#e53935'},
            {'id': 'a', 'name': 'A', 'color': '#fb8c00'},
            {'id': 'b', 'name': 'B', 'color': '#fdd835'},
            {'id': 'c', 'name': 'C', 'color': '#43a047'},
            {'id': 'd', 'name': 'D', 'color': '#1e88e5'},
          ],
        },
        {
          'id': 'stage-lists',
          'name': 'Stage Lists',
          'type': 'board',
          'category': 'stages',
          'multiple': true,
          'strike': true,
          'rows': [
            {'id': 'starters', 'name': 'Starters', 'color': '#43a047'},
            {'id': 'counterpicks', 'name': 'Counterpicks', 'color': '#fb8c00'},
            {'id': 'banned', 'name': 'Banned', 'color': '#e53935'},
          ],
        },
        {
          'id': 'matchups',
          'name': 'Matchups',
          'type': 'matchups',
          'category': 'characters',
        },
      ],
      // The old app's export keeps its lists under these keys.
      'legacyImport': {'character': 'characters', 'player': 'players'},
      // Where the old app kept those lists on the device, for the update from it.
      'legacyFiles': {
        'character': {'order': 'cssOrder.txt', 'note': '{}.txt'},
        'player': {
          'order': 'pssOrder.txt',
          'note': '{}Player.txt',
          'names': 'basicPlayerData.txt',
          'nameField': 'name',
          // A player's picture is a copied file, or a character's portrait
          // (`character§┐<name>`); its colour, mains, and sets are there too.
          // Brackets aren't brought, by decision.
          'image': 'image',
          'imageUnit': {'prefix': 'character§┐', 'category': 'characters'},
          'color': 'theme',
          'fields': {'mains': 'characters'},
          'matches': {
            'file': 'player{}sets.txt',
            'page': 'sets',
            'score': 'score',
            'mine': 'selfCharacters',
            'theirs': 'enemyCharacters',
            'date': 'date',
            'notes': 'notes',
          },
        },
      },
    },
    images,
    problems,
    errors,
  );
}

// IDs kept for good once published, as with the other units.
const tournamentStages = [
  ('battlefield', 'Battlefield'),
  ('small-battlefield', 'Small Battlefield'),
  ('final-destination', 'Final Destination'),
  ('pokemon-stadium-2', 'Pokémon Stadium 2'),
  ('smashville', 'Smashville'),
  ('town-and-city', 'Town and City'),
  ('hollow-bastion', 'Hollow Bastion'),
  ('kalos', 'Kalos Pokémon League'),
  ('lylat-cruise', 'Lylat Cruise'),
  ('yoshis-story', 'Yoshi\'s Story'),
];

/// One module of the bundle: its folder under `modules/`, its `module.json`,
/// and its files by their path in the module.
class BundleModule {
  BundleModule(
    this.folder,
    this.manifest, {
    this.texts = const {},
    this.files = const {},
    this.storeFiles = false,
  });

  final String folder;
  final Map<String, Object?> manifest;

  /// Files written from text, such as content pages.
  final Map<String, String> texts;

  /// Files copied from disk, by their source path.
  final Map<String, String> files;

  /// Whether [files] go in uncompressed, which suits images that are
  /// compressed already and too many to compress again.
  final bool storeFiles;
}

/// The bundle's `bundle.json`.
Map<String, Object?> get bundleJson => {
  'bundleFormat': 1,
  'id': gameId,
  'version': bundleVersion,
  'game': gameId,
  'name': 'Smash Ultimate',
  'updateUrl': null,
};

/// Splits [result]'s manifest into the bundle's modules (see "The Smash
/// bundle" in big_brain_notes docs/specs/modules.md), moving parts and never renaming one:
///
/// - `smash-ultimate` defines the game's details, the characters and stages,
///   the tools, and what the old app's export is read as. It's essential, as
///   it holds the game's details.
/// - `frame-data` adds the Frame Data page to characters, and each fighter's
///   file for it, from [frameFiles]. It only `uses` the game's module.
/// - `players` defines Players, with its starter, and `uses` the game's
///   module for Mains, Set History, and the starter's image.
/// - [hitboxes], if there are any, adds its images into the frame-data
///   pages' groups.
///
/// Every module but the hitboxes has the bundle's version.
List<BundleModule> splitIntoModules(
  BuildResult result, {
  Map<String, String> frameFiles = const {},
  HitboxModule? hitboxes,
}) {
  final pack = result.manifest;
  final gameCategories = <Map<String, Object?>>[];
  Map<String, Object?>? players;
  Map<String, Object?>? framePage;
  String? frameCategory;
  final unitFramePages = <String, Map<String, Object?>>{};

  for (final raw in pack['categories']! as List<Object?>) {
    final category = {...(raw! as Map).cast<String, Object?>()};
    final id = category['id']! as String;
    if (id == playersCategoryId) {
      players = category;
      continue;
    }
    final pages = [
      for (final page in category['pages']! as List<Object?>)
        (page! as Map).cast<String, Object?>(),
    ];
    if (pages.where((p) => p['id'] == frameDataPageId).firstOrNull
        case final page?) {
      framePage = page;
      frameCategory = id;
      category['pages'] = [
        for (final p in pages)
          if (p['id'] != frameDataPageId) p,
      ];
    }
    category['units'] = [
      for (final raw in category['units'] as List<Object?>? ?? const [])
        () {
          final unit = {...(raw! as Map).cast<String, Object?>()};
          final unitPages = {
            ...(unit['pages'] as Map<Object?, Object?>? ?? const {})
                .cast<String, Object?>(),
          };
          final file = unitPages.remove(frameDataPageId);
          if (file != null) {
            unitFramePages['$id/${unit['id']}'] = {
              'pages': {frameDataPageId: file},
            };
            if (unitPages.isEmpty) {
              unit.remove('pages');
            } else {
              unit['pages'] = unitPages;
            }
          }
          return unit;
        }(),
    ];
    gameCategories.add(category);
  }

  const gameKeys = [
    'name',
    'gameVersion',
    'updateUrl',
    'toolsLabel',
    'previewUnit',
  ];
  Map<String, Object?> module(
    String id,
    String name, {
    String? credits,
    bool usesGame = false,
    bool essential = false,
    Map<String, Object?>? defines,
    Map<String, Object?>? extending,
  }) => {
    'formatVersion': 3,
    'id': id,
    'game': gameId,
    'name': name,
    'version': bundleVersion,
    if (credits != null) 'credits': credits,
    'uses': [
      if (usesGame) {'module': gameId, 'minVersion': bundleVersion},
    ],
    'requires': const <Object?>[],
    'replaces': null,
    'essential': essential,
    if (defines != null) 'defines': defines,
    if (extending != null) 'extends': extending,
  };

  return [
    BundleModule(
      gameId,
      module(
        gameId,
        pack['name']! as String,
        credits: pack['credits'] as String?,
        essential: true,
        defines: {
          'game': {
            for (final key in gameKeys)
              if (pack[key] != null) key: pack[key],
          },
          'categories': gameCategories,
          if (pack['tools'] case final tools?) 'tools': tools,
          if (pack['legacyImport'] case final legacy?) 'legacyImport': legacy,
          if (pack['legacyFiles'] case final files?) 'legacyFiles': files,
        },
      ),
      files: result.images,
    ),
    if (framePage != null)
      BundleModule(
        frameDataModuleId,
        module(
          frameDataModuleId,
          'Frame data',
          credits: frameDataCredits,
          usesGame: true,
          extending: {
            'categories': {
              frameCategory!: {
                'pages': [framePage],
              },
            },
            'units': unitFramePages,
          },
        ),
        // Only the files its fighters name.
        texts: {
          for (final unit in unitFramePages.values)
            if ((unit['pages']! as Map)[frameDataPageId] case final String path
                when frameFiles.containsKey(path))
              path: frameFiles[path]!,
        },
      ),
    if (players != null)
      BundleModule(
        playersModuleId,
        module(
          playersModuleId,
          'Players',
          usesGame: true,
          defines: {
            'categories': [players],
          },
        ),
      ),
    if (hitboxes != null)
      BundleModule(
        hitboxModuleFolder,
        hitboxes.manifest,
        texts: hitboxes.contents,
        files: hitboxes.images,
        storeFiles: true,
      ),
  ];
}

/// Writes [modules] to a bundle zip at [output], with the stub
/// `manifest.json` that makes apps older than modules say they need
/// updating. Files on disk are streamed, since the hitboxes come to over a
/// gigabyte.
Future<void> writeBundle(String output, List<BundleModule> modules) async {
  File(output).parent.createSync(recursive: true);
  const indent = JsonEncoder.withIndent('  ');
  final zip = ZipFileEncoder()..create(output);
  zip.addArchiveFile(
    ArchiveFile.string('manifest.json', jsonEncode(bundleStubManifestJson)),
  );
  zip.addArchiveFile(
    ArchiveFile.string('bundle.json', indent.convert(bundleJson)),
  );
  for (final module in modules) {
    final base = 'modules/${module.folder}';
    zip.addArchiveFile(
      ArchiveFile.string('$base/module.json', indent.convert(module.manifest)),
    );
    module.texts.forEach((path, text) {
      zip.addArchiveFile(ArchiveFile.string('$base/$path', text));
    });
    for (final MapEntry(key: path, value: source) in module.files.entries) {
      await zip.addFile(
        File(source),
        '$base/$path',
        module.storeFiles ? ZipFileEncoder.store : ZipFileEncoder.gzip,
      );
    }
  }
  await zip.close();
}

/// Writes the update file beside the zip at [output]: the zip's name with
/// `.update.json` in place of `.zip`. The app checks it by version without
/// downloading the zip. `url` is relative, so it resolves against the link
/// the app asked for. Returns the file's path.
Future<String> writeUpdateFile(String output) async {
  final base =
      output.endsWith('.zip') ? output.substring(0, output.length - 4) : output;
  final path = '$base.update.json';
  final hash = (await sha256.bind(File(output).openRead()).first).toString();
  File(path).writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert({'version': bundleVersion, 'formatVersion': 3, 'url': output.split(Platform.pathSeparator).last, 'sha256': hash})}\n',
  );
  return path;
}

final _notLetter = RegExp(r'[^a-z0-9]');

/// A fighter's unit ID from its name in the frame data, which matches the
/// pack's names ignoring case and punctuation.
String? Function(String) unitIdsByName(
  Map<String, dynamic> source, {
  Map<String, String> ids = unitIds,
}) {
  final css =
      (source['categories'] as Map<String, dynamic>)['Characters']
          as Map<String, dynamic>;
  final byName = {
    for (final MapEntry(:key, :value) in css.entries)
      key.toLowerCase().replaceAll(_notLetter, ''):
          ids[(value as Map<String, dynamic>)['number'].toString()],
  };
  return (name) => byName[name.toLowerCase().replaceAll(_notLetter, '')];
}

Future<void> main(List<String> args) async {
  final update = args.contains('--update-move-ids');
  final rest = [
    for (final a in args)
      if (!a.startsWith('--')) a,
  ];
  final output = rest.isNotEmpty ? rest.first : 'build/smash-ultimate.zip';
  final source =
      jsonDecode(File('smash/assets/ultimateGame.json').readAsStringSync())
          as Map<String, dynamic>;

  final frameBytes = File(frameDataSource).readAsBytesSync();
  if (sha256.convert(frameBytes).toString() != frameDataSha256) {
    stderr.writeln(
      '$frameDataSource has changed. Review it, then update frameDataSha256 '
      'in frameData.dart.',
    );
    exitCode = 1;
    return;
  }
  final frames =
      jsonDecode(utf8.decode(frameBytes).replaceFirst('\uFEFF', ''))
          as Map<String, dynamic>;
  final moveIdsJson = File(moveIdsFile);
  final moveIds = {
    if (moveIdsJson.existsSync())
      for (final MapEntry(:key, :value)
          in (jsonDecode(moveIdsJson.readAsStringSync())
                  as Map<String, dynamic>)
              .entries)
        key: (value as Map<String, dynamic>).cast<String, String>(),
  };
  final frameResult = buildFrameData(
    frames,
    unitIdsByName(source),
    moveIds,
    update: update,
  );
  if (update) {
    moveIdsJson.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(frameResult.moveIds)}\n',
    );
    stdout.writeln('Wrote $moveIdsFile.');
  }

  final result = buildPack(
    source,
    (path) => File(path).existsSync(),
    framePages: frameResult.pages,
    attributes: readAttributes(File(attributesFile).readAsStringSync()),
    stageAttributes: readStageAttributes(
      File(attributesFile).readAsStringSync(),
    ),
    welcomeText: File(welcomeFile).readAsStringSync(),
  );
  result.errors.addAll(frameResult.errors);
  result.problems.addAll(frameResult.problems);
  // Each page must be one the app accepts, so the pack installs.
  frameResult.files.forEach((path, text) {
    try {
      parseContent(text, strict: true, imageExists: (_) => false);
    } on PackFormatException catch (e) {
      result.errors.add('$path: ${e.message}');
    }
  });
  if (result.errors.isNotEmpty) {
    stderr.writeln(
      'No pack written, because of ${result.errors.length} '
      '${result.errors.length == 1 ? 'error' : 'errors'}:',
    );
    result.errors.forEach(stderr.writeln);
    exitCode = 1;
    return;
  }

  HitboxModule? hitboxes;
  final hitboxDir = Directory(
    args
        .where((a) => a.startsWith('--hitboxes='))
        .map((a) => a.substring('--hitboxes='.length))
        .followedBy([hitboxOutput])
        .first,
  );
  if (hitboxDir.existsSync()) {
    final files = <String, List<String>>{
      for (final dir in hitboxDir.listSync().whereType<Directory>())
        dir.uri.pathSegments.where((s) => s.isNotEmpty).last: [
          for (final f in dir.listSync().whereType<File>())
            if (f.path.endsWith('.webp') && !f.path.endsWith('.part.webp'))
              f.uri.pathSegments.last,
        ],
    };
    final indexes = {
      for (final dir in hitboxDir.listSync().whereType<Directory>())
        if (File('${dir.path}/index.json').existsSync())
          dir.uri.pathSegments.where((s) => s.isNotEmpty).last:
              File('${dir.path}/index.json').readAsStringSync(),
    };
    final pagesByUnit = {
      for (final MapEntry(:key, :value) in frameResult.pages.entries)
        key: frameResult.files[value]!,
    };
    hitboxes = buildHitboxModule(
      files: files,
      pages: pagesByUnit,
      indexes: indexes,
      game: gameId,
      requires: frameDataModuleId,
      requiredVersion: hitboxRequiredFrameDataVersion,
      category: 'characters',
      page: frameDataPageId,
      sourceOf: (unit, file) => '${hitboxDir.path}/$unit/$file',
      imageProblem: (unit, file) {
        try {
          checkImage(File('${hitboxDir.path}/$unit/$file').readAsBytesSync());
          return null;
        } on ImageCheckException catch (e) {
          return e.message;
        }
      },
    );
    result.problems.addAll(hitboxes.problems);
  } else {
    stderr.writeln(
      'WARNING: ${hitboxDir.path} is missing, so this bundle has NO hitbox '
      'animations. That is fine for development, but never release it. Run '
      'dart run smash/fetchHitboxes.dart first.',
    );
  }

  final modules = splitIntoModules(
    result,
    frameFiles: frameResult.files,
    hitboxes: hitboxes,
  );
  await writeBundle(output, modules);
  final updateFile = await writeUpdateFile(output);

  stdout.writeln(
    'Wrote $output and $updateFile: bundle $gameId $bundleVersion, '
    '${(File(output).lengthSync() / 1024 / 1024).toStringAsFixed(1)} MB, '
    'with the modules '
    '${[for (final m in modules) '${m.manifest['id']} (${m.texts.length + m.files.length} files)'].join(', ')}',
  );
  if (result.problems.isNotEmpty) {
    stdout.writeln('\n${result.problems.length} problems to check:');
    result.problems.forEach(stdout.writeln);
  }
}
