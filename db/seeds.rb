# frozen_string_literal: true

# ==============================================================================
# 1. FACÇÕES, SQUADS & USUÁRIO INICIAL
# ==============================================================================
Faction.create!([
  { name: 'Empire' },
  { name: 'Rebel' },
  { name: 'Mercenary' },
  { name: 'Mandalorians' }
])

faction = Faction.third
Squad.create!(name: 'BOT', color: 'yellow', faction: faction, ai: true, ai_level: 3)
User.create!(email: 'setup@xwsg.com', password: '123456', squad: Squad.first)

# ==============================================================================
# 2. MAPA GALÁCTICO (DIMITRY MORALI GAMBIT - 36 PLANETAS / 9 POR SETOR)
# ==============================================================================
# Offset aplicado sobre dimitry-morali-gambit-36-planetas.json: x + 49, y + 259
# Escala aplicada: +15% (1.15x) ancorada em min_x=52, min_y=149
# Ajuste vertical: y - 99 (Dantooine em y=50)
# Faixa resultante: x (52..1686), y (50..1238)
# Setores (string): 'Oeste' | 'Núcleo' | 'Leste' | 'Sul'

alderaan      = Planet.create!(name: 'Alderaan', sector: 'Oeste', x: 178, y: 1138, credits: 0)
aleen         = Planet.create!(name: 'Aleen', sector: 'Leste', x: 1431, y: 781, credits: 0)
bespin        = Planet.create!(name: 'Bespin', sector: 'Oeste', x: 451, y: 298, credits: 0)
bonadan       = Planet.create!(name: 'Bonadan', sector: 'Leste', x: 1686, y: 594, credits: 0)
concord_dawn  = Planet.create!(name: 'Concord Dawn', sector: 'Núcleo', x: 994, y: 326, credits: 0)
corellia      = Planet.create!(name: 'Corellia', sector: 'Núcleo', x: 844, y: 482, credits: 0)
coruscant     = Planet.create!(name: 'Coruscant', sector: 'Núcleo', x: 741, y: 220, credits: 0)
dagobah       = Planet.create!(name: 'Dagobah', sector: 'Sul', x: 468, y: 1047, credits: 0)
dantooine     = Planet.create!(name: 'Dantooine', sector: 'Núcleo', x: 574, y: 50, credits: 0)
endor         = Planet.create!(name: 'Endor', sector: 'Núcleo', x: 497, y: 542, credits: 0)
felucia       = Planet.create!(name: 'Felucia', sector: 'Leste', x: 1196, y: 274, credits: 0)
fondor        = Planet.create!(name: 'Fondor', sector: 'Sul', x: 864, y: 1178, credits: 0)
geonosis      = Planet.create!(name: 'Geonosis', sector: 'Sul', x: 1100, y: 845, credits: 0)
haruun_kal    = Planet.create!(name: 'Haruun Kal', sector: 'Núcleo', x: 674, y: 649, credits: 0)
hoth          = Planet.create!(name: 'Hoth', sector: 'Oeste', x: 437, y: 708, credits: 0)
ilum          = Planet.create!(name: 'Ilum', sector: 'Oeste', x: 279, y: 157, credits: 0)
kamino        = Planet.create!(name: 'Kamino', sector: 'Leste', x: 1568, y: 967, credits: 0)
kashyyyk      = Planet.create!(name: 'Kashyyyk', sector: 'Leste', x: 1446, y: 401, credits: 0)
kessel        = Planet.create!(name: 'Kessel', sector: 'Núcleo', x: 1190, y: 481, credits: 0)
kintan        = Planet.create!(name: 'Kintan', sector: 'Oeste', x: 76, y: 364, credits: 0)
kothlis       = Planet.create!(name: 'Kothlis', sector: 'Sul', x: 657, y: 1238, credits: 0)
kuat          = Planet.create!(name: 'Kuat', sector: 'Núcleo', x: 1012, y: 655, credits: 0)
mandalore     = Planet.create!(name: 'Mandalore', sector: 'Núcleo', x: 653, y: 403, credits: 0)
mon_calamari  = Planet.create!(name: 'Mon Calamari', sector: 'Leste', x: 1357, y: 117, credits: 0)
mustafar      = Planet.create!(name: 'Mustafar', sector: 'Oeste', x: 273, y: 871, credits: 0)
naboo         = Planet.create!(name: 'Naboo', sector: 'Sul', x: 818, y: 811, credits: 0)
nal_hutta     = Planet.create!(name: 'Nal Hutta', sector: 'Leste', x: 1212, y: 672, credits: 0)
ord_ibanna    = Planet.create!(name: 'Ord Ibanna', sector: 'Sul', x: 614, y: 839, credits: 0)
polis_massa   = Planet.create!(name: 'Polis Massa', sector: 'Oeste', x: 137, y: 655, credits: 0)
rattatak      = Planet.create!(name: 'Rattatak', sector: 'Oeste', x: 282, y: 481, credits: 0)
ryloth        = Planet.create!(name: 'Ryloth', sector: 'Sul', x: 920, y: 987, credits: 0)
sullust       = Planet.create!(name: 'Sullust', sector: 'Leste', x: 1429, y: 612, credits: 0)
tatooine      = Planet.create!(name: 'Tatooine', sector: 'Sul', x: 1257, y: 1077, credits: 0)
terminus      = Planet.create!(name: 'Terminus', sector: 'Leste', x: 1632, y: 288, credits: 0)
utapau        = Planet.create!(name: 'Utapau', sector: 'Sul', x: 675, y: 1026, credits: 0)
yavin_iv      = Planet.create!(name: 'Yavin IV', sector: 'Oeste', x: 52, y: 896, credits: 0)

Route.create!([
  { vector_a: ilum, vector_b: bespin, distance: 1 },
  { vector_a: rattatak, vector_b: endor, distance: 1 },
  { vector_a: rattatak, vector_b: polis_massa, distance: 1 },
  { vector_a: bespin, vector_b: endor, distance: 1 },
  { vector_a: polis_massa, vector_b: hoth, distance: 1 },
  { vector_a: endor, vector_b: hoth, distance: 1 },
  { vector_a: hoth, vector_b: dagobah, distance: 1 },
  { vector_a: mustafar, vector_b: dagobah, distance: 1 },
  { vector_a: coruscant, vector_b: mandalore, distance: 1 },
  { vector_a: coruscant, vector_b: concord_dawn, distance: 1 },
  { vector_a: concord_dawn, vector_b: corellia, distance: 1 },
  { vector_a: mandalore, vector_b: corellia, distance: 1 },
  { vector_a: mandalore, vector_b: haruun_kal, distance: 1 },
  { vector_a: corellia, vector_b: kuat, distance: 1 },
  { vector_a: haruun_kal, vector_b: naboo, distance: 1 },
  { vector_a: felucia, vector_b: mon_calamari, distance: 1 },
  { vector_a: felucia, vector_b: kessel, distance: 1 },
  { vector_a: kessel, vector_b: kashyyyk, distance: 1 },
  { vector_a: kashyyyk, vector_b: bonadan, distance: 1 },
  { vector_a: bonadan, vector_b: kamino, distance: 1 },
  { vector_a: kessel, vector_b: nal_hutta, distance: 1 },
  { vector_a: nal_hutta, vector_b: kamino, distance: 1 },
  { vector_a: ord_ibanna, vector_b: naboo, distance: 1 },
  { vector_a: ord_ibanna, vector_b: utapau, distance: 1 },
  { vector_a: naboo, vector_b: geonosis, distance: 1 },
  { vector_a: geonosis, vector_b: tatooine, distance: 1 },
  { vector_a: geonosis, vector_b: ryloth, distance: 1 },
  { vector_a: utapau, vector_b: ryloth, distance: 1 },
  { vector_a: ryloth, vector_b: tatooine, distance: 1 },
  { vector_a: bespin, vector_b: coruscant, distance: 1 },
  { vector_a: endor, vector_b: mandalore, distance: 1 },
  { vector_a: dagobah, vector_b: utapau, distance: 1 },
  { vector_a: haruun_kal, vector_b: corellia, distance: 1 },
  { vector_a: haruun_kal, vector_b: kuat, distance: 1 },
  { vector_a: haruun_kal, vector_b: ord_ibanna, distance: 1 },
  { vector_a: naboo, vector_b: kuat, distance: 1 },
  { vector_a: concord_dawn, vector_b: felucia, distance: 1 },
  { vector_a: kuat, vector_b: kessel, distance: 1 },
  { vector_a: kessel, vector_b: concord_dawn, distance: 1 },
  { vector_a: nal_hutta, vector_b: tatooine, distance: 1 },
  { vector_a: tatooine, vector_b: kamino, distance: 1 },
  { vector_a: dagobah, vector_b: alderaan, distance: 1 },
  { vector_a: alderaan, vector_b: yavin_iv, distance: 1 },
  { vector_a: ryloth, vector_b: fondor, distance: 1 },
  { vector_a: fondor, vector_b: kothlis, distance: 1 },
  { vector_a: kashyyyk, vector_b: terminus, distance: 1 },
  { vector_a: rattatak, vector_b: kintan, distance: 1 },
  { vector_a: sullust, vector_b: aleen, distance: 1 },
  { vector_a: bonadan, vector_b: sullust, distance: 1 },
  { vector_a: nal_hutta, vector_b: sullust, distance: 1 },
  { vector_a: polis_massa, vector_b: yavin_iv, distance: 1 },
  { vector_a: ilum, vector_b: kintan, distance: 1 },
  { vector_a: mustafar, vector_b: yavin_iv, distance: 1 },
  { vector_a: ilum, vector_b: rattatak, distance: 1 },
  { vector_a: tatooine, vector_b: fondor, distance: 1 },
  { vector_a: dantooine, vector_b: coruscant, distance: 1 },
  { vector_a: hoth, vector_b: ord_ibanna, distance: 1 },
  { vector_a: geonosis, vector_b: nal_hutta, distance: 1 }
])

# ==============================================================================
# 3. CATÁLOGO DE UNIDADES (XWSG 2.0 BALANCED V4)
# ==============================================================================
emp       = ['Empire']
reb       = ['Rebel']
emp_reb   = %w[Empire Rebel]
merc      = ['Mercenary']
mand      = ['Mandalorians']
mand_merc = %w[Mercenary Mandalorians]
all       = %w[Empire Rebel Mercenary Mandalorians]

def seed_unit(factions, attrs)
  unit = Unit.create!(attrs)
  unit.factions = factions
  unit
end

# ------------------------------------------------------------------------------
# 3.1 FACILITIES (type: 'Facility')
# ------------------------------------------------------------------------------
[
  {
    name: 'Platforms', acronym: 'PLT/1', type: 'Facility', terrain: 'Space', factions: all,
    credits: 1400, producing_time: 1, hyperdrive: 0, free_jump: false, shield: 2560, hull: 1216,
    laser_attack: 8, ion_attack: 6, ordnance_attack: 0,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 4, morale: 90,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 1,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Plataforma orbital XQ1 padrão (2560 SBD / 1216 RU, 8 lasers + 6 íons)'
  },
  {
    name: 'Rebel Platform', acronym: 'R/PLT', type: 'Facility', terrain: 'Space', factions: reb,
    credits: 2000, producing_time: 2, hyperdrive: 0, free_jump: false, shield: 3200, hull: 1824,
    laser_attack: 10, ion_attack: 6, ordnance_attack: 4,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 5, morale: 92,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 1,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Plataforma Rebelde / XQ2 (3200 SBD / 1824 RU, 10 lasers + 6 íons + 4 lançadores)'
  },
  {
    name: 'Golan I Station', acronym: 'G/1', type: 'Facility', terrain: 'Space', factions: reb,
    credits: 2400, producing_time: 2, hyperdrive: 0, free_jump: false, shield: 3200, hull: 1520,
    laser_attack: 14, ion_attack: 12, ordnance_attack: 8,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 5, morale: 96,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 1,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Plataforma de defesa planetária Golan I (3200 SBD / 1520 RU, turbolasers + íons + torpedos)'
  },
  {
    name: 'Golan II Station', acronym: 'G/2', type: 'Facility', terrain: 'Space', factions: emp,
    credits: 3200, producing_time: 3, hyperdrive: 0, free_jump: false, shield: 6400, hull: 2272,
    laser_attack: 18, ion_attack: 18, ordnance_attack: 8,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 5, morale: 96,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 1,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Fortaleza orbital intermediária Golan II (6400 SBD / 2272 RU, turbolasers + íons + mísseis)'
  },
  {
    name: 'Golan III Station', acronym: 'G/3', type: 'Facility', terrain: 'Space', factions: emp,
    credits: 3950, producing_time: 3, hyperdrive: 0, free_jump: false, shield: 8000, hull: 3040,
    laser_attack: 22, ion_attack: 24, ordnance_attack: 12,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 5, morale: 100,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 1,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Fortaleza orbital pesada Golan III NovaGun (8000 SBD / 3040 RU, baterias pesadas + torpedos)'
  },
  {
    name: 'Dunaris Rest Platform', acronym: 'DUN', type: 'Facility', terrain: 'Space', factions: merc,
    credits: 1150, producing_time: 1, hyperdrive: 0, free_jump: false, shield: 1600, hull: 1360,
    laser_attack: 8, ion_attack: 2, ordnance_attack: 2,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 4, morale: 82,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 1,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Entreposto comercial armado de Dunari (1600 SBD / 1360 RU, torres laser + íons + mísseis)'
  },
  {
    name: 'Family Repair Yard', acronym: 'FRYD', type: 'Facility', terrain: 'Space', factions: merc,
    credits: 1600, producing_time: 1, hyperdrive: 0, free_jump: false, shield: 1600, hull: 1904,
    laser_attack: 10, ion_attack: 4, ordnance_attack: 4,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 5, morale: 88,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 1,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Doca de reparos RY/2 da Família (1600 SBD / 1904 RU, defesa média de ponto)'
  },
  {
    name: 'Asteroid Hangar', acronym: 'ASTHAN', type: 'Facility', terrain: 'Space', factions: mand,
    credits: 2000, producing_time: 2, hyperdrive: 0, free_jump: false, shield: 2560, hull: 2272,
    laser_attack: 12, ion_attack: 4, ordnance_attack: 8,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 5, morale: 92,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 1,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Base oculta em asteroide Byblos (2560 SBD / 2272 RU, 12 torres turbolaser + íons + mísseis)'
  },
  {
    name: 'Azzameen Fortress Base', acronym: 'AZZ', type: 'Facility', terrain: 'Space', factions: mand,
    credits: 1850, producing_time: 2, hyperdrive: 0, free_jump: false, shield: 1920, hull: 1664,
    laser_attack: 16, ion_attack: 6, ordnance_attack: 8,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 5, morale: 95,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 1,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Base estelar Azzameen AZZ (1920 SBD / 1664 RU, baterias laser + íons + torpedos)'
  }
].each do |data|
  factions = data.delete(:factions)
  seed_unit(factions, data)
end

# ------------------------------------------------------------------------------
# 3.2 CAPITAL SHIPS (type: 'CapitalShip')
# ------------------------------------------------------------------------------
[
  {
    name: 'Corellian Corvette', acronym: 'CRV', type: 'CapitalShip', terrain: 'Space', factions: emp_reb,
    credits: 500, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 640, hull: 400,
    laser_attack: 6, ion_attack: 0, ordnance_attack: 0,
    speed: 50, acceleration: 8, maneuverability: 32, armor_class: 3, morale: 65,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Corveta CR90 (50 MGLT, 640 SBD / 400 RU, 6 turbolasers duplos)'
  },
  {
    name: 'Modified Corvette', acronym: 'M/CRV', type: 'CapitalShip', terrain: 'Space', factions: mand_merc,
    credits: 625, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 800, hull: 456,
    laser_attack: 8, ion_attack: 0, ordnance_attack: 4,
    speed: 52, acceleration: 8, maneuverability: 34, armor_class: 3, morale: 68,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Corveta CR90 reforçada corsária (52 MGLT, 800 SBD / 456 RU, 8 lasers + 4 lançadores)'
  },
  {
    name: 'Nebulon B Frigate', acronym: 'FRG', type: 'CapitalShip', terrain: 'Space', factions: emp_reb,
    credits: 825, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 960, hull: 600,
    laser_attack: 12, ion_attack: 4, ordnance_attack: 0,
    speed: 35, acceleration: 6, maneuverability: 22, armor_class: 3, morale: 72,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Fragata EF76 Nebulon-B (35 MGLT, 960 SBD / 600 RU, 12 turbolasers + 4 íons)'
  },
  {
    name: 'Nebulon B2 Frigate', acronym: 'FRG2', type: 'CapitalShip', terrain: 'Space', factions: emp_reb,
    credits: 1125, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 1280, hull: 760,
    laser_attack: 16, ion_attack: 6, ordnance_attack: 4,
    speed: 38, acceleration: 6, maneuverability: 24, armor_class: 3, morale: 75,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 250, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Fragata modificada Nebulon-B2 (38 MGLT, 1280 SBD / 760 RU, 16 lasers + 6 íons + mísseis)'
  },
  {
    name: 'Dreadnaught', acronym: 'DRD', type: 'CapitalShip', terrain: 'Space', factions: mand_merc,
    credits: 1775, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 2200, hull: 1500,
    laser_attack: 22, ion_attack: 4, ordnance_attack: 0,
    speed: 20, acceleration: 4, maneuverability: 12, armor_class: 4, morale: 75,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 400, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Pesado Dreadnaught (20 MGLT, 2200 SBD / 1500 RU, 22 turbolasers + 4 íons)'
  },
  {
    name: 'Corellian Gunship', acronym: 'GSP', type: 'CapitalShip', terrain: 'Space', factions: reb,
    credits: 575, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 400, hull: 228,
    laser_attack: 6, ion_attack: 0, ordnance_attack: 16,
    speed: 72, acceleration: 10, maneuverability: 45, armor_class: 3, morale: 78,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 150, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Nave de escolta/assalto DP20 (72 MGLT, 400 SBD / 228 RU, 6 lasers + 16 mísseis)'
  },
  {
    name: 'MC40A Light Cruiser', acronym: 'MC40A', type: 'CapitalShip', terrain: 'Space', factions: reb,
    credits: 1475, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 1600, hull: 950,
    laser_attack: 16, ion_attack: 6, ordnance_attack: 8,
    speed: 32, acceleration: 5, maneuverability: 20, armor_class: 4, morale: 78,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 400, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Leve Mon Calamari (32 MGLT, 1600 SBD / 950 RU, lasers + íons + 8 torpedos)'
  },
  {
    name: 'MC80 Liberty Cruiser', acronym: 'MC80L', type: 'CapitalShip', terrain: 'Space', factions: reb,
    credits: 2950, producing_time: 2, hyperdrive: 1, free_jump: true, shield: 3800, hull: 2200,
    laser_attack: 36, ion_attack: 12, ordnance_attack: 6,
    speed: 22, acceleration: 4, maneuverability: 13, armor_class: 4, morale: 85,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 600, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Estelar MC80 Liberty (22 MGLT, 3800 SBD / 2200 RU, 36 lasers + 12 íons + torpedos)'
  },
  {
    name: 'MC80 Reef Home Cruiser', acronym: 'MC80R', type: 'CapitalShip', terrain: 'Space', factions: reb,
    credits: 3175, producing_time: 3, hyperdrive: 1, free_jump: true, shield: 4160, hull: 2280,
    laser_attack: 40, ion_attack: 14, ordnance_attack: 8,
    speed: 22, acceleration: 4, maneuverability: 12, armor_class: 4, morale: 86,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 600, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Estelar MC80 sem asas (22 MGLT, 4160 SBD / 2280 RU, 40 lasers + 14 íons + torpedos)'
  },
  {
    name: 'MC80 HomeOne Cruiser', acronym: 'MC80A', type: 'CapitalShip', terrain: 'Space', factions: reb,
    credits: 5950, producing_time: 4, hyperdrive: 1, free_jump: true, shield: 9600, hull: 5400,
    laser_attack: 75, ion_attack: 25, ordnance_attack: 16,
    speed: 15, acceleration: 3, maneuverability: 8, armor_class: 5, morale: 95,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 600, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Pesado MC80 Home One / Independence (15 MGLT, 9600 SBD / 5400 RU, 75 lasers + 25 íons + 16 torpedos)'
  },
  {
    name: 'Escort Carrier', acronym: 'ESC', type: 'CapitalShip', terrain: 'Space', factions: emp,
    credits: 400, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 360, hull: 228,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 0,
    speed: 15, acceleration: 3, maneuverability: 12, armor_class: 3, morale: 72,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 600, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Porta-caças leve Imperial (15 MGLT, 360 SBD / 228 RU, 4 lasers, transporta esquadrões TIE)'
  },
  {
    name: 'Lancer Frigate', acronym: 'LNC', type: 'CapitalShip', terrain: 'Space', factions: emp,
    credits: 825, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 800, hull: 520,
    laser_attack: 20, ion_attack: 0, ordnance_attack: 0,
    speed: 40, acceleration: 7, maneuverability: 25, armor_class: 3, morale: 75,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Fragata Anti-Caça Lancer (40 MGLT, 800 SBD / 520 RU, 20 canhões laser quádruplos)'
  },
  {
    name: 'Carrack Cruiser', acronym: 'CRK', type: 'CapitalShip', terrain: 'Space', factions: emp,
    credits: 1125, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 1280, hull: 760,
    laser_attack: 18, ion_attack: 4, ordnance_attack: 4,
    speed: 45, acceleration: 7, maneuverability: 26, armor_class: 3, morale: 78,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Leve rápido Carrack (45 MGLT, 1280 SBD / 760 RU, 18 lasers + 4 íons + mísseis)'
  },
  {
    name: 'Strike Cruiser', acronym: 'STRKC', type: 'CapitalShip', terrain: 'Space', factions: emp_reb,
    credits: 1725, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 1920, hull: 1140,
    laser_attack: 24, ion_attack: 6, ordnance_attack: 4,
    speed: 28, acceleration: 5, maneuverability: 18, armor_class: 4, morale: 80,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 400, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Modular Strike (28 MGLT, 1920 SBD / 1140 RU, 24 turbolasers + 6 íons)'
  },
  {
    name: 'Victory Star Destroyer', acronym: 'VSD1', type: 'CapitalShip', terrain: 'Space', factions: emp,
    credits: 2425, producing_time: 2, hyperdrive: 1, free_jump: true, shield: 2880, hull: 1824,
    laser_attack: 30, ion_attack: 8, ordnance_attack: 16,
    speed: 20, acceleration: 4, maneuverability: 12, armor_class: 4, morale: 84,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 400, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Destroyer Estelar Victory I (20 MGLT, 2880 SBD / 1824 RU, 30 lasers + 8 íons + 16 mísseis)'
  },
  {
    name: 'Imperial Star Destroyer', acronym: 'ISD1', type: 'CapitalShip', terrain: 'Space', factions: emp,
    credits: 3475, producing_time: 3, hyperdrive: 1, free_jump: true, shield: 4400, hull: 2800,
    laser_attack: 44, ion_attack: 14, ordnance_attack: 8,
    speed: 18, acceleration: 3, maneuverability: 10, armor_class: 4, morale: 88,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 600, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Destroyer Estelar Imperial I (18 MGLT, 4400 SBD / 2800 RU, 44 turbolasers + 14 íons)'
  },
  {
    name: 'Interdictor', acronym: 'INT', type: 'CapitalShip', terrain: 'Space', factions: emp,
    credits: 2600, producing_time: 2, hyperdrive: 1, free_jump: true, shield: 3400, hull: 2200,
    laser_attack: 24, ion_attack: 12, ordnance_attack: 0,
    speed: 20, acceleration: 4, maneuverability: 12, armor_class: 4, morale: 80,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 600, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Immobilizer 418 (20 MGLT, 3400 SBD / 2200 RU, poços gravitacionais + 24 lasers)'
  },
  {
    name: 'Super Star Destroyer', acronym: 'SSD', type: 'CapitalShip', terrain: 'Space', factions: emp,
    credits: 8450, producing_time: 4, hyperdrive: 1, free_jump: true, shield: 12000, hull: 7500,
    laser_attack: 95, ion_attack: 30, ordnance_attack: 24,
    speed: 12, acceleration: 2, maneuverability: 5, armor_class: 5, morale: 98,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 600, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Executor-class Star Dreadnought (12 MGLT, 12000 SBD / 7500 RU)'
  },
  {
    name: 'Mod Strike Cruiser', acronym: 'M/SC', type: 'CapitalShip', terrain: 'Space', factions: merc,
    credits: 575, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 800, hull: 420,
    laser_attack: 8, ion_attack: 2, ordnance_attack: 0,
    speed: 27, acceleration: 5, maneuverability: 20, armor_class: 3, morale: 60,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Strike Mercenário (27 MGLT, 800 SBD / 420 RU, 8 lasers + 2 íons)'
  },
  {
    name: 'Assault Frigate', acronym: 'AFRG', type: 'CapitalShip', terrain: 'Space', factions: merc,
    credits: 2125, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 2600, hull: 1650,
    laser_attack: 26, ion_attack: 8, ordnance_attack: 6,
    speed: 26, acceleration: 4, maneuverability: 16, armor_class: 4, morale: 74,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 400, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Fragata Pesada Assault Mk I (26 MGLT, 2600 SBD / 1650 RU, 26 lasers + 8 íons + mísseis)'
  },
  {
    name: 'Bulk Cruiser', acronym: 'BLKC', type: 'CapitalShip', terrain: 'Space', factions: merc,
    credits: 1425, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 1600, hull: 1140,
    laser_attack: 16, ion_attack: 4, ordnance_attack: 4,
    speed: 24, acceleration: 4, maneuverability: 15, armor_class: 4, morale: 68,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 400, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador de carga convertido Neutron Star (24 MGLT, 1600 SBD / 1140 RU)'
  },
  {
    name: 'Marauder Corvette', acronym: 'MAR', type: 'CapitalShip', terrain: 'Space', factions: mand,
    credits: 750, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 900, hull: 580,
    laser_attack: 10, ion_attack: 0, ordnance_attack: 8,
    speed: 42, acceleration: 7, maneuverability: 28, armor_class: 3, morale: 62,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 200, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Corveta de Ataque Marauder (42 MGLT, 900 SBD / 580 RU, 10 turbolasers + 8 lançadores)'
  },
  {
    name: 'Vindicator Heavy Cruiser', acronym: 'VND', type: 'CapitalShip', terrain: 'Space', factions: mand,
    credits: 2050, producing_time: 2, hyperdrive: 1, free_jump: true, shield: 2400, hull: 1440,
    laser_attack: 28, ion_attack: 8, ordnance_attack: 4,
    speed: 30, acceleration: 5, maneuverability: 18, armor_class: 4, morale: 78,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 400, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Pesado Enforcer/Vindicator (30 MGLT, 2400 SBD / 1440 RU, 28 lasers + 8 íons)'
  },
  {
    name: 'MC80C ChatNoir Cruiser', acronym: 'MC80C', type: 'CapitalShip', terrain: 'Space', factions: mand,
    credits: 2525, producing_time: 2, hyperdrive: 1, free_jump: true, shield: 3200, hull: 1900,
    laser_attack: 30, ion_attack: 10, ordnance_attack: 6,
    speed: 22, acceleration: 4, maneuverability: 14, armor_class: 4, morale: 76,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 600, influence_ratio: 3,
    groupable: false, carriable: false, armable: false, armory: true,
    description: 'Cruzador Pesado MC80a capturado (22 MGLT, 3200 SBD / 1900 RU, 30 lasers + 10 íons)'
  },
  {
    name: 'Lucrehulk Bedlam', acronym: 'LH-B', type: 'CapitalShip', terrain: 'Space', factions: mand_merc,
    credits: 6400, producing_time: 4, hyperdrive: 1, free_jump: true, shield: 10500, hull: 4200,
    laser_attack: 32, ion_attack: 10, ordnance_attack: 8,
    speed: 11, acceleration: 2, maneuverability: 4, armor_class: 3, morale: 68,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 100, capacity: 600, influence_ratio: 3,
    groupable: true, carriable: false, armable: false, armory: false,
    description: 'Cruzador de controle/suporte Lucrehulk dos Bedlam (altos escudos e grande capacidade, mas menor poder de fogo e casco mais vulnerável)'
  }
].each do |data|
  factions = data.delete(:factions)
  seed_unit(factions, data)
end

# ------------------------------------------------------------------------------
# 3.3 LIGHT TRANSPORTS (type: 'LightTransport')
# ------------------------------------------------------------------------------
[
  {
    name: 'Probe Droid', acronym: 'PRB', type: 'Recon', terrain: 'Space', factions: all,
    credits: 70, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 0, hull: 100,
    laser_attack: 0, ion_attack: 0, ordnance_attack: 0,
    speed: 100, acceleration: 15, maneuverability: 80, armor_class: 1, morale: 100,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 5, capacity: 0, influence_ratio: 0,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Unidade de reconhecimento leve com hyperdrive (100 RU, sem escudo nem armamentos).'
  },
  {
    name: 'Escort Transport', acronym: 'ETR', type: 'LightTransport', terrain: 'Space', factions: reb,
    credits: 300, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 250, hull: 114,
    laser_attack: 6, ion_attack: 2, ordnance_attack: 0,
    speed: 60, acceleration: 8, maneuverability: 42, armor_class: 2, morale: 75,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 20, capacity: 60, influence_ratio: 1,
    groupable: false, carriable: false, armable: true, armory: false,
    description: 'Transporte armado de tropas (60 MGLT, 250 SBD / 114 RU, lasers + íon + 12 ogivas)'
  },
  {
    name: 'YT-1300', acronym: 'CORT', type: 'LightTransport', terrain: 'Space', factions: reb,
    credits: 200, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 120, hull: 76,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 0,
    speed: 88, acceleration: 7, maneuverability: 64, armor_class: 2, morale: 70,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 40, influence_ratio: 1,
    groupable: false, carriable: false, armable: true, armory: false,
    description: 'Cargueiro Corelliano armado padrão (88 MGLT, 120 SBD / 76 RU, torre laser + 8 mísseis)'
  },
  {
    name: 'Stormtrooper Transp', acronym: 'TRN', type: 'LightTransport', terrain: 'Space', factions: emp,
    credits: 220, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 220, hull: 114,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 0,
    speed: 56, acceleration: 7, maneuverability: 40, armor_class: 2, morale: 74,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 15, capacity: 50, influence_ratio: 1,
    groupable: false, carriable: false, armable: true, armory: false,
    description: 'Transporte de assalto Delta DX-9 (56 MGLT, 160 SBD / 114 RU, lasers + 8 torpedos)'
  },
  {
    name: 'Assault Transport', acronym: 'ATR', type: 'LightTransport', terrain: 'Space', factions: emp,
    credits: 280, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 280, hull: 142,
    laser_attack: 4, ion_attack: 2, ordnance_attack: 0,
    speed: 67, acceleration: 7, maneuverability: 52, armor_class: 2, morale: 76,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 40, influence_ratio: 1,
    groupable: false, carriable: false, armable: true, armory: false,
    description: 'Transporte tático pesado Gamma ATR-6 (67 MGLT, 200 SBD / 142 RU, lasers + íons + 10 ogivas)'
  },
  {
    name: 'System Patrol Craft', acronym: 'SPC', type: 'LightTransport', terrain: 'Space', factions: emp,
    credits: 375, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 375, hull: 285,
    laser_attack: 7, ion_attack: 0, ordnance_attack: 0,
    speed: 78, acceleration: 13, maneuverability: 52, armor_class: 2, morale: 78,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 40, influence_ratio: 1,
    groupable: false, carriable: false, armable: true, armory: false,
    description: 'Nave de patrulha pesada IPV-1 (78 MGLT, 400 SBD / 285 RU, 7 lasers + 8 mísseis)'
  },
  {
    name: 'YT-2000', acronym: 'OTANA', type: 'LightTransport', terrain: 'Space', factions: merc,
    credits: 320, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 320, hull: 114,
    laser_attack: 4, ion_attack: 2, ordnance_attack: 0,
    speed: 96, acceleration: 11, maneuverability: 69, armor_class: 2, morale: 75,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 40, influence_ratio: 1,
    groupable: false, carriable: false, armable: true, armory: false,
    description: 'Cargueiro armado Otana (96 MGLT, 320 SBD / 114 RU, torres laser + íons + 16 ogivas)'
  },
  {
    name: 'Muurian Transport', acronym: 'MUTR', type: 'LightTransport', terrain: 'Space', factions: merc,
    credits: 220, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 220, hull: 114,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 0,
    speed: 56, acceleration: 7, maneuverability: 40, armor_class: 2, morale: 68,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 15, capacity: 50, influence_ratio: 1,
    groupable: false, carriable: false, armable: true, armory: false,
    description: 'Transporte armado de mercenários (56 MGLT, 200 SBD / 114 RU, 4 lasers + 8 ogivas)'
  },
  {
    name: 'Escort Shuttle', acronym: 'E/S', type: 'LightTransport', terrain: 'Space', factions: mand,
    credits: 200, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 200, hull: 85,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 0,
    speed: 72, acceleration: 9, maneuverability: 52, armor_class: 2, morale: 74,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 40, influence_ratio: 1,
    groupable: false, carriable: false, armable: true, armory: false,
    description: 'Lançadeira de escolta Delta JV-7 (72 MGLT, 120 SBD / 85 RU, 3 lasers + torre dupla + 8 mísseis)'
  },
  {
    name: 'YT-2400', acronym: 'OUT', type: 'LightTransport', terrain: 'Space', factions: mand,
    credits: 280, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 280, hull: 100,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 0,
    speed: 102, acceleration: 13, maneuverability: 73, armor_class: 2, morale: 78,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 40, influence_ratio: 1,
    groupable: false, carriable: false, armable: true, armory: false,
    description: 'Cargueiro rápido Outrider (102 MGLT, 250 SBD / 100 RU, torres duplas + 12 mísseis)'
  }
].each do |data|
  factions = data.delete(:factions)
  seed_unit(factions, data)
end

# ------------------------------------------------------------------------------
# 3.4 FIGHTERS (types: 'Bomber', 'Fighter', 'Interceptor')
# ------------------------------------------------------------------------------
[
  {
    name: 'A-Wing', acronym: 'A-W', type: 'Interceptor', terrain: 'Space', factions: reb,
    credits: 90, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 50, hull: 14,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 0,
    speed: 120, acceleration: 21, maneuverability: 96, armor_class: 1, morale: 80,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Interceptador de alta velocidade (120 MGLT, 50 SBD / 14 RU, 2 lasers)'
  },
  {
    name: 'X-Wing', acronym: 'X-W', type: 'Fighter', terrain: 'Space', factions: reb,
    credits: 85, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 50, hull: 20,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 0,
    speed: 100, acceleration: 16, maneuverability: 75, armor_class: 1, morale: 80,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Caça multiuso padrão Rebelde (100 MGLT, 50 SBD / 20 RU, 4 lasers)'
  },
  {
    name: 'B-Wing', acronym: 'B-W', type: 'Bomber', terrain: 'Space', factions: reb,
    credits: 125, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 100, hull: 40,
    laser_attack: 3, ion_attack: 3, ordnance_attack: 3,
    speed: 91, acceleration: 14, maneuverability: 65, armor_class: 1, morale: 82,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Caça de assalto pesado (91 MGLT, 100 SBD / 40 RU, lasers + íons + 3 ogivas)'
  },
  {
    name: 'Y-Wing', acronym: 'Y-W', type: 'Bomber', terrain: 'Space', factions: reb,
    credits: 90, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 75, hull: 40,
    laser_attack: 2, ion_attack: 2, ordnance_attack: 2,
    speed: 80, acceleration: 11, maneuverability: 59, armor_class: 1, morale: 75,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Bombardeiro clássico (80 MGLT, 75 SBD / 40 RU, 2 lasers + 2 íons + 2 ogivas)'
  },
  {
    name: 'TIE Fighter', acronym: 'T/F', type: 'Interceptor', terrain: 'Space', factions: emp,
    credits: 35, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 9,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 0,
    speed: 100, acceleration: 20, maneuverability: 96, armor_class: 1, morale: 70,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Caça leve de enxame sem escudo/hyperdrive (100 MGLT, 9 RU, 2 lasers)'
  },
  {
    name: 'TIE Interceptor', acronym: 'T/I', type: 'Interceptor', terrain: 'Space', factions: emp,
    credits: 55, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 16,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 0,
    speed: 111, acceleration: 21, maneuverability: 104, armor_class: 1, morale: 75,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Interceptador de superioridade sem escudo/hyperdrive (111 MGLT, 16 RU, 4 lasers)'
  },
  {
    name: 'TIE Bomber', acronym: 'T/B', type: 'Bomber', terrain: 'Space', factions: emp,
    credits: 45, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 28,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 4,
    speed: 80, acceleration: 14, maneuverability: 62, armor_class: 1, morale: 72,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Bombardeiro padrão Imperial sem escudo/hyperdrive (80 MGLT, 28 RU, 2 lasers + 4 ogivas)'
  },
  {
    name: 'TIE Avenger', acronym: 'T/A', type: 'Interceptor', terrain: 'Space', factions: emp,
    credits: 100, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 40, hull: 14,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 0,
    speed: 133, acceleration: 16, maneuverability: 104, armor_class: 1, morale: 85,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Interceptador avançado com escudo e hyperdrive (133 MGLT, 40 SBD / 14 RU)'
  },
  {
    name: 'TIE Defender', acronym: 'T/D', type: 'Fighter', terrain: 'Space', factions: emp,
    credits: 200, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 100, hull: 20,
    laser_attack: 4, ion_attack: 2, ordnance_attack: 0,
    speed: 144, acceleration: 21, maneuverability: 112, armor_class: 1, morale: 90,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Caça multiuso supremo Imperial (144 MGLT, 100 SBD / 20 RU, lasers + íons)'
  },
  {
    name: 'Assault Gunboat', acronym: 'GUN', type: 'Bomber', terrain: 'Space', factions: emp,
    credits: 115, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 100, hull: 28,
    laser_attack: 2, ion_attack: 2, ordnance_attack: 4,
    speed: 90, acceleration: 20, maneuverability: 78, armor_class: 1, morale: 80,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Bombardeiro pesado Star Wing (90 MGLT, 100 SBD / 28 RU, lasers + íons + 4 ogivas)'
  },
  {
    name: 'Z-95 Headhunter', acronym: 'Z-95', type: 'Interceptor', terrain: 'Space', factions: merc,
    credits: 60, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 20, hull: 14,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 0,
    speed: 100, acceleration: 16, maneuverability: 86, armor_class: 1, morale: 65,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Caça leve ágil (100 MGLT, 20 SBD / 14 RU, 2 lasers)'
  },
  {
    name: 'R-41 Starchaser', acronym: 'R41', type: 'Fighter', terrain: 'Space', factions: merc,
    credits: 75, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 30, hull: 14,
    laser_attack: 2, ion_attack: 2, ordnance_attack: 0,
    speed: 100, acceleration: 16, maneuverability: 75, armor_class: 1, morale: 70,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Caça multiuso corsário (100 MGLT, 30 SBD / 14 RU, 2 lasers + 2 íons)'
  },
  {
    name: 'CloakShape Fighter', acronym: 'CLK', type: 'Fighter', terrain: 'Space', factions: merc,
    credits: 65, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 40, hull: 24,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 0,
    speed: 95, acceleration: 15, maneuverability: 72, armor_class: 1, morale: 68,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Caça resistente da orla exterior (95 MGLT, 40 SBD / 24 RU, 2 lasers)'
  },
  {
    name: 'Skipray Blastboat', acronym: 'S/B', type: 'Bomber', terrain: 'Space', factions: merc,
    credits: 125, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 102, hull: 61,
    laser_attack: 2, ion_attack: 3, ordnance_attack: 3,
    speed: 91, acceleration: 16, maneuverability: 64, armor_class: 1, morale: 75,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Canhoneira/bombardeiro pesado (91 MGLT, 102 SBD / 61 RU, lasers + íons + 3 ogivas)'
  },
  {
    name: 'T-Wing', acronym: 'T-W', type: 'Interceptor', terrain: 'Space', factions: mand,
    credits: 70, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 20, hull: 14,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 0,
    speed: 111, acceleration: 21, maneuverability: 78, armor_class: 1, morale: 75,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Interceptador rápido (111 MGLT, 20 SBD / 14 RU, 2 lasers)'
  },
  {
    name: 'Pursuer', acronym: 'PES', type: 'Fighter', terrain: 'Space', factions: mand,
    credits: 130, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 100, hull: 60,
    laser_attack: 4, ion_attack: 2, ordnance_attack: 0,
    speed: 95, acceleration: 14, maneuverability: 70, armor_class: 1, morale: 80,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Caça pesado MandalMotors Slave II (95 MGLT, 100 SBD / 60 RU, lasers + íon)'
  },
  {
    name: 'Supa Fighter', acronym: 'SUP/F', type: 'Fighter', terrain: 'Space', factions: mand,
    credits: 100, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 80, hull: 38,
    laser_attack: 2, ion_attack: 1, ordnance_attack: 0,
    speed: 89, acceleration: 16, maneuverability: 88, armor_class: 1, morale: 80,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Caça multiuso equilibrado (89 MGLT, 80 SBD / 38 RU, lasers + íon)'
  },
  {
    name: 'StarViper', acronym: 'STV', type: 'Fighter', terrain: 'Space', factions: mand,
    credits: 125, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 100, hull: 35,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 0,
    speed: 120, acceleration: 20, maneuverability: 102, armor_class: 1, morale: 88,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Caça de elite MandalMotors (120 MGLT, 100 SBD / 35 RU, 4 lasers duplos)'
  },
  {
    name: 'Firespray', acronym: 'FRS', type: 'Bomber', terrain: 'Space', factions: mand,
    credits: 115, producing_time: 0, hyperdrive: 1, free_jump: true, shield: 106, hull: 62,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 3,
    speed: 91, acceleration: 16, maneuverability: 72, armor_class: 1, morale: 85,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 10, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: true, armory: false,
    description: 'Patrulha/bombardeiro pesado (91 MGLT, 106 SBD / 62 RU, lasers + 3 ogivas)'
  }
].each do |data|
  factions = data.delete(:factions)
  seed_unit(factions, data)
end

# ------------------------------------------------------------------------------
# 3.5 ARMAMENTS (type: 'Armament')
# ------------------------------------------------------------------------------
[
  {
    name: 'Missiles', acronym: 'M', type: 'Armament', terrain: 'Space', factions: all,
    credits: 5, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 0,
    laser_attack: 0, ion_attack: 0, ordnance_attack: 10,
    speed: 220, acceleration: 0, maneuverability: 60, armor_class: 1, morale: 100,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 0, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: false, armory: false,
    description: '[Warhead/Ordnance] Míssil rápido ideal contra caças (1.0x)'
  },
  {
    name: 'Proton Torpedoes', acronym: 'PT', type: 'Armament', terrain: 'Space', factions: all,
    credits: 12, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 0,
    laser_attack: 0, ion_attack: 0, ordnance_attack: 15,
    speed: 110, acceleration: 0, maneuverability: 30, armor_class: 1, morale: 100,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 0, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: false, armory: false,
    description: '[Warhead/Ordnance] Torpedo padrão contra capitais (1.5x)'
  },
  {
    name: 'Ion Pulse Torpedoes', acronym: 'IPT', type: 'Armament', terrain: 'Space', factions: reb,
    credits: 18, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 0,
    laser_attack: 0, ion_attack: 0, ordnance_attack: 20,
    speed: 130, acceleration: 0, maneuverability: 30, armor_class: 1, morale: 100,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 0, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: false, armory: false,
    description: '[Warhead/Ordnance] Torpedo de ions contra capitais (2.0x)'
  },
  {
    name: 'Missiles + Counter', acronym: 'M+Ct', type: 'Armament', terrain: 'Space', factions: all,
    credits: 7, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 0,
    laser_attack: 0, ion_attack: 0, ordnance_attack: 10,
    speed: 220, acceleration: 0, maneuverability: 60, armor_class: 1, morale: 100,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 0, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: false, armory: false,
    description: '[Warhead/Ordnance/Counter] Míssil rápido ideal contra caças (1.0x) e Defesa contra mísseis guiados (+15 evasão)'
  },
  {
    name: 'Proton Torpedoes + Counter', acronym: 'PT+Ct', type: 'Armament', terrain: 'Space', factions: all,
    credits: 14, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 0,
    laser_attack: 0, ion_attack: 0, ordnance_attack: 15,
    speed: 110, acceleration: 0, maneuverability: 30, armor_class: 1, morale: 100,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 0, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: false, armory: false,
    description: '[Warhead/Ordnance/Counter] Torpedo padrão contra capitais (1.5x) e Defesa contra mísseis guiados (+15 evasão)'
  },
  {
    name: 'Ion Pulse Torpedoes + Counter', acronym: 'IPT+Ct', type: 'Armament', terrain: 'Space', factions: reb,
    credits: 20, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 0,
    laser_attack: 0, ion_attack: 0, ordnance_attack: 20,
    speed: 130, acceleration: 0, maneuverability: 30, armor_class: 1, morale: 100,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 0, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: false, armory: false,
    description: '[Warhead/Ordnance] Torpedo de ions contra capitais (2.0x) e Defesa contra mísseis guiados (+15 evasão)'
  },
  {
    name: 'Counter', acronym: 'Ct', type: 'Armament', terrain: 'Space', factions: all,
    credits: 2, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 0,
    laser_attack: 0, ion_attack: 0, ordnance_attack: 0,
    speed: 0, acceleration: 0, maneuverability: 0, armor_class: 1, morale: 100,
    siege_power: 0, force_power: 0, command_bonus: 0, rank: 0,
    weight: 0, capacity: 0, influence_ratio: 1,
    groupable: true, carriable: true, armable: false, armory: false,
    description: '[Countermeasure] Defesa contra mísseis guiados (+15 evasão)'
  }
].each do |data|
  factions = data.delete(:factions)
  seed_unit(factions, data)
end

# ------------------------------------------------------------------------------
# 3.6 WARRIORS (type: 'Warrior')
# ------------------------------------------------------------------------------
[
  # --- REBELDES ---
  {
    name: 'Jedi Master', acronym: 'JEDM', type: 'Warrior', terrain: 'Ground', factions: reb,
    credits: 725, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 0, hull: 400,
    laser_attack: 22, ion_attack: 0, ordnance_attack: 0,
    speed: 62, acceleration: 16, maneuverability: 94, armor_class: 1, morale: 100,
    siege_power: 6, force_power: 92, command_bonus: 25, rank: 3,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Mestre (Rank 3): Inspiração (+25% moral/defesa às tropas aliadas); bloqueio avançado'
  },
  {
    name: 'Jedi Knight', acronym: 'JEDK', type: 'Warrior', terrain: 'Ground', factions: reb,
    credits: 500, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 0, hull: 300,
    laser_attack: 16, ion_attack: 0, ordnance_attack: 0,
    speed: 60, acceleration: 15, maneuverability: 90, armor_class: 1, morale: 92,
    siege_power: 4, force_power: 72, command_bonus: 15, rank: 2,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Cavaleiro (Rank 2): (+15% moral aliada); ágil contra infantaria e sabotagem'
  },
  {
    name: 'Padawan', acronym: 'PADW', type: 'Warrior', terrain: 'Ground', factions: reb,
    credits: 425, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 0, hull: 200,
    laser_attack: 13, ion_attack: 0, ordnance_attack: 0,
    speed: 58, acceleration: 14, maneuverability: 84, armor_class: 1, morale: 85,
    siege_power: 3, force_power: 60, command_bonus: 10, rank: 1,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Iniciado (Rank 1): (+10% moral aliada); apoio ágil contra infantaria e sabotagem leve'
  },

  # --- IMPÉRIO ---
  {
    name: 'Sith Lord', acronym: 'SITH', type: 'Warrior', terrain: 'Ground', factions: emp,
    credits: 725, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 0, hull: 400,
    laser_attack: 26, ion_attack: 0, ordnance_attack: 0,
    speed: 64, acceleration: 16, maneuverability: 92, armor_class: 1, morale: 100,
    siege_power: 8, force_power: 95, command_bonus: 20, rank: 3,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Mestre (Rank 3): Terror (-20 moral aos inimigos); letal em duelos e sabotagem'
  },
  {
    name: 'Darth', acronym: 'DRTH', type: 'Warrior', terrain: 'Ground', factions: emp,
    credits: 500, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 0, hull: 300,
    laser_attack: 20, ion_attack: 0, ordnance_attack: 0,
    speed: 62, acceleration: 15, maneuverability: 88, armor_class: 1, morale: 92,
    siege_power: 5, force_power: 75, command_bonus: 12, rank: 2,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Executor (Rank 2): Executor Sith (-12 moral aos inimigos); caçador de tropas em solo'
  },
  {
    name: 'Acolyte', acronym: 'ACLT', type: 'Warrior', terrain: 'Ground', factions: emp,
    credits: 425, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 0, hull: 200,
    laser_attack: 17, ion_attack: 0, ordnance_attack: 0,
    speed: 60, acceleration: 14, maneuverability: 82, armor_class: 1, morale: 85,
    siege_power: 4, force_power: 64, command_bonus: 8, rank: 1,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Acólito (Rank 1): Discípulo Sith (-8 moral aos inimigos); agressivo em combate terrestre'
  },

  # --- MERCENÁRIOS ---
  {
    name: 'Bounty Hunter', acronym: 'BNTH', type: 'Warrior', terrain: 'Ground', factions: merc,
    credits: 675, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 0, hull: 400,
    laser_attack: 23, ion_attack: 0, ordnance_attack: 2,
    speed: 62, acceleration: 15, maneuverability: 90, armor_class: 1, morale: 96,
    siege_power: 9, force_power: 80, command_bonus: 15, rank: 3,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Mestre (Rank 3): Caçador de Recompensas com arsenal tático e jetpack; anti-infantaria'
  },
  {
    name: 'Top Smuggler', acronym: 'TPSM', type: 'Warrior', terrain: 'Ground', factions: merc,
    credits: 450, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 0, hull: 300,
    laser_attack: 17, ion_attack: 0, ordnance_attack: 2,
    speed: 60, acceleration: 15, maneuverability: 86, armor_class: 1, morale: 88,
    siege_power: 6, force_power: 58, command_bonus: 8, rank: 2,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Especialista (Rank 2): Cavaleiro Sombrio; infiltração furtiva e bloqueio de instalações'
  },
  {
    name: 'Outlaw', acronym: 'OTLW', type: 'Warrior', terrain: 'Ground', factions: merc,
    credits: 380, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 0, hull: 200,
    laser_attack: 14, ion_attack: 0, ordnance_attack: 1,
    speed: 58, acceleration: 14, maneuverability: 80, armor_class: 1, morale: 82,
    siege_power: 5, force_power: 48, command_bonus: 5, rank: 1,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Fora-da-Lei (Rank 1): Oportunista furtivo; sabotagem rápida e bloqueio de baixo custo'
  },

  # --- MANDALORIANOS ---
  {
    name: 'Mandalor Assassin', acronym: 'MDAS', type: 'Warrior', terrain: 'Ground', factions: mand,
    credits: 725, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 40, hull: 400,
    laser_attack: 18, ion_attack: 0, ordnance_attack: 4,
    speed: 66, acceleration: 17, maneuverability: 90, armor_class: 2, morale: 98,
    siege_power: 9, force_power: 0, command_bonus: 15, rank: 3,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Mestre (Rank 3): Armadura Beskar pura + Jetpack; caçador de Mestres Jedi/Sith e sabotador'
  },
  {
    name: 'True Mandalor', acronym: 'TMDR', type: 'Warrior', terrain: 'Ground', factions: mand,
    credits: 500, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 40, hull: 300,
    laser_attack: 14, ion_attack: 0, ordnance_attack: 2,
    speed: 64, acceleration: 16, maneuverability: 85, armor_class: 2, morale: 90,
    siege_power: 6, force_power: 0, command_bonus: 8, rank: 2,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Veterano (Rank 2): Caçador de Recompensas com arsenal tático e jetpack; anti-infantaria'
  },
  {
    name: 'Foundling', acronym: 'FNDL', type: 'Warrior', terrain: 'Ground', factions: mand,
    credits: 425, producing_time: 1, hyperdrive: 1, free_jump: true, shield: 20, hull: 200,
    laser_attack: 12, ion_attack: 0, ordnance_attack: 1,
    speed: 62, acceleration: 15, maneuverability: 80, armor_class: 2, morale: 84,
    siege_power: 5, force_power: 0, command_bonus: 5, rank: 1,
    weight: 1, capacity: 0, influence_ratio: 5,
    groupable: false, carriable: true, armable: false, armory: false,
    description: 'Iniciado (Rank 1): Beskar leve + arsenal compacto; apoio anti-infantaria e patrulha'
  }
].each do |data|
  factions = data.delete(:factions)
  seed_unit(factions, data)
end

# ------------------------------------------------------------------------------
# 3.7 GROUND ARMIES (types: 'Artillery', 'Infantry')
# ------------------------------------------------------------------------------
[
  {
    name: 'Rebel Trooper', acronym: 'RTRP', type: 'Infantry', terrain: 'Ground', factions: reb,
    credits: 3, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 10,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 0,
    speed: 22, acceleration: 6, maneuverability: 48, armor_class: 1, morale: 65,
    siege_power: 2, force_power: 0, command_bonus: 0, rank: 0,
    weight: 1, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Infantry: Infantaria padrão Rebelde de ocupação e cobertura'
  },
  {
    name: 'Rebel Vanguard', acronym: 'RVNG', type: 'Infantry', terrain: 'Ground', factions: reb,
    credits: 7, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 16,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 3,
    speed: 18, acceleration: 4, maneuverability: 42, armor_class: 2, morale: 72,
    siege_power: 4, force_power: 0, command_bonus: 0, rank: 0,
    weight: 1, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Heavy Unit: Infantaria pesada antiveículo com lança-foguetes'
  },
  {
    name: 'Repulsor Artillery', acronym: 'T2-B', type: 'Artillery', terrain: 'Ground', factions: reb,
    credits: 24, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 35, hull: 55,
    laser_attack: 8, ion_attack: 0, ordnance_attack: 6,
    speed: 42, acceleration: 9, maneuverability: 44, armor_class: 3, morale: 80,
    siege_power: 10, force_power: 0, command_bonus: 0, rank: 0,
    weight: 5, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Artillery: Blindado leve de apoio de fogo com escudo repulsor'
  },
  {
    name: 'Storm Trooper', acronym: 'STRP', type: 'Infantry', terrain: 'Ground', factions: emp,
    credits: 3, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 11,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 0,
    speed: 20, acceleration: 5, maneuverability: 45, armor_class: 1, morale: 68,
    siege_power: 2, force_power: 0, command_bonus: 0, rank: 0,
    weight: 1, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Infantry: Tropa de assalto padrão do Império com armadura plastoide'
  },
  {
    name: 'Dark Trooper', acronym: 'DTRP', type: 'Infantry', terrain: 'Ground', factions: emp,
    credits: 8, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 18,
    laser_attack: 3, ion_attack: 0, ordnance_attack: 3,
    speed: 17, acceleration: 4, maneuverability: 40, armor_class: 2, morale: 75,
    siege_power: 5, force_power: 0, command_bonus: 0, rank: 0,
    weight: 1, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Heavy Unit: Infantaria pesada Imperial com repetidor e mísseis'
  },
  {
    name: 'AT-ST Walker', acronym: 'AT-ST', type: 'Artillery', terrain: 'Ground', factions: emp,
    credits: 25, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 85,
    laser_attack: 10, ion_attack: 0, ordnance_attack: 6,
    speed: 35, acceleration: 7, maneuverability: 35, armor_class: 3, morale: 82,
    siege_power: 11, force_power: 0, command_bonus: 0, rank: 0,
    weight: 5, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Artillery: Walker bípede de fogo pesado e supressão de área'
  },
  {
    name: 'Mercenary Trooper', acronym: 'MTRP', type: 'Infantry', terrain: 'Ground', factions: merc,
    credits: 3, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 10,
    laser_attack: 2, ion_attack: 0, ordnance_attack: 0,
    speed: 21, acceleration: 5, maneuverability: 46, armor_class: 1, morale: 60,
    siege_power: 2, force_power: 0, command_bonus: 0, rank: 0,
    weight: 1, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Infantry: Soldado contratado versátil de linha de frente'
  },
  {
    name: 'Mercenary Bruiser', acronym: 'MBRS', type: 'Infantry', terrain: 'Ground', factions: merc,
    credits: 8, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 0, hull: 17,
    laser_attack: 3, ion_attack: 0, ordnance_attack: 3,
    speed: 18, acceleration: 4, maneuverability: 41, armor_class: 2, morale: 68,
    siege_power: 5, force_power: 0, command_bonus: 0, rank: 0,
    weight: 1, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Heavy Unit: Mercenário blindado com canhão blaster pesado e detonadores'
  },
  {
    name: 'Hailfire Artillery', acronym: 'HLFR', type: 'Artillery', terrain: 'Ground', factions: merc,
    credits: 24, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 15, hull: 60,
    laser_attack: 6, ion_attack: 0, ordnance_attack: 9,
    speed: 48, acceleration: 10, maneuverability: 42, armor_class: 3, morale: 75,
    siege_power: 12, force_power: 0, command_bonus: 0, rank: 0,
    weight: 5, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Artillery: Plataforma móvel de salvas de mísseis de longo alcance'
  },
  {
    name: 'Mandalorian Trooper', acronym: 'MDTR', type: 'Infantry', terrain: 'Ground', factions: mand,
    credits: 6, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 10, hull: 12,
    laser_attack: 3, ion_attack: 0, ordnance_attack: 0,
    speed: 26, acceleration: 7, maneuverability: 54, armor_class: 2, morale: 76,
    siege_power: 3, force_power: 0, command_bonus: 0, rank: 0,
    weight: 1, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Infantry: Guerreiro de clã com armadura leve e propulsor tático'
  },
  {
    name: 'Mandalorian Heavy', acronym: 'MDHV', type: 'Infantry', terrain: 'Ground', factions: mand,
    credits: 11, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 15, hull: 20,
    laser_attack: 4, ion_attack: 0, ordnance_attack: 4,
    speed: 22, acceleration: 5, maneuverability: 46, armor_class: 2, morale: 82,
    siege_power: 6, force_power: 0, command_bonus: 0, rank: 0,
    weight: 1, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Heavy Unit: Especialista em beskar com lança-mísseis e blaster rotativo'
  },
  {
    name: 'Basilisk Artillery', acronym: 'BSLK', type: 'Artillery', terrain: 'Ground', factions: mand,
    credits: 29, producing_time: 0, hyperdrive: 0, free_jump: false, shield: 25, hull: 80,
    laser_attack: 11, ion_attack: 0, ordnance_attack: 7,
    speed: 40, acceleration: 8, maneuverability: 40, armor_class: 3, morale: 86,
    siege_power: 12, force_power: 0, command_bonus: 0, rank: 0,
    weight: 5, capacity: 0, influence_ratio: 10,
    groupable: true, carriable: true, armable: false, armory: false,
    description: 'Artillery: Unidade pesada de bombardeio e assalto planetário'
  }
].each do |data|
  factions = data.delete(:factions)
  seed_unit(factions, data)
end

# ==============================================================================
# 4. CONFIGURAÇÃO INICIAL DA PARTIDA & ADMIN
# ==============================================================================
Setup.create!(
  planet_income_ratio: 20,
  initial_credits: 9000,
  initial_planets: 2,
  initial_wormholes: 3,
  minimum_fleet_for_dominate: 12000,
  minimum_fleet_for_build: 1,
  builder_unit: 'CapitalShip',
  upgrade_cost: 1500,
  ai: true,
  ai_level: 2,
  manual_combats_enabled: true
)

AdminUser.create!(email: 'setup@xwsg.com', password: '123456', password_confirmation: '123456') if Rails.env.development?

# ==============================================================================
# 5. OBJETIVOS DA PARTIDA (36 PLANETAS / 9 POR SETOR / 5 JOGADORES)
# ==============================================================================
# Mantidos em category: 'Militar' para sortear 1 objetivo único por Squad.
# Objetivos com faction preenchida têm prioridade para aquela facção.

emp_faction  = Faction.find_by!(name: 'Empire')
reb_faction  = Faction.find_by!(name: 'Rebel')
merc_faction = Faction.find_by!(name: 'Mercenary')
mand_faction = Faction.find_by!(name: 'Mandalorians')

[
  # --- 1. EXPANSÃO TERRITORIAL (GERAL) ---
  {
    title: 'Expansão Galáctica',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de 11 planetas quaisquer.'
  },
  {
    title: 'Hegemonia Galáctica',
    category: 'Militar',
    faction: nil,
    description: 'Controlar 20 territórios no total, sendo pelo menos 8 espaciais e 8 terrestres.'
  },
  {
    title: 'Nova Ordem Galáctica',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de pelo menos 2 planetas em cada um dos 4 setores (Oeste, Núcleo, Leste e Sul) e de outros 3 planetas adicionais em qualquer setor (total: 11).'
  },
  {
    title: 'Fronteiras do Império',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de 8 planetas e controlar pelo menos 1 domínio (órbita ou solo) em outros 5 planetas diferentes.'
  },

  # --- 2. CONQUISTA DE SETORES (GERAL) ---
  {
    title: 'Soberania do Oeste',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de todo o setor Oeste (Alderaan, Bespin, Hoth, Ilum, Kintan, Mustafar, Polis Massa, Rattatak e Yavin IV) e de outros 2 planetas quaisquer (total: 11).'
  },
  {
    title: 'Soberania do Núcleo',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de todo o setor Núcleo (Concord Dawn, Corellia, Coruscant, Dantooine, Endor, Haruun Kal, Kessel, Kuat e Mandalore) e de outros 2 planetas quaisquer (total: 11).'
  },
  {
    title: 'Soberania do Leste',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de todo o setor Leste (Aleen, Bonadan, Felucia, Kamino, Kashyyyk, Mon Calamari, Nal Hutta, Sullust e Terminus) e de outros 2 planetas quaisquer (total: 11).'
  },
  {
    title: 'Soberania do Sul',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de todo o setor Sul (Dagobah, Fondor, Geonosis, Kothlis, Naboo, Ord Ibanna, Ryloth, Tatooine e Utapau) e de outros 2 planetas quaisquer (total: 11).'
  },

  # --- 3. SUPREMACIA ESPACIAL & TERRESTRE (GERAL) ---
  {
    title: 'Supremacia Naval',
    category: 'Militar',
    faction: nil,
    description: 'Controlar o espaço (órbita) de 13 planetas e o solo de pelo menos 5 planetas.'
  },
  {
    title: 'Bloqueio Galáctico',
    category: 'Militar',
    faction: nil,
    description: 'Controlar o espaço (órbita) de todos os 9 planetas de um setor, além de 4 órbitas em outros setores e 5 solos quaisquer.'
  },
  {
    title: 'Exército de Ocupação',
    category: 'Militar',
    faction: nil,
    description: 'Controlar o solo de 13 planetas e o espaço (órbita) de pelo menos 5 planetas.'
  },
  {
    title: 'Fortaleza Planetária',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de 8 planetas e manter controle terrestre em outros 5 planetas (mesmo sob bloqueio orbital).'
  },

  # --- 4. ESTRATÉGICOS (GERAL) ---
  {
    title: 'Complexo Industrial',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de Kuat, Corellia, Mon Calamari, Geonosis e Kamino, além de outros 4 planetas quaisquer (total: 9).'
  },
  {
    title: 'Poder Político',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de Coruscant, Naboo, Mandalore e Nal Hutta, além de outros 5 planetas quaisquer (total: 9).'
  },
  {
    title: 'Monopólio de Recursos',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de Ilum, Bespin, Kessel, Mustafar e Ord Ibanna, além de outros 4 planetas quaisquer (total: 9).'
  },
  {
    title: 'Senhor da Orla Exterior',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de Tatooine, Ryloth, Nal Hutta, Kessel, Utapau e Felucia, além de outros 3 planetas quaisquer (total: 9).'
  },

  # --- 5. GUERRA & DESAFIOS TÁTICOS (GERAL) ---
  {
    title: 'Guerra em Duas Frentes',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de 4 planetas em um setor, 4 planetas em outro setor e 2 planetas extras em qualquer lugar (total: 10).'
  },
  {
    title: 'Inimigo Jurado',
    category: 'Militar',
    faction: nil,
    description: 'Eliminar completamente um esquadrão adversário sorteado e obter domínio absoluto de pelo menos 7 planetas. (Se outro jogador eliminá-lo primeiro, o objetivo passa a ser domínio absoluto de 11 planetas.)'
  },
  {
    title: 'Flagship Galáctica',
    category: 'Militar',
    faction: nil,
    description: 'Construir ou possuir uma Capital Ship de nível máximo da sua facção estacionada em um planeta sob seu domínio absoluto e obter domínio absoluto de outros 7 planetas (total: 8).'
  },
  {
    title: 'Conselho de Mestres',
    category: 'Militar',
    faction: nil,
    description: 'Manter 2 Warriors de Rank 3 ativos simultaneamente no mapa e obter domínio absoluto de 8 planetas.'
  },
  {
    title: 'Guardião dos Portais',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de todos os planetas que possuam um Wormhole ativo na partida e de outros 5 planetas quaisquer.'
  },
  {
    title: 'Eixo Transversal',
    category: 'Militar',
    faction: nil,
    description: 'Obter domínio absoluto de uma cadeia contínua (conectada por rotas) de 9 planetas atravessando pelo menos 3 setores diferentes.'
  },

  # --- 6. EXCLUSIVOS POR FACÇÃO ---
  {
    title: 'Supressão Imperial',
    category: 'Militar',
    faction: emp_faction,
    description: 'Eliminar todos os esquadrões da Aliança Rebelde OU obter domínio absoluto de 12 planetas.'
  },
  {
    title: 'Restauração da República',
    category: 'Militar',
    faction: reb_faction,
    description: 'Obter domínio absoluto de Coruscant e de outros 9 planetas quaisquer (total: 10).'
  },
  {
    title: 'Rede do Submundo',
    category: 'Militar',
    faction: merc_faction,
    description: 'Obter domínio absoluto de Tatooine, Nal Hutta e Kessel, manter 1 Bounty Hunter (Rank 3) ativo e obter domínio absoluto de outros 5 planetas quaisquer (total: 8).'
  },
  {
    title: 'Ascensão Mandaloriana',
    category: 'Militar',
    faction: mand_faction,
    description: 'Obter domínio absoluto de Mandalore e de outros 9 planetas quaisquer (total: 10).'
  }
].each do |data|
  Objective.find_or_create_by!(title: data[:title]) do |obj|
    obj.category = data[:category]
    obj.faction = data[:faction]
    obj.description = data[:description]
    obj.active = true
  end
end