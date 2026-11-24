// The Smash pack's permanent unit IDs, by fighter number.
//
// A note's ID is a hash of its unit's ID, so changing one here detaches every
// note on that fighter. Never change or remove an entry. A new fighter gets a
// new one, and a corrected name needs no change, because it's keyed by number.

const unitIds = <String, String>{
  '01': 'mario', // Mario
  '02': 'donkey-kong', // Donkey Kong
  '03': 'link', // Link
  '04': 'samus', // Samus
  '04ᵋ': 'dark-samus', // Dark Samus
  '05': 'yoshi', // Yoshi
  '06': 'kirby', // Kirby
  '07': 'fox', // Fox
  '08': 'pikachu', // Pikachu
  '09': 'luigi', // Luigi
  '10': 'ness', // Ness
  '11': 'captain-falcon', // Captain Falcon
  '12': 'jigglypuff', // Jigglypuff
  '13': 'peach', // Peach
  '13ᵋ': 'daisy', // Daisy
  '14': 'bowser', // Bowser
  '15': 'ice-climbers', // Ice Climbers
  '16': 'sheik', // Sheik
  '17': 'zelda', // Zelda
  '18': 'dr-mario', // Dr Mario
  '19': 'pichu', // Pichu
  '20': 'falco', // Falco
  '21': 'marth', // Marth
  '21ᵋ': 'lucina', // Lucina
  '22': 'young-link', // Young Link
  '23': 'ganondorf', // Ganondorf
  '24': 'mewtwo', // Mewtwo
  '25': 'roy', // Roy
  '25ᵋ': 'chrom', // Chrom
  '26': 'mr-game-watch', // Mr. Game & Watch
  '27': 'meta-knight', // Meta Knight
  '28': 'pit', // Pit
  '28ᵋ': 'dark-pit', // Dark Pit
  '29': 'zero-suit-samus', // Zero Suit Samus
  '30': 'wario', // Wario
  '31': 'snake', // Snake
  '32': 'ike', // Ike
  '33': 'squirtle', // Squirtle
  '34': 'ivysaur', // Ivysaur
  '35': 'charizard', // Charizard
  '36': 'diddy-kong', // Diddy Kong
  '37': 'lucas', // Lucas
  '38': 'sonic', // Sonic
  '39': 'king-dedede', // King Dedede
  '40': 'olimar', // Olimar
  '41': 'lucario', // Lucario
  '42': 'rob', // R.O.B.
  '43': 'toon-link', // Toon Link
  '44': 'wolf', // Wolf
  '45': 'villager', // Villager
  '46': 'mega-man', // Mega Man
  '47': 'wii-fit-trainer', // Wii Fit Trainer
  '48': 'rosalina-luma', // Rosalina & Luma
  '49': 'little-mac', // Little Mac
  '50': 'greninja', // Greninja
  '51': 'mii-brawler', // Mii Brawler
  '53': 'mii-gunner', // Mii Gunner
  '52': 'mii-swordfighter', // Mii Swordfighter
  '54': 'palutena', // Palutena
  '55': 'pac-man', // Pac Man
  '56': 'robin', // Robin
  '57': 'shulk', // Shulk
  '58': 'bowser-jr', // Bowser Jr.
  '59': 'duck-hunt', // Duck Hunt
  '60': 'ryu', // Ryu
  '60ᵋ': 'ken', // Ken
  '61': 'cloud', // Cloud
  '62': 'corrin', // Corrin
  '63': 'bayonetta', // Bayonetta
  '64': 'inkling', // Inkling
  '65': 'ridley', // Ridley
  '66': 'simon', // Simon
  '66ᵋ': 'richter', // Richter
  '67': 'king-k-rool', // King K Rool
  '68': 'isabelle', // Isabelle
  '69': 'incineroar', // Incineroar
  '70': 'piranha-plant', // Piranha Plant
  '71': 'joker', // Joker
  '72': 'hero', // Hero
  '73': 'banjo-kazooie', // Banjo & Kazooie
  '74': 'terry-bogard', // Terry Bogard
  '75': 'byleth', // Byleth
  '76': 'min-min', // Min Min
  '77': 'steve', // Steve
  '78': 'sephiroth', // Sephiroth
  '79': 'pyra', // Pyra
  '80': 'mythra', // Mythra
  '81': 'kazuya', // Kazuya
  '82': 'sora', // Sora
};
