// The pure parts of fetchHitboxes.dart, so tests can run them without the
// network: reading Ultimate Frame Data's pages and guessing our move names.
// No dependency parses HTML here, since the markup is very regular.

/// One image under a move, with the label written before it ("Landing"), or an
/// empty label when there's none.
typedef UfdImage = ({String label, String path});

class UfdMove {
  UfdMove(this.name, this.category, this.images);

  /// The name as the page shows it, whitespace-collapsed.
  final String name;

  /// The id of the most recent `movecategory` heading, or '' before any.
  final String category;
  final List<UfdImage> images;

  @override
  String toString() => 'UfdMove($name, $category, $images)';
}

/// The fighter slugs the index page links, in page order and without repeats.
/// Only single path parts count, with or without a leading slash. The stats
/// page, the index itself, and anything that looks like a file or an anchor
/// are not fighters.
List<String> fighterSlugsOf(String indexHtml) {
  const notFighters = {'stats', 'smash'};
  final seen = <String>{};
  for (final m in RegExp(r'href="([^"]*)"').allMatches(indexHtml)) {
    final href = m.group(1)!;
    final slug = href.startsWith('/') ? href.substring(1) : href;
    if (slug.isEmpty || notFighters.contains(slug)) continue;
    if (!RegExp(r'^[A-Za-z0-9_]+$').hasMatch(slug)) continue;
    seen.add(slug);
  }
  return seen.toList();
}

String _collapse(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

String _stripTags(String s) => s.replaceAll(RegExp(r'<[^>]*>'), ' ');

/// Every move on a fighter's page, in page order. Moves with no image come
/// back with an empty image list.
List<UfdMove> movesOf(String pageHtml) {
  final categories = [
    for (final m in RegExp(
      r'class="movecategory"\s+id="([^"]*)"',
    ).allMatches(pageHtml))
      (start: m.start, id: m.group(1)!),
  ];
  final starts = [
    for (final m in RegExp(r'<div class="movecontainer">').allMatches(pageHtml))
      m.start,
  ];
  final moves = <UfdMove>[];
  for (final (i, start) in starts.indexed) {
    final end = i + 1 < starts.length ? starts[i + 1] : pageHtml.length;
    final block = pageHtml.substring(start, end);
    final nameMatch = RegExp(
      r'<div class="movename">(.*?)</div>',
      dotAll: true,
    ).firstMatch(block);
    if (nameMatch == null) continue;
    var category = '';
    for (final c in categories) {
      if (c.start < start) category = c.id;
    }
    final images = <UfdImage>[];
    final box = RegExp(
      r'<div class="hitbox">(.*?)</div>',
      dotAll: true,
    ).firstMatch(block);
    if (box != null) {
      final inner = box.group(1)!;
      var from = 0;
      for (final a in RegExp(
        r'<a class="hitboximg" data-featherlight="([^"]*)">.*?</a>',
        dotAll: true,
      ).allMatches(inner)) {
        final before = _collapse(_stripTags(inner.substring(from, a.start)));
        from = a.end;
        images.add((
          label: before
              .replaceAll(_modelScaling, '')
              .trim()
              .replaceFirst(RegExp(r'\s*,$'), ''),
          path: a.group(1)!,
        ));
      }
    }
    moves.add(UfdMove(_collapse(nameMatch.group(1)!), category, images));
  }
  return moves;
}

const _directions = {
  'Forward': 'F',
  'Up': 'U',
  'Down': 'D',
  'Back': 'B',
  'Backward': 'B',
  'Neutral': 'N',
};

/// The first-pass match from a UFD move name to a key of [ourMoves] (the
/// names in moveIds.json), or null. A person checks what it can't match.
String? guessMoveKey(String ufdName, Map<String, String> ourMoves) {
  final name = _collapse(ufdName);
  final candidates = <String>[name];

  final aimed = RegExp(
    r'^(Forward|Up|Down|Back|Backward|Neutral) (Tilt|Smash|Air)$',
  ).firstMatch(name);
  if (aimed != null) {
    candidates.add('${_directions[aimed.group(1)]}-${aimed.group(2)}');
  }

  final special = RegExp(
    r'^(?:Neutral|Side|Up|Down) B(, Fully Charged)? \((.+)\)$',
  ).firstMatch(name);
  if (special != null) {
    final inner = special.group(2)!;
    candidates.add(special.group(1) != null ? '$inner (full charge)' : inner);
  }

  if (name.startsWith('Backward ')) {
    candidates.add('Back ${name.substring('Backward '.length)}');
  }

  final dodge = RegExp(r'^Air Dodge, (.+)$').firstMatch(name);
  if (dodge != null) {
    final dir = dodge.group(1)!;
    candidates.add(
      dir == 'Left/Right'
          ? 'Dir. AD (left or right)'
          : 'Dir. AD (${dir.toLowerCase()})',
    );
  }

  for (final c in candidates) {
    if (ourMoves.containsKey(c)) return c;
  }
  for (final c in candidates) {
    final lower = c.toLowerCase();
    for (final key in ourMoves.keys) {
      if (key.toLowerCase() == lower) return key;
    }
  }
  return null;
}

/// The converted file's name: just the move ID, or numbered from 1 when the
/// move has several images.
String hitboxFileName(String unit, String moveId, int index, int count) =>
    count <= 1 ? '$moveId.webp' : '$moveId-${index + 1}.webp';

/// An image path from a page, as a path under the site root, or null when it
/// looks unsafe. A leading `/` means "from the site root", so it's dropped.
String? sitePathOf(String raw) {
  final path = raw.startsWith('/') ? raw.substring(1) : raw;
  if (path.isEmpty ||
      path.startsWith('/') ||
      path.contains('\\') ||
      path.contains('//') ||
      path.contains(':') ||
      path.split('/').any((part) => part == '..' || part == '.')) {
    return null;
  }
  return path;
}

/// One line of a unit's `index.json`: which of our moves a converted file
/// belongs to, the label UFD wrote before it (or null), and UFD's move name.
/// The add-on builder reads this instead of guessing from file names, which
/// can't tell a move `f-tilt-2` from the second image of `f-tilt`.
List<Map<String, Object?>> hitboxIndexOf({
  required String unit,
  required List<UfdMove> moves,
  required List<String> keys,
  required Map<String, String?> map,
  required bool Function(String file) exists,
}) {
  final index = <Map<String, Object?>>[];
  final claimed = <String>{};
  for (final (i, move) in moves.indexed) {
    if (move.images.isEmpty || move.category == 'misc') continue;
    final id = map[keys[i]];
    if (id == null) continue;
    for (final (n, image) in move.images.indexed) {
      final name = hitboxFileName(unit, id, n, move.images.length);
      // The first move to want a name keeps it, as when converting.
      if (!claimed.add(name) || !exists(name)) continue;
      index.add({
        'move': id,
        'file': name,
        'label': image.label.isEmpty ? null : image.label,
        'site': move.name,
      });
    }
  }
  return index;
}

/// UFD's model scaling notes ("Does not include model scaling", "Has model
/// scaling issues", "No Model Scaling" and kin), with any spacing or case.
final _modelScaling = RegExp(
  r'\*[^*]*model scaling[^*]*\*',
  caseSensitive: false,
);
