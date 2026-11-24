# Big Brain Notes packs

Game packs for [Big Brain Notes](../big_brain_notes), one folder per pack. The app ships no game's files, so each pack is built here, as a zip, with the app's own pack code. Smash Ultimate (`smash/`) is the first.

This repo needs the app beside it, at `../big_brain_notes`, because it depends on the app's code and checks packs with the app's tools.

## Getting going

```sh
flutter pub get
flutter analyze
flutter test      # nice -n 19 ionice -c3 flutter test --concurrency=... on a shared machine
```

## Building the Smash pack

```sh
dart run smash/build.dart build/smash-ultimate.zip
dart run ../big_brain_notes/tool/pack.dart check build/smash-ultimate.zip
```

The build reads `smash/assets/` (game data and the old app's portraits) and, if they're there, `.smash_art/out` and `.smash_hitboxes/out`. Without the hitboxes it writes the bundle without them and says so loudly. The zip is about 1.1 GB with them.

The fetch tools get the art and the hitbox animations. They're run by hand, rate-limited, and never in a build or test:

```sh
dart run smash/fetchArt.dart
dart run smash/fetchHitboxes.dart
```

Their downloads stay in `.smash_art/` and `.smash_hitboxes/`, which git ignores (about 6.5 GB). More on the sources, the art, and the hitbox notes is in `docs/smash.md`.

## The app's frozen copy of a small bundle

The app's update test reads `test/fixtures/smallSmashUpdate/` in `big_brain_notes`, so the app needs no Smash files. It is written by `smash/smallSmashFixture.dart`, and a test here fails if the tool's output drifts from it:

```sh
dart run smash/smallSmashFixture.dart ../big_brain_notes/test/fixtures/smallSmashUpdate
```

## Install

GitHub strips `bigbrainnotes:` links from rendered Markdown, so these go through a page on GitHub Pages that has the button.

- [Install Smash Ultimate in Big Brain Notes](https://suopuwu.github.io/big_brain_notes_packs/install/?link=https%3A%2F%2Fgithub.com%2Fsuopuwu%2Fbig_brain_notes_packs%2Freleases%2Flatest%2Fdownload%2Fsmash-ultimate.update.json)
- Or paste this into the app's Manage games, Install from a link: `https://github.com/suopuwu/big_brain_notes_packs/releases/latest/download/smash-ultimate.update.json`

Any pack author can use the page: `install/?link=<encoded https link to an update file or zip>`.

### Publishing

Build, then upload `build/smash-ultimate.zip` and `build/smash-ultimate.update.json` to a release with exactly those names. Turn Pages on once, in Settings, Pages, `main` and `/docs`. Update the version shown in `docs/index.html` by hand at each release.

## Copyright and credits

The Smash pack holds Nintendo's art and game data, so it carries takedown risk wherever it is hosted. It never goes in the app, and the zips never go in git. The pack's `credits` thank ssbwiki and Kuroganehammer, Ultimate Frame Data, and the old app's frame data sheet and its contributors. See `docs/smash.md`.

## Adding another pack

Make `<name>/` with its build script and data, and `test/<name>/` for its tests. `flutter test` only finds tests under `test/`. No new pubspec is needed.

## Remote

Never pushed. The owner creates the remote.
