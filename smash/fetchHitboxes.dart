// Fetches Ultimate Frame Data's hitbox images once and matches them to our
// moves, run by hand from the repo root:
//
//   dart run smash/fetchHitboxes.dart [--update-hitbox-moves] [--only mario,fox] [--index-only]
//
// Pages and images go to .smash_hitboxes/originals at their site paths, and
// that local copy is the source of truth: anything already on disk is never
// fetched again, so a second run makes no requests for what it has. Converted
// animated WebP copies go to .smash_hitboxes/out/<unit>/, named by move ID.
// The report goes to stdout and .smash_hitboxes/report.txt. Nothing here is
// committed except hitboxSlugs.json and hitboxMoves.json, and nothing here
// ever runs in a build or a test.
//
// --update-hitbox-moves adds guesses for new move names to hitboxMoves.json
// (UFD move name to our move ID, or null for one we leave out). Anything it
// can't guess is listed in the report, to be filled in by hand.
// Each unit's folder also gets an index.json: for every converted file, our
// move ID, UFD's label and UFD's move name, in page order. The add-on build
// reads it. --index-only rewrites the indexes from the saved pages and the
// files on disk, with no requests and no conversion.
// --only limits a run to the given UFD slugs, for trying it out.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'frameData.dart' show moveKeysOf;
import 'hitboxes.dart';

const site = 'ultimateframedata.com';
const root = '.smash_hitboxes';
const originals = '$root/originals';
const out = '$root/out';
const userAgent = 'big-brain-notes-hitbox-fetch';
const gap = Duration(seconds: 2);

// The app's own limits (lib/data/blobs/imageCheck.dart).
const maxFrames = 300;
const maxSide = 8192;
const maxBytes = 20 * 1000 * 1000;

final failures = <String>[];
final client = HttpClient()..userAgent = userAgent;
var requests = 0;

/// gif, png, webp, jpg, or null when the bytes are none of them.
String? imageKind(List<int> b) {
  bool starts(String s) {
    if (b.length < s.length) return false;
    for (var i = 0; i < s.length; i++) {
      if (b[i] != s.codeUnitAt(i)) return false;
    }
    return true;
  }

  if (starts('GIF8')) return 'gif';
  if (b.length > 8 && b[0] == 0x89 && starts('\x89PNG')) return 'png';
  if (starts('RIFF') &&
      b.length > 12 &&
      String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') {
    return 'webp';
  }
  if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return 'jpg';
  }
  return null;
}

/// Gets [path] from the site into [target] unless it's already there. Returns
/// true if it made a request, so the caller can pause. A failure is recorded
/// and leaves nothing on disk, so a later run tries again.
Future<bool> fetch(
  String path,
  File target,
  bool Function(List<int>) ok,
) async {
  if (target.existsSync()) return false;
  requests++;
  try {
    final request = await client.getUrl(Uri.https(site, '/$path'));
    final response = await request.close();
    final bytes = await response.fold<List<int>>([], (a, b) => a..addAll(b));
    if (response.statusCode != 200) {
      failures.add('$path: HTTP ${response.statusCode}');
    } else if (!ok(bytes)) {
      failures.add('$path: not the kind of file expected');
    } else {
      target.parent.createSync(recursive: true);
      final temp = File('${target.path}.part')..writeAsBytesSync(bytes);
      temp.renameSync(target.path);
    }
  } on Object catch (e) {
    failures.add('$path: $e');
  }
  return true;
}

Future<ProcessResult> magick(List<String> args) => Process.run('magick', args);

/// Converts [input] to [target] unless that's already newer. Returns an
/// over-limit message, or null when it's fine. Never trims a file to fit.
Future<String?> convert(File input, File target, String kind) async {
  final fresh =
      target.existsSync() &&
      !target.lastModifiedSync().isBefore(input.lastModifiedSync());
  if (!fresh) {
    target.parent.createSync(recursive: true);
    final temp = '${target.path}.part.webp';
    try {
      final result = await magick([
        input.path,
        '-coalesce',
        '-quality',
        kind == 'gif' ? '80' : '90',
        '-define',
        'webp:method=6',
        temp,
      ]);
      if (result.exitCode != 0) throw StateError('${result.stderr}');
      File(temp).renameSync(target.path);
    } on Object catch (e) {
      final leftover = File(temp);
      if (leftover.existsSync()) leftover.deleteSync();
      failures.add('${input.path}: could not convert: $e');
      return null;
    }
  }
  final info = await magick(['identify', '-format', '%w %h\n', target.path]);
  if (info.exitCode != 0) {
    failures.add('${target.path}: could not be read back: ${info.stderr}');
    return null;
  }
  final frames =
      (info.stdout as String)
          .trim()
          .split('\n')
          .map((l) => l.split(' ').map(int.parse).toList())
          .toList();
  final side = frames
      .map((f) => f[0] > f[1] ? f[0] : f[1])
      .reduce((a, b) => a > b ? a : b);
  final bytes = target.lengthSync();
  final problems = [
    if (frames.length > maxFrames) '${frames.length} frames',
    if (side > maxSide) 'side $side',
    if (bytes > maxBytes) '$bytes bytes',
  ];
  if (problems.isEmpty) return null;
  target.deleteSync();
  return '${input.path}: over the app limit (${problems.join(', ')}), left out';
}

/// Writes `.smash_hitboxes/out/<unit>/index.json` from what's on disk.
void writeIndex(
  String unit,
  List<UfdMove> moves,
  List<String> keys,
  Map<String, String?> map,
) {
  final entries = hitboxIndexOf(
    unit: unit,
    moves: moves,
    keys: keys,
    map: map,
    exists: (name) => File('$out/$unit/$name').existsSync(),
  );
  if (entries.isEmpty && !Directory('$out/$unit').existsSync()) return;
  Directory('$out/$unit').createSync(recursive: true);
  final temp = File('$out/$unit/index.json.part')..writeAsStringSync(
    '${const JsonEncoder.withIndent(' ').convert(entries)}\n',
  );
  temp.renameSync('$out/$unit/index.json');
}

Map<String, dynamic> readJson(String path) =>
    File(path).existsSync()
        ? jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>
        : <String, dynamic>{};

Future<void> main(List<String> args) async {
  final update = args.contains('--update-hitbox-moves');
  final indexOnly = args.contains('--index-only');
  final onlyAt = args.indexOf('--only');
  final only =
      onlyAt >= 0 && onlyAt + 1 < args.length
          ? args[onlyAt + 1].split(',').toSet()
          : null;

  final check =
      indexOnly
          ? ProcessResult(0, 0, '', '')
          : await Process.run('magick', [
            '-version',
          ]).catchError((_) => ProcessResult(0, 127, '', ''));
  if (check.exitCode != 0) {
    stderr.writeln('ImageMagick (magick) is needed but was not found.');
    exitCode = 1;
    return;
  }

  final slugToUnit = {
    for (final e in readJson('smash/hitboxSlugs.json').entries)
      e.key: e.value as String,
  };
  final moveIds = readJson('smash/moveIds.json');
  final mapFile = File('smash/hitboxMoves.json');
  final moveMap = <String, Map<String, String?>>{
    for (final e in readJson(mapFile.path).entries)
      e.key: {
        for (final m in (e.value as Map<String, dynamic>).entries)
          m.key: m.value as String?,
      },
  };

  final index = File('$originals/pages/index.html');
  if (!indexOnly &&
      await fetch(
        'smash',
        index,
        (b) => utf8.decode(b, allowMalformed: true).contains('href='),
      )) {
    await Future<void>.delayed(gap);
  }
  if (!index.existsSync()) {
    stderr.writeln('The index page could not be fetched.');
    failures.forEach(stderr.writeln);
    exitCode = 1;
    return;
  }

  final report = StringBuffer();
  void say(String line) {
    report.writeln(line);
    stdout.writeln(line);
  }

  var gifBytes = 0;
  var webpBytes = 0;
  var largest = ('', 0);
  var unmatchedTotal = 0;
  final notes = <String>[];

  for (final slug in fighterSlugsOf(index.readAsStringSync())) {
    if (only != null && !only.contains(slug)) continue;
    final unit = slugToUnit[slug];
    if (unit == null) {
      notes.add('$slug: no unit in hitboxSlugs.json');
      continue;
    }
    final page = File('$originals/pages/$slug.html');
    if (!indexOnly &&
        await fetch(
          slug,
          page,
          (b) => utf8.decode(b, allowMalformed: true).contains('movecontainer'),
        )) {
      await Future<void>.delayed(gap);
    }
    if (!page.existsSync()) continue;

    final moves = movesOf(page.readAsStringSync());
    final keys = moveKeysOf([
      for (final m in moves) {'name': m.name},
    ]);
    final ours = {
      for (final e in (moveIds[unit] as Map<String, dynamic>? ?? {}).entries)
        e.key: e.value as String,
    };
    final map = moveMap.putIfAbsent(unit, () => {});

    // Guess for names the map doesn't know yet.
    if (update && !indexOnly) {
      for (final (i, move) in moves.indexed) {
        final key = keys[i];
        if (map.containsKey(key) || move.images.isEmpty) continue;
        if (move.category == 'misc') {
          map[key] = null;
          continue;
        }
        final guess = guessMoveKey(move.name, ours);
        final id = guess == null ? null : ours[guess];
        if (id != null && !map.values.contains(id)) map[key] = id;
      }
    }

    if (indexOnly) {
      writeIndex(unit, moves, keys, map);
      say('$slug ($unit): index written');
      continue;
    }

    var fetched = 0, converted = 0, matched = 0, miscMoves = 0, left = 0;
    final unmatched = <String>[];
    final claimed = <String>{};
    for (final (i, move) in moves.indexed) {
      if (move.images.isEmpty) continue;
      final key = keys[i];
      if (move.category == 'misc') {
        miscMoves++;
        continue;
      }
      final known = map.containsKey(key);
      final id = map[key];
      if (known && id == null) {
        left++;
        continue;
      }
      if (!known) unmatched.add(key);
      for (final (n, image) in move.images.indexed) {
        final sitePath = sitePathOf(image.path);
        if (sitePath == null) {
          failures.add('$slug: odd image path ${image.path}');
          continue;
        }
        final file = File('$originals/$sitePath');
        final kind = sitePath.split('.').last.toLowerCase();
        if (await fetch(sitePath, file, (b) => imageKind(b) != null)) {
          await Future<void>.delayed(gap);
        }
        if (!file.existsSync()) continue;
        fetched++;
        gifBytes += file.lengthSync();
        if (id == null) continue;
        final name = hitboxFileName(unit, id, n, move.images.length);
        if (!claimed.add(name)) {
          notes.add('$unit: $key and an earlier move both want $name');
          continue;
        }
        final target = File('$out/$unit/$name');
        final problem = await convert(file, target, kind);
        if (problem != null) {
          notes.add(problem);
        } else if (target.existsSync()) {
          converted++;
          matched++;
          webpBytes += target.lengthSync();
          if (target.lengthSync() > largest.$2) {
            largest = (target.path, target.lengthSync());
          }
        }
      }
    }
    writeIndex(unit, moves, keys, map);
    unmatchedTotal += unmatched.length;
    say(
      '$slug ($unit): $fetched images on disk, $converted converted, '
      '$matched matched, ${unmatched.length} unmatched, '
      '$left left out on purpose, $miscMoves misc moves skipped',
    );
    for (final u in unmatched) {
      say('  unmatched: $u');
    }
  }

  if (update && !indexOnly) {
    mapFile.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(moveMap)}\n',
    );
  }
  client.close();

  say('');
  say('Requests this run: $requests');
  if (indexOnly) {
    say('Indexes written for the files on disk.');
    if (failures.isNotEmpty) exitCode = 1;
    return;
  }
  say('Original bytes: $gifBytes, WebP bytes: $webpBytes');
  say('Largest file: ${largest.$1} (${largest.$2} bytes)');
  say('Unmatched moves: $unmatchedTotal');
  for (final n in notes) {
    say('Note: $n');
  }
  if (failures.isNotEmpty) {
    say('Failed (a later run tries these again):');
    for (final f in failures) {
      say('  $f');
    }
    exitCode = 1;
  }
  File('$root/report.txt').writeAsStringSync(report.toString());
}
