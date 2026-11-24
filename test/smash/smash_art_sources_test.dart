import 'package:flutter_test/flutter_test.dart';

import '../../smash/artSources.dart';
import '../../smash/build.dart';
import '../../smash/fetchArt.dart' show centredCanvas;
import '../../smash/unitIds.dart';

void main() {
  test('official and wiki fighter art cover every unit, none twice', () {
    expect(
      officialArt.keys.toSet().intersection(wikiFighterArt.keys.toSet()),
      isEmpty,
    );
    expect({
      ...officialArt.keys,
      ...wikiFighterArt.keys,
    }, unitIds.values.toSet());
  });

  test('stage art covers exactly the stages', () {
    expect(wikiStageArt.keys.toSet(), {
      for (final (id, _) in tournamentStages) id,
    });
  });

  test('only the owner-chosen costumes are not the default', () {
    final others = {
      for (final e in officialArt.entries)
        if (e.value.$2 != 1) e.key: e.value.$2,
    };
    expect(others, {'inkling': 7, 'steve': 8, 'min-min': 2});
  });

  test('a wiki image URL is built without the API', () {
    expect(
      wikiImageUrl('Mario SSBU.png'),
      'https://ssb.wiki.gallery/images/4/44/Mario_SSBU.png',
    );
  });

  test('official URLs name the costume', () {
    expect(officialArtUrl('mario', 1), endsWith('/mario/main.png'));
    expect(officialArtUrl('inkling', 7), endsWith('/inkling/main7.png'));
  });

  group('centredCanvas', () {
    test('widens on the right for a figure right of centre', () {
      final c = centredCanvas(1000, 600, 200);
      expect((c.width, c.left), (1400, 0));
      expect(700 - c.left, c.width / 2);
    });

    test('pads on the left for a figure left of centre', () {
      final c = centredCanvas(1000, 100, 200);
      expect((c.width, c.left), (1600, -600));
      expect(200 - c.left, c.width / 2);
    });

    test('leaves a centred figure alone', () {
      final c = centredCanvas(1000, 400, 200);
      expect((c.width, c.left), (1000, 0));
    });

    test('leaves an image with no opaque part alone', () {
      final c = centredCanvas(1000, 0, 0);
      expect((c.width, c.left), (1000, 0));
    });

    test('never crops', () {
      for (final (left, w) in [(600, 200), (100, 200), (400, 200), (0, 1000)]) {
        final c = centredCanvas(1000, left, w);
        expect(c.left <= left, isTrue);
        expect(c.left + c.width >= 1000, isTrue);
      }
    });
  });
}
