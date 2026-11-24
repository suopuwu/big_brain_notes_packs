// Fetches the Smash pack's art, run by hand: dart run smash/fetchArt.dart
//
// Originals go to .smash_art/originals and converted copies to
// .smash_art/out, which build.dart reads. Nothing here is committed.
// A file already downloaded is not fetched again. If a source fails, it's
// reported and the pack keeps its old art for that unit.
import 'dart:async';
import 'dart:io';

import 'artSources.dart';

const originals = '.smash_art/originals';
const out = '.smash_art/out';
const userAgent = 'big-brain-notes-art-fetch';
const gap = Duration(milliseconds: 1500);

final failures = <String>[];
final client = HttpClient()..userAgent = userAgent;

class Source {
  Source(this.kind, this.id, this.url);
  final String kind; // characters or stages
  final String id;
  final String url;
}

/// png, jpg, or null when the bytes are neither.
String? imageKind(List<int> b) {
  if (b.length > 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47) {
    return 'png';
  }
  if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return 'jpg';
  }
  return null;
}

File? existing(String kind, String id) {
  for (final ext in ['png', 'jpg']) {
    final f = File('$originals/$kind/$id.$ext');
    if (f.existsSync()) return f;
  }
  return null;
}

/// Returns true if it made a request, so the caller can pause.
Future<bool> download(Source source) async {
  if (existing(source.kind, source.id) != null) return false;
  try {
    final request = await client.getUrl(Uri.parse(source.url));
    final response = await request.close();
    final bytes = await response.fold<List<int>>([], (a, b) => a..addAll(b));
    if (response.statusCode != 200) {
      failures.add('${source.id}: HTTP ${response.statusCode} ${source.url}');
      return true;
    }
    final kind = imageKind(bytes);
    if (kind == null) {
      failures.add('${source.id}: not an image ${source.url}');
      return true;
    }
    final target = File('$originals/${source.kind}/${source.id}.$kind');
    target.parent.createSync(recursive: true);
    final temp = File('${target.path}.part')..writeAsBytesSync(bytes);
    temp.renameSync(target.path);
  } on Object catch (e) {
    failures.add('${source.id}: $e ${source.url}');
  }
  return true;
}

Future<ProcessResult> magick(List<String> args) => Process.run('magick', args);

/// The canvas that puts a figure's opaque middle in the centre: [width] is
/// the image's, and the opaque part spans [opaqueLeft] to
/// [opaqueLeft] + [opaqueWidth]. Returns the new width and its left edge
/// in the old image's pixels, negative when it pads on the left. Nothing
/// is ever cropped off. An image with no opaque part keeps its canvas.
({int width, int left}) centredCanvas(
  int width,
  int opaqueLeft,
  int opaqueWidth,
) {
  if (opaqueWidth <= 0) return (width: width, left: 0);
  final middle = opaqueLeft + opaqueWidth / 2;
  final half = (middle > width - middle ? middle : width - middle).ceil();
  return (width: half * 2, left: (middle - half).round());
}

Future<void> convert(Source source) async {
  final input = existing(source.kind, source.id);
  if (input == null) return;
  final target = File('$out/${source.kind}/${source.id}.webp');
  if (target.existsSync()) return;
  target.parent.createSync(recursive: true);
  final temp = '${target.path}.part.webp';
  try {
    final size = await magick([
      'identify',
      '-format',
      '%w %h',
      '${input.path}[0]',
    ]);
    if (size.exitCode != 0) throw StateError('${size.stderr}');
    final dims =
        (size.stdout as String).trim().split(' ').map(int.parse).toList();
    final h = dims[1];
    var canvas = (width: dims[0], left: 0);
    if (source.kind == 'characters') {
      // Centre the figure's opaque part, so tiles that stand it on the bottom
      // edge see it in the middle, wherever the render put it on its canvas.
      final box = await magick([
        '${input.path}[0]',
        '-alpha',
        'extract',
        '-threshold',
        '50%',
        '-format',
        '%@',
        'info:',
      ]);
      if (box.exitCode != 0) throw StateError('${box.stderr}');
      final m = RegExp(
        r'^(\d+)x\d+\+(\d+)\+\d+',
      ).firstMatch((box.stdout as String).trim());
      if (m == null) throw StateError('no opaque box in "${box.stdout}"');
      canvas = centredCanvas(
        dims[0],
        int.parse(m.group(2)!),
        int.parse(m.group(1)!),
      );
    }
    final longest = canvas.width > h ? canvas.width : h;
    final args =
        source.kind == 'characters'
            ? () {
              final side = longest < 1024 ? longest : 1024;
              return [
                input.path,
                '-background',
                'none',
                '-gravity',
                'NorthWest',
                '-extent',
                '${canvas.width}x$h'
                    '${canvas.left < 0 ? canvas.left : '+${canvas.left}'}+0',
                '-resize',
                '${side}x$side',
                '-background',
                'none',
                '-gravity',
                'center',
                '-extent',
                '${side}x$side',
                '-quality',
                '90',
                '-define',
                'webp:alpha-quality=95',
                temp,
              ];
            }()
            : [input.path, '-resize', '1280x720>', '-quality', '88', temp];
    final result = await magick(args);
    if (result.exitCode != 0) throw StateError('${result.stderr}');
    File(temp).renameSync(target.path);
  } on Object catch (e) {
    final leftover = File(temp);
    if (leftover.existsSync()) leftover.deleteSync();
    failures.add('${source.id}: could not convert: $e');
  }
}

Future<void> main() async {
  final check = await Process.run('magick', [
    '-version',
  ]).catchError((_) => ProcessResult(0, 127, '', ''));
  if (check.exitCode != 0) {
    stderr.writeln('ImageMagick (magick) is needed but was not found.');
    exitCode = 1;
    return;
  }

  final sources = [
    for (final e in officialArt.entries)
      Source('characters', e.key, officialArtUrl(e.value.$1, e.value.$2)),
    for (final e in wikiFighterArt.entries)
      Source('characters', e.key, wikiImageUrl(e.value)),
    for (final e in wikiStageArt.entries)
      Source('stages', e.key, wikiImageUrl(e.value)),
  ];

  for (final source in sources) {
    if (await download(source)) await Future<void>.delayed(gap);
    await convert(source);
  }
  client.close();

  stdout.writeln(
    '${sources.length - failures.length} of ${sources.length} done.',
  );
  if (failures.isNotEmpty) {
    stderr.writeln('Failed (the pack keeps the old art for these):');
    failures.forEach(stderr.writeln);
    exitCode = 1;
  }
}
