// Where each Smash unit's art comes from. Keys are pinned unit IDs.

import 'dart:convert';

import 'package:crypto/crypto.dart';

const officialFighterBase = 'https://www.smashbros.com/assets_v2/img/fighter';
const wikiImageBase = 'https://ssb.wiki.gallery/images';

// Fighter folder on the official site, and which costume (1 is the default).
const officialArt = <String, (String, int)>{
  'mario': ('mario', 1), // MARIO
  'donkey-kong': ('donkey_kong', 1), // DONKEY KONG
  'link': ('link', 1), // LINK
  'samus': ('samus', 1), // SAMUS
  'dark-samus': ('dark_samus', 1), // DARK SAMUS
  'yoshi': ('yoshi', 1), // YOSHI
  'kirby': ('kirby', 1), // KIRBY
  'fox': ('fox', 1), // FOX
  'pikachu': ('pikachu', 1), // PIKACHU
  'luigi': ('luigi', 1), // LUIGI
  'ness': ('ness', 1), // NESS
  'captain-falcon': ('captain_falcon', 1), // CAPTAIN FALCON
  'jigglypuff': ('purin', 1), // PURIN
  'peach': ('peach', 1), // PEACH
  'daisy': ('daisy', 1), // DAISY
  'bowser': ('koopa', 1), // KOOPA
  'ice-climbers': ('ice_climber', 1), // ICE CLIMBER
  'sheik': ('sheik', 1), // SHEIK
  'zelda': ('zelda', 1), // ZELDA
  'dr-mario': ('dr_mario', 1), // Dr.MARIO
  'pichu': ('pichu', 1), // PICHU
  'falco': ('falco', 1), // FALCO
  'marth': ('marth', 1), // MARTH
  'lucina': ('lucina', 1), // LUCINA
  'young-link': ('young_link', 1), // YOUNG LINK
  'ganondorf': ('ganondorf', 1), // GANONDORF
  'mewtwo': ('mewtwo', 1), // MEWTWO
  'roy': ('roy', 1), // ROY
  'chrom': ('chrom', 1), // CHROM
  'mr-game-watch': ('mr_game_and_watch', 1), // Mr.GAME & WATCH
  'meta-knight': ('meta_knight', 1), // META KNIGHT
  'pit': ('pit', 1), // PIT
  'dark-pit': ('black_pit', 1), // BLACK PIT
  'zero-suit-samus': ('zero_suit_samus', 1), // ZERO SUIT SAMUS
  'wario': ('wario', 1), // WARIO
  'snake': ('snake', 1), // SNAKE
  'ike': ('ike', 1), // IKE
  'diddy-kong': ('diddy_kong', 1), // DIDDY KONG
  'lucas': ('lucas', 1), // LUCAS
  'sonic': ('sonic', 1), // SONIC
  'king-dedede': ('dedede', 1), // DEDEDE
  'olimar': ('pikmin_and_olimar', 1), // PIKMIN & OLIMAR
  'lucario': ('lucario', 1), // LUCARIO
  'rob': ('robot', 1), // ROBOT
  'toon-link': ('toon_link', 1), // TOON LINK
  'wolf': ('wolf', 1), // WOLF
  'villager': ('murabito', 1), // MURABITO
  'mega-man': ('rockman', 1), // ROCKMAN
  'wii-fit-trainer': ('wii_fit_trainer', 1), // Wii Fit TRAINER
  'rosalina-luma': ('rosetta_and_chiko', 1), // ROSETTA & CHIKO
  'little-mac': ('little_mac', 1), // LITTLE MAC
  'greninja': ('gekkouga', 1), // GEKKOUGA
  'palutena': ('palutena', 1), // PALUTENA
  'pac-man': ('pac_man', 1), // PAC-MAN
  'robin': ('reflet', 1), // REFLET
  'shulk': ('shulk', 1), // SHULK
  'bowser-jr': ('koopa_jr', 1), // KOOPA Jr.
  'duck-hunt': ('duck_hunt', 1), // DUCK HUNT
  'ryu': ('ryu', 1), // RYU
  'ken': ('ken', 1), // KEN
  'cloud': ('cloud', 1), // CLOUD
  'corrin': ('kamui', 1), // KAMUI
  'bayonetta': ('bayonetta', 1), // BAYONETTA
  'inkling': ('inkling', 7), // INKLING
  'ridley': ('ridley', 1), // RIDLEY
  'simon': ('simon', 1), // SIMON
  'richter': ('richter', 1), // RICHTER
  'king-k-rool': ('king_k_rool', 1), // KING K. ROOL
  'isabelle': ('shizue', 1), // ISABELLE
  'incineroar': ('gaogaen', 1), // INCINEROAR
  'piranha-plant': ('packun_flower', 1), // PIRANHA PLANT
  'joker': ('joker', 1), // JOKER
  'hero': ('dq_hero', 1), // HERO
  'banjo-kazooie': ('banjo_and_kazooie', 1), // BANJO & KAZOOIE
  'terry-bogard': ('terry', 1), // TERRY
  'byleth': ('byleth', 1), // BYLETH
  'min-min': ('minmin', 2), // MIN MIN
  'steve': ('steve', 8), // STEVE / ALEX
  'sephiroth': ('sephiroth', 1), // SEPHIROTH
  'kazuya': ('kazuya', 1), // KAZUYA
  'sora': ('sora', 1), // SORA
};

// Fighters the official site only shows as a group.
const wikiFighterArt = <String, String>{
  'squirtle': 'Squirtle SSBU.png',
  'ivysaur': 'Ivysaur SSBU.png',
  'charizard': 'Charizard SSBU.png',
  'mii-brawler': 'Mii Brawler SSBU.png',
  'mii-gunner': 'Mii Gunner SSBU.png',
  'mii-swordfighter': 'Mii Swordfighter SSBU.png',
  'pyra': 'Pyra SSBU.png',
  'mythra': 'Mythra SSBU.png',
};

const wikiStageArt = <String, String>{
  'battlefield': 'SSBU-Battlefield.png',
  'small-battlefield': 'SSBU-Small-Battlefield.jpg',
  'final-destination': 'SSBU-Final Destination.jpg',
  'pokemon-stadium-2': 'SSBU-Pokémon Stadium 2.png',
  'smashville': 'SSBU-Smashville.png',
  'town-and-city': 'SSBU-Town and City.png',
  'hollow-bastion': 'SSBU-Hollow Bastion.jpg',
  'kalos': 'SSBU-Kalos Pokémon League.png',
  'lylat-cruise': 'SSBU-Lylat Cruise.jpg',
  'yoshis-story': "SSBU-Yoshi's Story.png",
};

String officialArtUrl(String folder, int costume) =>
    '$officialFighterBase/$folder/main${costume == 1 ? '' : costume}.png';

/// MediaWiki's path for a file: no API call needed, which robots.txt forbids.
String wikiImageUrl(String name) {
  final file = name.replaceAll(' ', '_');
  final hash = md5.convert(utf8.encode(file)).toString();
  return '$wikiImageBase/${hash[0]}/${hash.substring(0, 2)}/'
      '${Uri.encodeComponent(file)}';
}
