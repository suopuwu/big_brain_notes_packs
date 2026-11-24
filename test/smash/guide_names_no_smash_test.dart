import 'dart:io';

import 'package:big_brain_notes/ui/screens/HowItWorksScreen.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app's guide stays game-neutral: it never names a unit, category, or
/// game of the Smash pack. (The app's own test checks the general words.)
void main() {
  // Words from the Smash pack's unit IDs that are also plain English, or
  // that the guide may use for the app's own things.
  const everyday = {
    'link',
    'little',
    'mac',
    'game',
    'and',
    'the',
    'of',
    'man',
    'king',
    'hero',
    'fit',
    'trainer',
    'ice',
  };

  test('the guide names no unit, category, or game of the Smash pack', () {
    final ids = RegExp(
      r"'([^']+)':\s*'([a-z0-9-]+)'",
    ).allMatches(File('smash/unitIds.dart').readAsStringSync());
    final words = {
      for (final match in ids)
        for (final word in match.group(2)!.split('-'))
          if (word.length > 2 && !everyday.contains(word)) word,
      'character',
      'characters',
      'player',
      'players',
      'stage',
      'stages',
      'smash',
      'ultimate',
      'nintendo',
      'fighter',
    };
    expect(words, isNotEmpty);

    for (final desktop in [false, true]) {
      final text =
          guideSections(
            desktop: desktop,
          ).expand((s) => [s.title, ...s.paragraphs]).join('\n').toLowerCase();
      final found = {
        for (final word in words)
          if (RegExp('\\b${RegExp.escape(word)}\\b').hasMatch(text)) word,
      };
      expect(found, isEmpty);
    }
  });
}
