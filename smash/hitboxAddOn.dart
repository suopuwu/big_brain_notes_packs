// The hitbox animations module, built from the converted files that
// fetchHitboxes.dart leaves in .smash_hitboxes/out/. Pure, so a test can run
// it with small inputs. See "The Smash bundle" in big_brain_notes docs/specs/modules.md.
//
// It was the format-2 add-on `suop.hitboxes` up to the pack's 1.5.0, and
// keeps that ID as a module: its blocks go into pages another module
// defines, so they're named `+suop.hitboxes/<id>`, as they always were, and
// what a device remembers about them stays valid.

import 'dart:convert';

const hitboxModuleId = 'suop.hitboxes';

/// Its folder in the bundle, under `modules/`.
const hitboxModuleFolder = 'hitboxes';

/// Raised from the add-on's 1.0.2, so the update replaces the add-on, and
/// only when its files change after that, since they come to a gigabyte.
const hitboxModuleVersion = '1.1.0';

/// The frame data version the hitboxes need. Its own constant, not the
/// bundle's version, so a bundle release leaves the hitboxes' module.json
/// alone and devices don't copy the gigabyte again. Raise it only when the
/// hitboxes need something newer from the frame data.
const hitboxRequiredFrameDataVersion = '1.6.0';

const hitboxModuleCredits =
    'Hitbox animations from Ultimate Frame Data (ultimateframedata.com), '
    'converted to WebP. Images of the game belong to Nintendo.';

class HitboxModule {
  HitboxModule(this.manifest, this.contents, this.images, this.problems);

  final Map<String, Object?> manifest;

  /// Content file text by its path in the module.
  final Map<String, String> contents;

  /// Source file path by its path in the module.
  final Map<String, String> images;

  /// Things left out, to report.
  final List<String> problems;
}

/// Builds the module, which [requires] the module defining [page], at
/// [requiredVersion] or later: it's only blocks added into that page's
/// groups. [files] lists each unit's converted file names (such as
/// `f-smash-2.webp`), [pages] is each unit's frame-data page text, and
/// [indexes] is each unit's `index.json` text (see `hitboxIndexOf`), which says
/// what move and caption each file has. [sourceOf] gives a file's real path.
/// [imageProblem] says what is wrong with a file, or null, and a file with a
/// problem, or with no index entry, is left out.
HitboxModule buildHitboxModule({
  required Map<String, List<String>> files,
  required Map<String, String> pages,
  required Map<String, String> indexes,
  required String game,
  required String requires,
  required String requiredVersion,
  required String category,
  required String page,
  required String Function(String unit, String file) sourceOf,
  String? Function(String unit, String file)? imageProblem,
}) {
  final problems = <String>[];
  final contents = <String, String>{};
  final images = <String, String>{};
  final entries = <Map<String, String>>[];

  for (final unit in files.keys.toList()..sort()) {
    final names = files[unit]!.where((n) => n.endsWith('.webp')).toList();
    if (names.isEmpty) continue;
    final text = pages[unit];
    if (text == null) {
      problems.add('$unit: no frame-data page, ${names.length} images skipped');
      continue;
    }
    final indexText = indexes[unit];
    if (indexText == null) {
      problems.add('$unit: no index.json, ${names.length} images skipped');
      continue;
    }
    final titles = <String, String>{};
    for (final block in (jsonDecode(text) as Map)['blocks'] as List) {
      if (block case {'type': 'group', 'id': final String id}) {
        titles[id] = (block['title'] as String?) ?? id;
      }
    }
    final byFile = <String, Map<String, dynamic>>{};
    final order = <String>[];
    for (final item in jsonDecode(indexText) as List) {
      final entry = item as Map<String, dynamic>;
      final file = entry['file'] as String;
      if (byFile.containsKey(file)) {
        problems.add('$unit/$file: listed twice in index.json, first one kept');
        continue;
      }
      byFile[file] = entry;
      order.add(file);
    }
    for (final name in names) {
      if (!byFile.containsKey(name)) {
        problems.add('$unit/$name: not in index.json, left out');
      }
    }

    final byMove = <String, List<Map<String, Object?>>>{};
    for (final name in order) {
      if (!names.contains(name)) {
        problems.add('$unit/$name: in index.json but not on disk, left out');
        continue;
      }
      final entry = byFile[name]!;
      final move = entry['move'] as String;
      if (!titles.containsKey(move)) {
        problems.add(
          '$unit/$name: no move on the page has the ID $move, left out',
        );
        continue;
      }
      final bad = imageProblem?.call(unit, name);
      if (bad != null) {
        problems.add('$unit/$name: $bad, left out');
        continue;
      }
      final stem = name.substring(0, name.length - '.webp'.length);
      final label = entry['label'] as String?;
      (byMove[move] ??= []).add({
        'type': 'image',
        'id': stem,
        'src': 'images/$unit/$name',
        'alt': '${titles[move]} hitboxes',
        if (label != null && label.isNotEmpty) 'caption': label,
      });
      images['images/$unit/$name'] = sourceOf(unit, name);
    }
    if (byMove.isEmpty) continue;

    final into = <String, Object?>{
      for (final move in byMove.keys.toList()..sort()) move: byMove[move],
    };
    final file = 'content/$unit.json';
    contents[file] = const JsonEncoder.withIndent(
      ' ',
    ).convert({'into': into, 'end': <Object?>[]});
    entries.add({
      'category': category,
      'unit': unit,
      'page': page,
      'file': file,
    });
  }

  return HitboxModule(
    {
      'formatVersion': 3,
      'id': hitboxModuleId,
      'game': game,
      'name': 'Hitbox animations',
      'version': hitboxModuleVersion,
      'credits': hitboxModuleCredits,
      'requires': [
        {'module': requires, 'minVersion': requiredVersion},
      ],
      'extends': {'content': entries},
    },
    contents,
    images,
    problems,
  );
}
