import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../smash/hitboxes.dart';
import '../../smash/unitIds.dart';

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

String _move(String name, String hitbox, {String? before}) =>
    '${before ?? ''}<div class="movecontainer">'
    '<div class="hitbox">$hitbox</div>'
    '<div class="movename">\n\t\t$name\n\t\t</div>'
    '<div class="startup">5</div></div>';

String _img(String path) =>
    '<a class="hitboximg" data-featherlight="$path">'
    '<img alt="Hitbox Image" data-src="$path" src="$path"></a>';

void main() {
  test('fighter slugs: with or without a slash, nothing that is not one', () {
    const html = '''
<a href="/mario">Mario</a> <a href="sora">Sora</a> <a href="/mario">again</a>
<a href="/stats">Stats</a> <a href="#popup1">x</a> <a href="#">y</a>
<a href="/favicon-16x16.png">z</a> <a href="https://twitter.com/foo">t</a>
<a href="smashstyle-v5.3j.css">css</a> <a href="/">home</a>''';
    expect(fighterSlugsOf(html), ['mario', 'sora']);
  });

  test('a move reads its name and its one image', () {
    final moves = movesOf(
      _move(
        'Jab 1',
        '* Does not include model scaling *${_img('hitboxes/mario/MarioJab1.gif')}',
      ),
    );
    expect(moves, hasLength(1));
    expect(moves.single.name, 'Jab 1');
    expect(moves.single.images, [
      (label: '', path: 'hitboxes/mario/MarioJab1.gif'),
    ]);
  });

  test('the model scaling note goes whatever its spacing or case', () {
    for (final note in [
      '*Does not include model scaling*',
      '*  does NOT include Model Scaling  *',
      '* Does not have model scaling *',
      '*Has model scaling issues *',
      '* May have model scaling issues *',
      '* No Model Scaling *',
    ]) {
      final moves = movesOf(_move('Jab 1', '$note Up ${_img('/a.gif')}'));
      expect(moves.single.images.single.label, 'Up');
    }
  });

  test('a model scaling note after a word leaves the word, not the comma', () {
    final moves = movesOf(
      _move('Jab 1', 'Hit, * Model Scaling Issues *${_img('/a.gif')}'),
    );
    expect(moves.single.images.single.label, 'Hit');
  });

  test('a move with three images keeps each label, and the no-label ones', () {
    final moves = movesOf(
      _move(
        'Forward Tilt',
        '${_img('hitboxes/mario/MarioFTilt.gif')}\n'
            'Up ${_img('hitboxes/mario/MarioFTiltUp.gif')}\n'
            'Down ${_img('hitboxes/mario/MarioFTiltDown.gif')}',
      ),
    );
    expect([for (final i in moves.single.images) i.label], ['', 'Up', 'Down']);
  });

  test('a landing label and trailing space are tidied', () {
    final moves = movesOf(
      _move(
        'Down Air',
        'Normal${_img('a/DAir.gif')}\n\t Landing${_img('a/DAirLanding.gif')} \n',
      ),
    );
    expect(
      [for (final i in moves.single.images) i.label],
      ['Normal', 'Landing'],
    );
  });

  test('categories follow the most recent heading, and misc is tagged', () {
    final html =
        '<h2 class="movecategory" id="groundattacks">Ground</h2>'
        '${_move('Jab 1', _img('a/J.gif'))}'
        '<h2 class="movecategory" id="misc">Misc</h2>'
        '${_move('Ledge Hang', _img('ledgehangs/Mario Ledgehang.gif'))}';
    final moves = movesOf(html);
    expect([for (final m in moves) m.category], ['groundattacks', 'misc']);
  });

  test('a path with a space stays intact, and a move can have no image', () {
    final moves = movesOf(
      _move('Ledge Hang', _img('ledgehangs/Mario Ledgehang.gif')) +
          _move('Stats', ''),
    );
    expect(moves.first.images.single.path, 'ledgehangs/Mario Ledgehang.gif');
    expect(moves.last.images, isEmpty);
  });

  test('a move name loses its extra whitespace', () {
    final moves = movesOf(_move('Down  B,\n   Fully Charged', ''));
    expect(moves.single.name, 'Down B, Fully Charged');
  });

  group('guessMoveKey', () {
    final mario = {
      for (final k in (_json('smash/moveIds.json')['mario'] as Map).keys)
        k as String: 'x',
    };

    test('maps every UFD-only Mario name to our key', () {
      const expected = {
        'Forward Tilt': 'F-Tilt',
        'Up Tilt': 'U-Tilt',
        'Down Tilt': 'D-Tilt',
        'Forward Smash': 'F-Smash',
        'Up Smash': 'U-Smash',
        'Down Smash': 'D-Smash',
        'Neutral Air': 'N-Air',
        'Forward Air': 'F-Air',
        'Back Air': 'B-Air',
        'Up Air': 'U-Air',
        'Down Air': 'D-Air',
        'Neutral B (Fireball)': 'Fireball',
        'Side B (Cape)': 'Cape',
        'Up B (Super Jump Punch)': 'Super Jump Punch',
        'Down B (F.L.U.D.D.)': 'F.L.U.D.D.',
        'Down B, Fully Charged (F.L.U.D.D.)': 'F.L.U.D.D. (full charge)',
        'Backward Throw': 'Back Throw',
        'Backward Roll': 'Back Roll',
        'Air Dodge, Down': 'Dir. AD (down)',
        'Air Dodge, Diagonally Down': 'Dir. AD (diagonally down)',
        'Air Dodge, Left/Right': 'Dir. AD (left or right)',
        'Air Dodge, Diagonally Up': 'Dir. AD (diagonally up)',
        'Air Dodge, Up': 'Dir. AD (up)',
      };
      for (final e in expected.entries) {
        expect(guessMoveKey(e.key, mario), e.value, reason: e.key);
      }
    });

    test('an exact name matches itself, ignoring case last', () {
      expect(guessMoveKey('Jab 1', mario), 'Jab 1');
      expect(guessMoveKey('dash attack', mario), 'Dash Attack');
    });

    test('a name we have no move for is null', () {
      expect(guessMoveKey('Ledge Hang', mario), isNull);
    });
  });

  test('a single image has no number, several are numbered from 1', () {
    expect(hitboxFileName('mario', 'jab-1', 0, 1), 'jab-1.webp');
    expect(hitboxFileName('mario', 'f-tilt', 0, 3), 'f-tilt-1.webp');
    expect(hitboxFileName('mario', 'f-tilt', 2, 3), 'f-tilt-3.webp');
  });

  test('every slug names a unit, and no unit has two slugs', () {
    final slugs = _json('smash/hitboxSlugs.json');
    final units = unitIds.values.toSet();
    for (final e in slugs.entries) {
      expect(units, contains(e.value), reason: e.key);
    }
    expect(slugs.values.toSet(), hasLength(slugs.length));
  });

  test('every mapped move ID exists for that unit', () {
    final ids = _json('smash/moveIds.json');
    final map = _json('smash/hitboxMoves.json');
    for (final unit in map.entries) {
      final known = (ids[unit.key] as Map<String, dynamic>).values.toSet();
      for (final move in (unit.value as Map<String, dynamic>).entries) {
        if (move.value == null) continue;
        expect(known, contains(move.value), reason: '${unit.key} ${move.key}');
      }
    }
  });

  group('sitePathOf', () {
    test('a leading slash means the site root, so it is dropped', () {
      expect(
        sitePathOf('/hitboxes/olimar/OlimarUAirY.gif'),
        'hitboxes/olimar/OlimarUAirY.gif',
      );
    });

    test('a relative path stays as it is', () {
      expect(
        sitePathOf('hitboxes/mario/MarioJab1.gif'),
        'hitboxes/mario/MarioJab1.gif',
      );
    });

    test('anything that could leave the site folder is refused', () {
      for (final bad in [
        '',
        '/',
        '//evil.com/a.gif',
        '../a.gif',
        '/hitboxes/../../a.gif',
        'https://evil.com/a.gif',
        r'hitboxes\a.gif',
        'hitboxes//a.gif',
      ]) {
        expect(sitePathOf(bad), isNull, reason: bad);
      }
    });
  });

  _indexOnlyTests();

  group('hitboxIndexOf', () {
    final html =
        _move(
          'Forward Tilt',
          '* Does not include model scaling *'
              '${_img('/a.gif')} Up ${_img('/b.gif')}',
        ) +
        _move('Forward Tilt 2', _img('/c.gif')) +
        _move('Odd', _img('/d.gif'));
    final moves = movesOf(html);
    final keys = ['Forward Tilt', 'Forward Tilt 2', 'Odd'];

    test('lists each file with its move, label and site name, in order', () {
      final index = hitboxIndexOf(
        unit: 'bayonetta',
        moves: moves,
        keys: keys,
        map: {'Forward Tilt': 'f-tilt', 'Odd': null},
        exists: (_) => true,
      );
      expect(index, [
        {
          'move': 'f-tilt',
          'file': 'f-tilt-1.webp',
          'label': null,
          'site': 'Forward Tilt',
        },
        {
          'move': 'f-tilt',
          'file': 'f-tilt-2.webp',
          'label': 'Up',
          'site': 'Forward Tilt',
        },
      ]);
    });

    test('a file name wanted twice stays with the first move', () {
      final index = hitboxIndexOf(
        unit: 'bayonetta',
        moves: moves,
        keys: keys,
        map: {'Forward Tilt': 'f-tilt', 'Forward Tilt 2': 'f-tilt-2'},
        exists: (_) => true,
      );
      expect([for (final e in index) e['move']], ['f-tilt', 'f-tilt']);
    });

    test('leaves out files that are not on disk and moves left out', () {
      final index = hitboxIndexOf(
        unit: 'x',
        moves: moves,
        keys: keys,
        map: {'Forward Tilt': 'f-tilt', 'Forward Tilt 2': 'f-tilt-2'},
        exists: (f) => f != 'f-tilt-1.webp',
      );
      expect([for (final e in index) e['file']], ['f-tilt-2.webp']);
    });
  });
}

void _indexOnlyTests() {
  test('--index-only reads only local files and makes no requests', () async {
    final repo = Directory.current.absolute.path;
    final dir = Directory.systemTemp.createTempSync('bbn_index_only');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/smash').createSync(recursive: true);
    for (final f in ['hitboxSlugs', 'moveIds', 'hitboxMoves']) {
      File('$repo/smash/$f.json').copySync('${dir.path}/smash/$f.json');
    }
    final pages = Directory('${dir.path}/.smash_hitboxes/originals/pages')
      ..createSync(recursive: true);
    // fox is linked but has no saved page, so a fetch would be needed.
    File(
      '${pages.path}/index.html',
    ).writeAsStringSync('<a href="/mario">Mario</a> <a href="/fox">Fox</a>');
    File('${pages.path}/mario.html').writeAsStringSync(
      _move('Forward Smash', '${_img('/a.gif')} Late ${_img('/b.gif')}'),
    );
    Directory(
      '${dir.path}/.smash_hitboxes/out/mario',
    ).createSync(recursive: true);
    for (final f in ['f-smash-1.webp', 'f-smash-2.webp']) {
      File('${dir.path}/.smash_hitboxes/out/mario/$f').writeAsBytesSync([0]);
    }

    final result = await Process.run('dart', [
      '$repo/smash/fetchHitboxes.dart',
      '--index-only',
    ], workingDirectory: dir.path);

    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(result.stdout, contains('Requests this run: 0'));
    final index =
        jsonDecode(
              File(
                '${dir.path}/.smash_hitboxes/out/mario/index.json',
              ).readAsStringSync(),
            )
            as List;
    expect(index, [
      {
        'move': 'f-smash',
        'file': 'f-smash-1.webp',
        'label': null,
        'site': 'Forward Smash',
      },
      {
        'move': 'f-smash',
        'file': 'f-smash-2.webp',
        'label': 'Late',
        'site': 'Forward Smash',
      },
    ]);
    expect(
      File('${dir.path}/.smash_hitboxes/originals/pages/fox.html').existsSync(),
      isFalse,
    );
  });
}
