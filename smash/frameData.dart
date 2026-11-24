// Turns the old app's frame data into content pages, one per fighter. See
// "Frame data" in big_brain_notes docs/specs/parity.md.

import 'dart:convert';

/// The source, from the old app's last build, 1.1.1, and its hash, so a
/// change to it is noticed.
const frameDataSource = 'smash/assets/frameData-1.1.1.json';
const frameDataSha256 =
    '8526f00103c3c35e43b5317bae15ec20d05cd7b59ce83ea09488d249b9c54864';

/// What the frame-data module says it comes from.
const frameDataCredits =
    'Frame data as the old Big Brain Notes app had it in its last version, '
    '1.1.1, gathered by the Smash community.';

/// Fighters whose values are split into variants, by the header the source
/// writes after a field's name, with each option's ID and name. Others show
/// as written.
const variantFighters =
    <String, ({String header, List<(String, String)> options})>{
      'joker': (
        header: 'Normal | Arsene',
        options: [('normal', 'Normal'), ('arsene', 'Arsene')],
      ),
      'lucario': (
        header: '0% | 65% | 190%',
        options: [('p0', '0%'), ('p65', '65%'), ('p190', '190%')],
      ),
    };

/// Group colours by what a move's name contains. Later rules win, as in the
/// old app.
const moveColours = [
  ('-air', '#01579b'),
  ('-tilt', '#4a148c'),
  ('jab', '#880e4f'),
  ('rapid finisher', '#880e4f'),
  ('-smash', '#006064'),
  ('grab', '#bf360c'),
  ('throw', '#004d40'),
  ('dodge', '#212121'),
  ('roll', '#212121'),
  ('dir. ad', '#212121'),
];
const defaultMoveColour = '#263238';

String colourOf(String move) {
  final name = move.toLowerCase();
  var colour = defaultMoveColour;
  for (final (part, value) in moveColours) {
    if (name.contains(part)) colour = value;
  }
  return colour;
}

final _notId = RegExp(r'[^a-z0-9]+');

/// An ID made from a move's name, such as `f-tilt`.
String moveIdOf(String name) => name
    .toLowerCase()
    .replaceAll(_notId, '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// A move's key in the checked-in map: its name, trimmed, with `#2` and on
/// for later moves of the same name, which the source does have.
List<String> moveKeysOf(List<Map<String, dynamic>> moves) {
  final seen = <String, int>{};
  return [
    for (final move in moves)
      () {
        final name = (move['name'] as String? ?? '').trim();
        final count = seen[name] = (seen[name] ?? 0) + 1;
        return count == 1 ? name : '$name#$count';
      }(),
  ];
}

class FrameDataResult {
  FrameDataResult(
    this.files,
    this.pages,
    this.moveIds,
    this.problems,
    this.errors,
  );

  /// Content files by their path in the pack.
  final Map<String, String> files;

  /// Each fighter's content file, by unit ID.
  final Map<String, String> pages;

  /// The move map, with any moves it lacked added, for `--update-move-ids`.
  final Map<String, Map<String, String>> moveIds;

  /// Things to check, which still leave usable pages.
  final List<String> problems;

  /// Things that stop the pack being written, such as a move with no ID.
  final List<String> errors;
}

final _whitespace = RegExp(r'\s+');

String _clean(Object? value) =>
    value.toString().replaceAll(_whitespace, ' ').trim();

/// Builds the pages. [unitIdOf] gives a fighter's unit ID from its name in
/// the frame data, or null. [moveIds] is the checked-in map. With [update],
/// moves the map lacks get new IDs instead of being errors.
FrameDataResult buildFrameData(
  Map<String, dynamic> frames,
  String? Function(String fighter) unitIdOf,
  Map<String, Map<String, String>> moveIds, {
  bool update = false,
  String label = 'Frame data from the old app\'s last version, 1.1.1.',
}) {
  final files = <String, String>{};
  final pages = <String, String>{};
  final problems = <String>[];
  final errors = <String>[];
  final map = {
    for (final MapEntry(:key, :value) in moveIds.entries) key: {...value},
  };

  frames.forEach((fighter, raw) {
    final unit = unitIdOf(fighter);
    if (unit == null) {
      errors.add('$fighter: no unit with that name');
      return;
    }
    var moves = [
      for (final move in raw as List<dynamic>) move as Map<String, dynamic>,
    ];
    // A first row with no name whose values are all short is the source's
    // real column names, for columns it named badly, such as "undefined".
    var renames = const <String, String>{};
    if (moves.isNotEmpty && _isHeaderRow(moves.first)) {
      renames = {
        for (final MapEntry(:key, :value) in moves.first.entries)
          key: _clean(value),
      };
      moves = moves.sublist(1);
    }
    final pageNotes = <Map<String, Object?>>[
      // A whole note written as a column's name shows once, at the top.
      for (final key in {for (final move in moves) ...move.keys})
        if (key.length > 80) {'type': 'text', 'text': _clean(key)},
    ];
    final keys = moveKeysOf(moves);
    final fighterIds = map[unit] ??= {};
    final variants = variantFighters[unit];
    final used = <String>{};
    final groups = <Map<String, Object?>>[];
    for (final (index, move) in moves.indexed) {
      final key = keys[index];
      if (key.isEmpty || key.startsWith('#')) {
        // A row with no name holds facts about the fighter, so it shows at
        // the top of the page rather than being dropped.
        for (final MapEntry(key: column, value: value) in move.entries) {
          if (value == null || _clean(value).isEmpty) continue;
          final name = _clean(
            renames[column] ?? column.split(RegExp(r'\r?\n')).first,
          );
          pageNotes.add({
            'type': 'text',
            'text': '**$name:** ${_clean(value)}',
          });
        }
        problems.add(
          '$fighter: move ${index + 1} has no name, so it shows at the top',
        );
        continue;
      }
      var id = fighterIds[key];
      if (id == null) {
        if (!update) {
          errors.add('$fighter: "$key" has no ID in moveIds.json');
          continue;
        }
        final made = moveIdOf(key.split('#').first);
        final base = made.isEmpty ? 'move' : made;
        id = base;
        for (var n = 2; fighterIds.containsValue(id); n++) {
          id = '$base-$n';
        }
        fighterIds[key] = id!;
      }
      if (!used.add(id)) {
        errors.add('$fighter: "$key" shares the ID "$id" with another move');
        continue;
      }
      final name = _clean(move['name']);
      groups.add({
        'type': 'group',
        'id': id,
        'title': name,
        'color': colourOf(name),
        'collapsed': true,
        'blocks': _blocksOf(
          move,
          variants,
          renames,
          '$fighter: $name',
          problems,
        ),
      });
    }
    final path = 'content/$unit-frames.json';
    files[path] = const JsonEncoder.withIndent(' ').convert({
      'blocks': [
        {'type': 'text', 'text': label},
        if (variants != null)
          {
            'type': 'variants',
            'id': 'variant',
            'options': [
              for (final (id, name) in variants.options)
                {'id': id, 'name': name},
            ],
          },
        ...pageNotes,
        ...groups,
      ],
    });
    pages[unit] = path;
  });
  return FrameDataResult(files, pages, map, problems, errors);
}

bool _isHeaderRow(Map<String, dynamic> row) =>
    (row['name'] as String? ?? '').trim().isEmpty &&
    row.isNotEmpty &&
    row.values.every(
      (v) => v is String && v.trim().isNotEmpty && v.length <= 40,
    );

List<Map<String, Object?>> _blocksOf(
  Map<String, dynamic> move,
  ({String header, List<(String, String)> options})? variants,
  Map<String, String> renames,
  String where,
  List<String> problems,
) {
  final items = <Map<String, Object?>>[];
  final notes = <Map<String, Object?>>[];
  move.forEach((rawKey, value) {
    if (rawKey == 'name' || value == null || _clean(value).isEmpty) return;
    // The source's header row names some columns better than it did, and a
    // long column name, a note, shows once at the top, leaving its values.
    final renamed = renames[rawKey];
    final key = renamed ?? rawKey;
    final lines = key.split(RegExp(r'\r?\n'));
    final name = lines.first.trim();
    final header = lines.skip(1).join(' ').trim();
    if (renamed == null && rawKey.length > 80) {
      notes.add({'type': 'text', 'text': _clean(value)});
      return;
    }
    final shownName = switch (name) {
      'undefined' => 'Other',
      '' => 'Other',
      _ => name,
    };
    if (variants != null && header == variants.header) {
      final parts = _clean(value).split('|').map((p) => p.trim()).toList();
      if (parts.length == variants.options.length) {
        items.add({
          'name': shownName,
          'value': {
            'variants': 'variant',
            'values': {
              for (final (i, (id, _)) in variants.options.indexed) id: parts[i],
            },
          },
        });
        return;
      }
      // One value with no "|" is the same for every variant, and shows as
      // written. Only a split that doesn't fit is worth checking.
      if (parts.length > 1) {
        problems.add('$where: "$shownName" doesn\'t split into each variant');
      }
    }
    items.add({
      'name':
          header.isEmpty
              ? shownName
              : header.startsWith('(')
              ? '$shownName $header'
              : '$shownName ($header)',
      'value': _clean(value),
    });
  });
  return [
    if (items.isNotEmpty) {'type': 'fields', 'items': items},
    ...notes,
  ];
}
