# The Smash pack

Moved here from the app's `docs/plan.md` (item 357). Paths are from this repo's root. `ultimateGame.json`, `frameData.json`, and `frameData-1.1.1.json` are in `smash/assets/`; the art and hitbox originals are in `.smash_art/` and `.smash_hitboxes/` (git-ignored).


The Smash pack is built by a script from the data in `smash/assets/`.

Known state of that data:

- `ultimateGame.json` has 89 roster entries and says version 13.0.3.
- `frameData.json` was last changed in March 2021, labelled for game version 10.1.0. It has no Kazuya or Sora.
- No 13.0.5 data was found in the git history of either repo.
- Three frame data keys contain HTML escapes, such as `mr game &amp; watch`. The 5.0.0 data had a lowercase `r o b` key and three unnamed rows. The script should validate all of this.
- `gameVersion` should only be set once the data has been checked against that patch.
- No tool for gathering this data is in either repo. The only written process is an 11-step manual spreadsheet conversion in the 5.0.0 `characterData.dart`, and it was removed by 11.0.1. The new build script should replace it and be kept in version control.

## Fighter stats

`smash/attributes.json` holds fighter stats beyond `ultimateGame.json`, by unit ID, converted from `https://ultimateframedata.com/stats` with the date read and the page's hash. The conversion was done by hand from one static page, so no script fetches it.

## Frame data source

The newest source found is a public Google Sheet titled "Super Smash Bros. Ultimate Patch 13.1 Frame Data": `https://docs.google.com/spreadsheets/d/16fmsoqDoQaR1eteVk2uuzIH2DB4iQHVrqiG8VRbRA7Q/edit`. Checked in November 2026:

- It downloads without signing in, by replacing `/edit` with `/export?format=xlsx`, so the build script can read it directly.
- It has every fighter through Sora, including Kazuya.
- Its notes say: "This data is free to use or repurpose however you like. No need to ask me first." That covers this data, not game images.
- The title is its only patch label, and it says 13.1, not 13.0.5. Confirm which game version it matches before setting `gameVersion`.

The build script has to handle these quirks:

- `GlossaryNotes` isn't a fighter, and the sheet has 12 different column layouts across its tabs.
- Echo fighters share tabs, such as `13 - PeachDaisy`.
- Kirby's copy abilities and Shulk's arts have separate tabs.
- Tab names are inconsistent, such as `74- Terry` and `33- Squirtle`.
- Some tabs start with note rows, and cells can contain line breaks.
- Move names aren't guaranteed to be unique or to stay the same between sheet versions, but content IDs must be. Keep a checked-in map from moves to IDs, and report any move the script can't match instead of generating a new ID silently.

The sheet can change at any time, so store the converted output with the download date and a hash of the source. Review the differences before publishing a new pack.

The old app's last build, version 1.1.1 build 3053, has a newer `frameData.json` than `smash/assets/`. It adds Kazuya and Sora, fixes the `&amp;` in three names, and changes moves for about 30 fighters. The owner has the build as a `.apks` file, and the Flutter assets are in `base.apk` under `assets/flutter_assets/`. Compare it with the sheet when choosing a source.

## Art sources

The Smash pack's art is fetched by `dart run smash/fetchArt.dart`, run by hand, never in a build or test. Fighters come from the official site (smashbros.com) wherever it shows one fighter; the grouped ones (Squirtle, Ivysaur, Charizard, the Miis, Pyra, Mythra) and all stages come from SmashWiki's image host. Costume exceptions: Min Min costume 2, Steve the Enderman (8), Inkling the purple schoolgirl (7); everyone else is default. The fetcher never calls ssbwiki's `api.php` (its robots.txt disallows it), pauses 1.5 s between requests, and checks magic bytes because a missing wiki file returns HTTP 200. Originals and converted copies stay in `.smash_art/`, which is git-ignored. A unit whose art fails to fetch keeps its old art.

## Long term: hitbox GIFs and data from Ultimate Frame Data

The owner may later want the hitbox GIFs and data from `https://ultimateframedata.com/smash`. This comes after parity. The media was fetched on 2026-11-11 by `dart run smash/fetchHitboxes.dart` (2026-11-11: 3,463 requests for 89 fighter pages and 3,354 images, 2 of which, `Shoto4Shieldbreaker.gif` for Kazuya and `PitGuardianOrbitarsAerial.gif` for Dark Pit, are 404 and missing on the site itself; 3,344 images were converted and matched to our moves, and the other 10 belong to moves left out. The converted GIFs and PNGs total 5.34 GB and their WebP files 1.17 GB, about 22%. The largest file is `king-dedede/super-dedede-jump-1.webp` at 2.6 MB, and nothing is over the app's limits of 20 MB, 8192 px, or 300 frames. 54 moves with images are left out on purpose, mapped to `null` in `hitboxMoves.json`: combined shots that cover several of our rows, such as Hero's Zap/Zapple/Kazap, material variants of Steve's air attacks, Ken and Ryu's heavy tilts and focus attacks, and extras we have no row for, such as Robin's thrown items. The `misc` section is skipped too). It is run by hand, never in a build or test; it pauses 2 s between every request, makes one at a time, keeps pages and images in the git-ignored `.smash_hitboxes/originals/` (the source of truth, never fetched twice), and converts to animated WebP at quality 80 in `.smash_hitboxes/out/`. `hitboxSlugs.json` and `hitboxMoves.json` map UFD's slugs and move names to our unit and move IDs. Item 210 puts the images into a pack. The first look at the site was in November 2026, using three pages and five file-size requests:

- **Coverage:** it has pages for the whole roster, including Kazuya and Sora.
- **Structure:** the HTML is clean and consistent, with classes such as `movename`, `startup`, and `basedamage`, so parsing it is straightforward. It also has `activeframes` and `endlag`, which aren't in the sheet's usual columns and suit a `timeline` block.
- **Size:** Mario has about 40 GIFs, and five sampled GIFs averaged about 1.6 MB. That suggests about 70 MB per fighter and several GB for the roster. This is a rough estimate.
- **Rights:** the GIFs are hitbox visualisations of Nintendo's game, so the site's owner likely has a limited ownership claim, and the underlying rights risk is Nintendo's, as with the portraits. `robots.txt` allows crawling, and the pages checked state no licence.
- **Ecosystem:** the site runs ads and took real work to build. Asking first is about keeping the community's resources healthy, more than about ownership.

**Before using any of it:**

1. ~~Contact the site's owner as a courtesy.~~ Skipped at the owner's choice on 2026-11-11 ("the images aren't really something they have made"). Credit and a link to the site from the pack are still wanted, to keep the site healthy.
2. If they object, the owner of this project decides what to do. Linking to the site is the default.
3. Crawl slowly, once, and keep a local copy. Pack downloads must never hit their server.

**If it goes ahead:**

- Convert GIFs to a modern format such as short videos or animated WebP, which should be much smaller, with hitbox colours checked after conversion.
- The media ships as an add-on, as described in the app repo's `docs/specs/add-ons.md`: one add-on for all the hitbox animations, installed from a zip file or bundled in a full Smash pack.

Hosting a pack with Nintendo assets carries copyright and takedown risk wherever it lives. The app ships without those assets and stays useful without that pack. The old app credited ssbwiki and Kuroganehammer, and the pack's `credits` field should carry that forward, along with the frame data sheet and its contributors.
