// The Smash bundle in small, and the writer of the app's frozen copy of it.
//
//   dart run smash/smallSmashFixture.dart <output folder>
//
// The app's update test (test/data/smash_update_test.dart in big_brain_notes)
// reads `test/fixtures/smallSmashUpdate/`, which this writes, so the app
// needs no Smash files. A test here keeps the two in step.

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import 'build.dart';
import 'hitboxAddOn.dart';

/// A 1 by 1 transparent PNG.
final List<int> tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

/// The Smash bundle in small: three fighters, two with frame-data pages and
/// hitboxes, built by the real tool (`smash/build.dart`) with tiny
/// images, so it has the shape of the real one. [result] is the whole game
/// as one format-1 manifest, which 1.5.0 was.
class SmallSmash {
  SmallSmash._(this.result, this.frameFiles, this.hitboxes);

  /// Builds it, with its images in [dir].
  factory SmallSmash.build(Directory dir) {
    final image = File(p.join(dir.path, 'tiny.png'))..writeAsBytesSync(tinyPng);
    Map<String, dynamic> fighter(String number) => {
      'number': number,
      'weight': 98,
      'run speed': 1.76,
      'fall speed': 1.5,
      'air speed': 1.208,
      'initial dash': 1.936,
    };
    String page(String unit) => jsonEncode({
      'blocks': [
        {'type': 'heading', 'text': unit, 'level': 1},
        for (final (id, title) in [
          ('f-smash', 'Forward Smash'),
          ('jab-1', 'Jab 1'),
        ])
          {
            'type': 'group',
            'id': id,
            'title': title,
            'blocks': [
              {
                'type': 'fields',
                'items': [
                  {'name': 'Startup', 'value': '12'},
                ],
              },
            ],
          },
      ],
    });
    const framePages = {
      'inkling': 'content/inkling-frames.json',
      'min-min': 'content/min-min-frames.json',
    };
    final frameFiles = {
      for (final MapEntry(key: unit, value: path) in framePages.entries)
        path: page(unit),
    };
    final result = buildPack(
      {
        'categories': {
          'Characters': {
            'Inkling': fighter('64'),
            'Lucina': fighter('21'),
            'Min Min': fighter('82'),
          },
        },
      },
      // The old portraits, not fetched art, and no stage art.
      (path) => !path.contains(artOutput),
      ids: const {'64': 'inkling', '21': 'lucina', '82': 'min-min'},
      framePages: framePages,
      welcomeText: 'Hello from the small bundle.',
    );
    if (result.errors.isNotEmpty) throw StateError('${result.errors}');
    result.images.updateAll((_, _) => image.path);

    const hitboxFiles = {
      'inkling': ['f-smash-1.webp', 'f-smash-2.webp', 'jab-1.webp'],
      'min-min': ['f-smash.webp'],
    };
    final hitboxes = buildHitboxModule(
      files: hitboxFiles,
      pages: {
        for (final MapEntry(key: unit, value: path) in framePages.entries)
          unit: frameFiles[path]!,
      },
      indexes: {
        for (final MapEntry(key: unit, value: files) in hitboxFiles.entries)
          unit: jsonEncode([
            for (final file in files)
              {
                'move': file.startsWith('jab') ? 'jab-1' : 'f-smash',
                'file': file,
              },
          ]),
      },
      game: gameId,
      requires: frameDataModuleId,
      requiredVersion: bundleVersion,
      category: 'characters',
      page: frameDataPageId,
      sourceOf: (_, _) => image.path,
    );
    if (hitboxes.problems.isNotEmpty) throw StateError('${hitboxes.problems}');
    return SmallSmash._(result, frameFiles, hitboxes);
  }

  final BuildResult result;
  final Map<String, String> frameFiles;
  final HitboxModule hitboxes;

  /// The bundle's modules, as the tool splits them.
  List<BundleModule> get modules =>
      splitIntoModules(result, frameFiles: frameFiles, hitboxes: hitboxes);

  /// Writes the 1.6.0 bundle, as the tool does, to [path].
  Future<String> writeBundleZip(String path) async {
    await writeBundle(path, modules);
    return path;
  }

  /// The pack as 1.5.0 was: the whole game in one format-1 manifest.
  Map<String, Object?> get packManifest => {
    ...result.manifest,
    'version': '1.5.0',
  };

  /// The format-2 add-on 1.5.0 carried, as the tool wrote it then.
  Map<String, Object?> get addOnManifest => {
    'formatVersion': 2,
    'addOnFormat': 1,
    'id': hitboxModuleId,
    'name': 'Hitbox animations',
    'version': '1.0.2',
    'addOnFor': gameId,
    'minPackVersion': '1.5.0',
    'credits': hitboxModuleCredits,
    'pages': (hitboxes.manifest['extends']! as Map<String, Object?>)['content'],
  };

  /// The pack's files, by their path in it.
  Map<String, List<int>> get packFiles => {
    'manifest.json': utf8.encode(jsonEncode(packManifest)),
    for (final MapEntry(key: path, value: source) in result.images.entries)
      path: File(source).readAsBytesSync(),
    for (final MapEntry(key: path, value: text) in frameFiles.entries)
      path: utf8.encode(text),
  };

  /// The add-on's files, by their path in it.
  Map<String, List<int>> get addOnFiles => {
    'manifest.json': utf8.encode(jsonEncode(addOnManifest)),
    for (final MapEntry(key: path, value: text) in hitboxes.contents.entries)
      path: utf8.encode(text),
    for (final MapEntry(key: path, value: source) in hitboxes.images.entries)
      path: File(source).readAsBytesSync(),
  };

  /// Writes the 1.5.0 pack, with the add-on bundled under `addons/`, to
  /// [path].
  String writePackZip(String path) {
    final archive = Archive();
    packFiles.forEach((n, b) => archive.addFile(ArchiveFile.bytes(n, b)));
    addOnFiles.forEach(
      (n, b) =>
          archive.addFile(ArchiveFile.bytes('addons/$hitboxModuleId/$n', b)),
    );
    File(path).writeAsBytesSync(ZipEncoder().encodeBytes(archive));
    return path;
  }
}

/// Writes the fixture into [out]: the 1.5.0 pack and its add-on as files, the
/// 1.6.0 bundle unpacked, and the constants the app's test reads.
Future<void> writeFixture(Directory out) async {
  final work = await Directory.systemTemp.createTemp('bbn_small_smash_');
  try {
    final smash = SmallSmash.build(work);
    void write(String folder, Map<String, List<int>> files) =>
        files.forEach((name, bytes) {
          File(p.join(out.path, folder, name))
            ..createSync(recursive: true)
            ..writeAsBytesSync(bytes);
        });
    write('pack-1.5.0', smash.packFiles);
    write('addon-1.0.2', smash.addOnFiles);
    final zip = await smash.writeBundleZip(p.join(work.path, 'bundle.zip'));
    final archive = ZipDecoder().decodeBytes(File(zip).readAsBytesSync());
    await extractArchiveToDisk(archive, p.join(out.path, 'bundle-1.6.0'));
    File(p.join(out.path, 'constants.json')).writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert({'gameId': gameId, 'bundleVersion': bundleVersion, 'frameDataModuleId': frameDataModuleId, 'frameDataPageId': frameDataPageId, 'playersModuleId': playersModuleId, 'hitboxModuleId': hitboxModuleId, 'hitboxModuleVersion': hitboxModuleVersion})}\n',
    );
  } finally {
    await work.delete(recursive: true);
  }
}

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('Usage: dart run smash/smallSmashFixture.dart <folder>');
    exit(64);
  }
  await writeFixture(Directory(args.single)..createSync(recursive: true));
}
