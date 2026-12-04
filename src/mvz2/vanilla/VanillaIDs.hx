package mvz2.vanilla;

/**
 * Canonical MVZ2 release-0.7 NamespaceIDs matching HeapsPort/res/metas/*.xml across ALL 7 Chapters + Day Prologue:
 *   - Contraptions (Prologue + Ch1-Ch7 + Store Upgrades + Special/Minigame blocks)
 *   - Enemies (All chapter mobs, drowned, spiders, wither skeletons, mutants, special enemies)
 *   - Bosses (All 9 chapter/mid-chapter bosses + sub-entities)
 *   - Armors, Projectiles, Pickups, Carts, Obstacles, Effects
 *   - Areas (all 10 areas), Stages (85 adventure/endless + 13 arcade minigame/boss-revenge + 15 I-Zombie)
 *   - Artifacts (33), Curses (7), Recharges (4), BGMs (50 entries/aliases)
 */
class VanillaIDs {
	// =========================================================================
	// CONTRAPTIONS — Prologue + Chapter 1 Halloween (12)
	// =========================================================================
	public static inline final DISPENSER = "mvz2:dispenser";
	public static inline final FURNACE = "mvz2:furnace";
	public static inline final OBSIDIAN = "mvz2:obsidian";
	public static inline final MINE_TNT = "mvz2:mine_tnt";
	public static inline final SMALL_DISPENSER = "mvz2:small_dispenser";
	public static inline final MOONLIGHT_SENSOR = "mvz2:moonlight_sensor";
	public static inline final GLOWSTONE = "mvz2:glowstone";
	public static inline final PUNCHTON = "mvz2:punchton";
	public static inline final TNT = "mvz2:tnt";
	public static inline final SOUL_FURNACE = "mvz2:soul_furnace";
	public static inline final SILVENSER = "mvz2:silvenser";
	public static inline final MAGICHEST = "mvz2:magichest";

	// =========================================================================
	// CONTRAPTIONS — Chapter 2 Dream (8)
	// =========================================================================
	public static inline final LILY_PAD = "mvz2:lily_pad";
	public static inline final DRIVENSER = "mvz2:drivenser";
	public static inline final GRAVITY_PAD = "mvz2:gravity_pad";
	public static inline final VORTEX_HOPPER = "mvz2:vortex_hopper";
	public static inline final PISTENSER = "mvz2:pistenser";
	public static inline final TOTENSER = "mvz2:totenser";
	public static inline final DREAM_CRYSTAL = "mvz2:dream_crystal";
	public static inline final DREAM_SILK = "mvz2:dream_silk";

	// =========================================================================
	// CONTRAPTIONS — Chapter 3 Castle (9)
	// =========================================================================
	public static inline final WOODEN_DROPPER = "mvz2:wooden_dropper";
	public static inline final SPIKE_BLOCK = "mvz2:spike_block";
	public static inline final STONE_DROPPER = "mvz2:stone_dropper";
	public static inline final STONE_SHIELD = "mvz2:stone_shield";
	public static inline final DIAMOND_SPIKES = "mvz2:diamond_spikes";
	public static inline final GOLDEN_APPLE = "mvz2:golden_apple";
	public static inline final THUNDER_DRUM = "mvz2:thunder_drum";
	public static inline final TESLA_COIL = "mvz2:tesla_coil";
	public static inline final GIANT_BOWL = "mvz2:giant_bowl";

	// =========================================================================
	// CONTRAPTIONS — Chapter 4 Mausoleum (9)
	// =========================================================================
	public static inline final NOTE_BLOCK = "mvz2:note_block";
	public static inline final LIGHTNING_ORB = "mvz2:lightning_orb";
	public static inline final SPLITENSER = "mvz2:splitenser";
	public static inline final DEVOURER = "mvz2:devourer";
	public static inline final COMMAND_BLOCK = "mvz2:command_block";
	public static inline final HELLFIRE = "mvz2:hellfire";
	public static inline final NECROTOMBSTONE = "mvz2:necrotombstone";
	public static inline final BLACK_HOLE_BOMB = "mvz2:black_hole_bomb";
	public static inline final DESIRE_POT = "mvz2:desire_pot";

	// =========================================================================
	// CONTRAPTIONS — Chapter 5 Ship (9)
	// =========================================================================
	public static inline final GUNPOWDER_BARREL = "mvz2:gunpowder_barrel";
	public static inline final TRIPLENSER = "mvz2:triplenser";
	public static inline final FIREWORK_DISPENSER = "mvz2:firework_dispenser";
	public static inline final REPEATENSER = "mvz2:repeatenser";
	public static inline final HIGH_FREQUENCY_PULSE_DISPENSER = "mvz2:high_frequency_pulse_dispenser";
	public static inline final BEACON = "mvz2:beacon";
	public static inline final WOODEN_FAN = "mvz2:wooden_fan";
	public static inline final ELASTIC_CLOUD = "mvz2:elastic_cloud";
	public static inline final JEWELED_PAGODA = "mvz2:jeweled_pagoda";

	// =========================================================================
	// CONTRAPTIONS — Chapter 6 Palace (9)
	// =========================================================================
	public static inline final TRANSFENSER = "mvz2:transfenser";
	public static inline final GRAVELPULT = "mvz2:gravelpult";
	public static inline final CURSED_CANDLE = "mvz2:cursed_candle";
	public static inline final STONE_EYE = "mvz2:stone_eye";
	public static inline final BRICK_CANNON = "mvz2:brick_cannon";
	public static inline final COOLING_CELL = "mvz2:cooling_cell";
	public static inline final AMETHYST_PYLON = "mvz2:amethyst_pylon";
	public static inline final NUKE = "mvz2:nuke";
	public static inline final NETHER_REACTOR_CORE = "mvz2:nether_reactor_core";

	// =========================================================================
	// CONTRAPTIONS — Chapter 7 Mountain (9 + Nesting TNT stages)
	// =========================================================================
	public static inline final MAPLEWHEEL = "mvz2:maplewheel";
	public static inline final EJECTOR = "mvz2:ejector";
	public static inline final TELEPORTER = "mvz2:teleporter";
	public static inline final ONBASHIRA = "mvz2:onbashira";
	public static inline final CAT_TL_MK_II = "mvz2:cat_tl_mk_ii";
	public static inline final FREEZENSER = "mvz2:freezenser";
	public static inline final AUTOTRAP = "mvz2:autotrap";
	public static inline final NESTING_TNT = "mvz2:nesting_tnt";
	public static inline final NESTING_TNT_MEDIUM = "mvz2:nesting_tnt_medium";
	public static inline final NESTING_TNT_SMALL = "mvz2:nesting_tnt_small";
	public static inline final LOAN_SIGN = "mvz2:loan_sign";

	// =========================================================================
	// CONTRAPTIONS — Store Upgrades & Special/Minigame Blocks (12+)
	// =========================================================================
	public static inline final INFECTENSER = "mvz2:infectenser";
	public static inline final FORCE_PAD = "mvz2:force_pad";
	public static inline final GOLDEN_DROPPER = "mvz2:golden_dropper";
	public static inline final SKYWARD_BEACON = "mvz2:skyward_beacon";
	public static inline final PRISMATIC_PYLON = "mvz2:prismatic_pylon";
	public static inline final SNIPENSER = "mvz2:snipenser";
	public static inline final ANTI_GRAVITY_PAD = "mvz2:anti_gravity_pad";
	public static inline final TIME_BOMB = "mvz2:time_bomb";
	public static inline final ANVIL = "mvz2:anvil";
	public static inline final RANDOM_CHINA = "mvz2:random_china";
	public static inline final ERROR_BLOCK = "mvz2:error_block";
	public static inline final GIANT_STONE = "mvz2:giant_stone";
	public static inline final GIANT_ICE = "mvz2:giant_ice";
	public static inline final GIANT_MAGMA_BLOCK = "mvz2:giant_magma_block";

	// =========================================================================
	// ENEMIES — Prologue + Chapter 1 Halloween
	// =========================================================================
	public static inline final ZOMBIE = "mvz2:zombie";
	public static inline final LEATHER_ZOMBIE = "mvz2:leather_capped_zombie";
	public static inline final IRON_ZOMBIE = "mvz2:iron_helmetted_zombie";
	public static inline final DIAMOND_ZOMBIE = "mvz2:diamond_helmetted_zombie";
	public static inline final FLAG_ZOMBIE = "mvz2:flag_zombie";
	public static inline final SKELETON = "mvz2:skeleton";
	public static inline final GHOST = "mvz2:ghost";
	public static inline final MUMMY = "mvz2:mummy";
	public static inline final NECROMANCER = "mvz2:necromancer";
	public static inline final GARGOYLE = "mvz2:gargoyle";
	public static inline final NAPSTABLOOK = "mvz2:napstablook";

	// =========================================================================
	// ENEMIES — Chapter 2 Dream
	// =========================================================================
	public static inline final SPIDER = "mvz2:spider";
	public static inline final CAVE_SPIDER = "mvz2:cave_spider";
	public static inline final GHAST = "mvz2:ghast";
	public static inline final MOTHER_TERROR = "mvz2:mother_terror";
	public static inline final PARASITE_TERROR = "mvz2:parasite_terror";

	// =========================================================================
	// ENEMIES — Chapter 3 Castle
	// =========================================================================
	public static inline final MESMERIZER = "mvz2:mesmerizer";
	public static inline final BERSERKER = "mvz2:berserker";
	public static inline final BEDSERKER = "mvz2:bedserker";
	public static inline final DULLAHAN = "mvz2:dullahan";
	public static inline final DULLAHAN_HEAD = "mvz2:dullahan_head";
	public static inline final SKELETON_HORSE = "mvz2:skeleton_horse";
	public static inline final HELL_CHARIOT = "mvz2:hell_chariot";
	public static inline final ANUBISAND = "mvz2:anubisand";
	public static inline final REVERSE_SATELLITE = "mvz2:reverse_satellite";
	public static inline final SEIJA_CURSED_DOLL = "mvz2:seija_cursed_doll";
	public static inline final MUTANT_ZOMBIE = "mvz2:mutant_zombie";
	public static inline final MEGA_MUTANT_ZOMBIE = "mvz2:mega_mutant_zombie";
	public static inline final IMP = "mvz2:imp";

	// =========================================================================
	// ENEMIES — Chapter 4 Mausoleum
	// =========================================================================
	public static inline final SKELETON_WARRIOR = "mvz2:skeleton_warrior";
	public static inline final SKELETON_MAGE = "mvz2:skeleton_mage";
	public static inline final TALISMAN_ZOMBIE = "mvz2:talisman_zombie";
	public static inline final WICKED_HERMIT_ZOMBIE = "mvz2:wicked_hermit_zombie";
	public static inline final SHIKAISEN_ZOMBIE = "mvz2:shikaisen_zombie";
	public static inline final SHIKAISEN_STAFF = "mvz2:shikaisen_staff";
	public static inline final EMPEROR_ZOMBIE = "mvz2:emperor_zombie";
	public static inline final BONE_WALL = "mvz2:bone_wall";
	public static inline final SOULSAND = "mvz2:soulsand";

	// =========================================================================
	// ENEMIES — Chapter 5 Ship
	// =========================================================================
	public static inline final UNDEAD_FLYING_OBJECT = "mvz2:undead_flying_object";
	public static inline final ZOMBIE_CLOUD = "mvz2:zombie_cloud";
	public static inline final CANNONEER_ZOMBIE = "mvz2:cannoneer_zombie";
	public static inline final CANNONBALL_ZOMBIE = "mvz2:cannonball_zombie";
	public static inline final POP_CAPTAIN = "mvz2:pop_captain";
	public static inline final ZOMBIE_COW = "mvz2:zombie_cow";
	public static inline final REFLECTIVE_BARRIER_ZOMBIE = "mvz2:reflective_barrier_zombie";

	// =========================================================================
	// ENEMIES — Chapter 6 Palace
	// =========================================================================
	public static inline final HACKER = "mvz2:hacker";
	public static inline final SHADOW_CELL = "mvz2:shadow_cell";
	public static inline final SKELETON_STATUE = "mvz2:skeleton_statue";
	public static inline final ZOMBIE_CAT = "mvz2:zombie_cat";
	public static inline final WISP_FLY = "mvz2:wisp_fly";
	public static inline final NETHER_HUNTER = "mvz2:nether_hunter";
	public static inline final NETHER_MAGE = "mvz2:nether_mage";
	public static inline final LOCKED_CHEST_BALLOON = "mvz2:locked_chest_balloon";
	public static inline final ROLLING_HAY_BALE = "mvz2:rolling_hay_bale";
	public static inline final ROLLING_WOOD = "mvz2:rolling_wood";
	public static inline final ROLLING_STONE = "mvz2:rolling_stone";

	// =========================================================================
	// ENEMIES — Chapter 7 Mountain
	// =========================================================================
	public static inline final DROWNED = "mvz2:drowned";
	public static inline final LEATHER_DROWNED = "mvz2:leather_capped_drowned";
	public static inline final IRON_DROWNED = "mvz2:iron_helmetted_drowned";
	public static inline final HOOKSHOT_DROWNED = "mvz2:hookshot_drowned";
	public static inline final AXOLOTL_SUIT = "mvz2:axolotl_suit";
	public static inline final AXOLOTL_SUIT_PILOT = "mvz2:axolotl_suit_pilot";
	public static inline final BUBBLE_GUN_GURGLE = "mvz2:bubble_gun_gurgle";
	public static inline final BUBBLE = "mvz2:bubble";
	public static inline final CREAKING = "mvz2:creaking";
	public static inline final ZOMBINATOR = "mvz2:zombinator";

	// =========================================================================
	// BOSSES (All 9 Chapter/Mid-Chapter Bosses + Sub-Entities)
	// =========================================================================
	public static inline final FRANKENSTEIN = "mvz2:frankenstein";
	public static inline final SLENDERMAN = "mvz2:slenderman";
	public static inline final NIGHTMAREAPER = "mvz2:nightmareaper";
	public static inline final SEIJA = "mvz2:seija";
	public static inline final WITHER = "mvz2:wither";
	public static inline final PINK_WITHER = "mvz2:pink_wither";
	public static inline final THE_GIANT = "mvz2:the_giant";
	public static inline final THE_GIANT_SNAKE_TAIL = "mvz2:the_giant_snake_tail";
	public static inline final RED_DRAGON = "mvz2:red_dragon";
	public static inline final LOCKED_CHEST = "mvz2:locked_chest";
	public static inline final KRAKEN = "mvz2:kraken";
	public static inline final KRAKEN_TENTACLE = "mvz2:kraken_tentacle";

	// =========================================================================
	// ARMORS (15)
	// =========================================================================
	public static inline final LEATHER_CAP = "mvz2:leather_cap";
	public static inline final IRON_HELMET = "mvz2:iron_helmet";
	public static inline final DIAMOND_HELMET = "mvz2:diamond_helmet";
	public static inline final MESMERIZER_CROWN = "mvz2:mesmerizer_crown";
	public static inline final BERSERKER_HELMET = "mvz2:berserker_helmet";
	public static inline final BEDSERKER_HELMET = "mvz2:bedserker_helmet";
	public static inline final WICKED_HERMIT_HAT = "mvz2:wicked_hermit_hat";
	public static inline final SKELETON_WARRIOR_HELMET = "mvz2:skeleton_warrior_helmet";
	public static inline final EMPEROR_CROWN = "mvz2:emperor_crown";
	public static inline final POP_CAPTAIN_CAP = "mvz2:pop_captain_cap";
	public static inline final REFLECTIVE_BARRIER = "mvz2:reflective_barrier";
	public static inline final SKELETON_WARRIOR_SHIELD = "mvz2:skeleton_warrior_shield";
	public static inline final UMBRELLA_SHIELD = "mvz2:umbrella_shield";
	public static inline final CANNON_ARMOR = "mvz2:cannon";
	public static inline final MOUNTAINEERING_HELMET = "mvz2:mountaineering_helmet";

	// =========================================================================
	// PROJECTILES (52)
	// =========================================================================
	public static inline final ARROW = "mvz2:arrow";
	public static inline final MINE_TNT_SEED = "mvz2:mine_tnt_seed";
	public static inline final SNOWBALL = "mvz2:snowball";
	public static inline final LARGE_SNOWBALL = "mvz2:large_snowball";
	public static inline final FLYING_TNT = "mvz2:flying_tnt";
	public static inline final SOULFIRE_BALL = "mvz2:soulfire_ball";
	public static inline final KNIFE = "mvz2:knife";
	public static inline final BULLET = "mvz2:bullet";
	public static inline final MISSILE = "mvz2:missile";
	public static inline final FIRE_CHARGE = "mvz2:fire_charge";
	public static inline final LARGE_ARROW = "mvz2:large_arrow";
	public static inline final SPIKE = "mvz2:spike";
	public static inline final SPIKE_BALL = "mvz2:spike_ball";
	public static inline final DIAMOND_CALTROP = "mvz2:diamond_caltrop";
	public static inline final DART = "mvz2:dart";
	public static inline final POISON_JAVELIN = "mvz2:poison_javelin";
	public static inline final PARABOT = "mvz2:parabot";
	public static inline final BREAKOUT_PEARL = "mvz2:breakout_pearl";
	public static inline final WOODEN_BALL = "mvz2:wooden_ball";
	public static inline final COBBLE = "mvz2:cobble";
	public static inline final BOULDER = "mvz2:boulder";
	public static inline final GOLDEN_BALL = "mvz2:golden_ball";
	public static inline final COMPELLING_ORB = "mvz2:compelling_orb";
	public static inline final SEIJA_MAGIC_BOMB = "mvz2:seija_magic_bomb";
	public static inline final SEIJA_BULLET = "mvz2:seija_bullet";
	public static inline final WITHER_SKULL = "mvz2:wither_skull";
	public static inline final CROSSBOW_BOLT = "mvz2:crossbow_bolt";
	public static inline final REFLECTION_BULLET = "mvz2:reflection_bullet";
	public static inline final NOTE = "mvz2:note";
	public static inline final FIREBALL = "mvz2:fireball";
	public static inline final ICE_BOLT = "mvz2:ice_bolt";
	public static inline final CHARGED_BOLT = "mvz2:charged_bolt";
	public static inline final HELL_PLANET_OTHERWORLD = "mvz2:hell_planet_otherworld";
	public static inline final HELL_PLANET_EARTH = "mvz2:hell_planet_earth";
	public static inline final HELL_PLANET_MOON = "mvz2:hell_planet_moon";
	public static inline final SHURIKEN = "mvz2:shuriken";
	public static inline final BEACON_METEOR = "mvz2:beacon_meteor";
	public static inline final FIREWORK = "mvz2:firework";
	public static inline final FIREWORK_BIG = "mvz2:firework_big";
	public static inline final FALLING_STAR = "mvz2:falling_star";
	public static inline final EXPLOSIVE_LARGE_FIREBALL = "mvz2:explosive_large_fireball";
	public static inline final SPECTRAL_ARROW = "mvz2:spectral_arrow";
	public static inline final FLINT = "mvz2:flint";
	public static inline final GRAVEL = "mvz2:gravel";
	public static inline final CANNON_MISSILE = "mvz2:cannon_missile";
	public static inline final LOCKED_CHEST_TRASH = "mvz2:locked_chest_trash";
	public static inline final EXPLOSIVE_SOUL = "mvz2:explosive_soul";
	public static inline final FROZEN_ORB = "mvz2:frozen_orb";
	public static inline final MEOWMERE_PROJECTILE = "mvz2:meowmere_projectile";
	public static inline final AIR_SLASH = "mvz2:air_slash";
	public static inline final LIGHT_BULLET = "mvz2:light_bullet";
	public static inline final HOOKSHOT = "mvz2:hookshot";

	// =========================================================================
	// PICKUPS (12)
	// =========================================================================
	public static inline final REDSTONE = "mvz2:redstone";
	public static inline final GUNPOWDER = "mvz2:gunpowder";
	public static inline final FURIOUS_GUNPOWDER = "mvz2:furious_gunpowder";
	public static inline final EMERALD = "mvz2:emerald";
	public static inline final RUBY = "mvz2:ruby";
	public static inline final SAPPHIRE = "mvz2:sapphire";
	public static inline final DIAMOND = "mvz2:diamond";
	public static inline final STARSHARD = "mvz2:starshard";
	public static inline final CLEAR_PICKUP = "mvz2:clear_pickup";
	public static inline final ARTIFACT_PICKUP = "mvz2:artifact_pickup";
	public static inline final BLUEPRINT_PICKUP = "mvz2:blueprint_pickup";
	public static inline final LOCKED_CHEST_PICKUP = "mvz2:locked_chest_pickup";

	// =========================================================================
	// CARTS (8) & OBSTACLES (2)
	// =========================================================================
	public static inline final MINECART = "mvz2:minecart";
	public static inline final PUMPKIN_CARRIAGE = "mvz2:pumpkin_carriage";
	public static inline final NYAN_CAT = "mvz2:nyan_cat";
	public static inline final BOWL_CHARIOT = "mvz2:bowl_chariot";
	public static inline final BALLISTA = "mvz2:ballista";
	public static inline final UNZAN_FIST = "mvz2:unzan_fist";
	public static inline final CORPSE_CART = "mvz2:corpse_cart";
	public static inline final POOL_CLEANER = "mvz2:pool_cleaner";

	public static inline final GARGOYLE_STATUE = "mvz2:gargoyle_statue";
	public static inline final MONSTER_SPAWNER = "mvz2:monster_spawner";

	// =========================================================================
	// KEY EFFECTS
	// =========================================================================
	public static inline final MINER = "mvz2:miner";
	public static inline final THUNDER_BOLT = "mvz2:thunder_bolt";
	public static inline final EXPLOSION = "mvz2:explosion";
	public static inline final SOULFIRE = "mvz2:soulfire";
	public static inline final MUMMY_GAS = "mvz2:mummy_gas";
	public static inline final ELECTRIC_ARC = "mvz2:electric_arc";
	public static inline final RAIN = "mvz2:rain";
	public static inline final NIGHTMARE_PORTAL = "mvz2:nightmare_portal";
	public static inline final NIGHTMARE_DARKNESS = "mvz2:nightmare_darkness";
	public static inline final CRUSHING_WALLS = "mvz2:crushing_walls";
	public static inline final THUNDER_CLOUD = "mvz2:thunder_cloud";
	public static inline final CASTLE_TWILIGHT = "mvz2:castle_twilight";
	public static inline final BLACKHOLE = "mvz2:blackhole";
	public static inline final ANNIHILATION_FIELD = "mvz2:annihilation_field";
	public static inline final IZ_OBSERVER = "mvz2:iz_observer";
	public static inline final TORNADO = "mvz2:tornado";
	public static inline final DRAGON_FIRE_BREATH = "mvz2:dragon_fire_breath";
	public static inline final GRID_FIRE = "mvz2:grid_fire";
	public static inline final MASTER_SPARK = "mvz2:master_spark";
	public static inline final SOUL_STORM = "mvz2:soul_storm";
	public static inline final WATERFALL = "mvz2:waterfall";
	public static inline final KRAKEN_DEATH_RAY = "mvz2:kraken_death_ray";
	public static inline final RISING_ICE_PILLAR = "mvz2:rising_ice_pillar";
	public static inline final KRAKEN_LAND_TENTACLE = "mvz2:kraken_land_tentacle";
	public static inline final SKYWARD_BEAM = "mvz2:skyward_beam";
	public static inline final NUKE_FLASH = "mvz2:nuke_flash";

	// =========================================================================
	// AREAS (8 Chapters + Nightmare + Mausoleum Minigame = 10)
	// =========================================================================
	public static inline final AREA_DAY = "mvz2:day";
	public static inline final AREA_HALLOWEEN = "mvz2:halloween";
	public static inline final AREA_DREAM = "mvz2:dream";
	public static inline final AREA_NIGHTMARE = "mvz2:nightmare";
	public static inline final AREA_CASTLE = "mvz2:castle";
	public static inline final AREA_MAUSOLEUM = "mvz2:mausoleum";
	public static inline final AREA_MAUSOLEUM_MINIGAME = "mvz2:mausoleum_minigame";
	public static inline final AREA_SHIP = "mvz2:ship";
	public static inline final AREA_PALACE = "mvz2:palace";
	public static inline final AREA_MOUNTAIN = "mvz2:mountain";

	// =========================================================================
	// STAGES — Adventure & Endless (85)
	// =========================================================================
	public static inline final STAGE_PROLOGUE = "mvz2:prologue";

	// Chapter 1: Halloween
	public static inline final STAGE_HALLOWEEN_1 = "mvz2:halloween_1";
	public static inline final STAGE_HALLOWEEN_2 = "mvz2:halloween_2";
	public static inline final STAGE_HALLOWEEN_3 = "mvz2:halloween_3";
	public static inline final STAGE_HALLOWEEN_4 = "mvz2:halloween_4";
	public static inline final STAGE_HALLOWEEN_5 = "mvz2:halloween_5";
	public static inline final STAGE_HALLOWEEN_6 = "mvz2:halloween_6";
	public static inline final STAGE_HALLOWEEN_7 = "mvz2:halloween_7";
	public static inline final STAGE_HALLOWEEN_8 = "mvz2:halloween_8";
	public static inline final STAGE_HALLOWEEN_9 = "mvz2:halloween_9";
	public static inline final STAGE_HALLOWEEN_10 = "mvz2:halloween_10";
	public static inline final STAGE_HALLOWEEN_11 = "mvz2:halloween_11";
	public static inline final STAGE_HALLOWEEN_ENDLESS = "mvz2:halloween_endless";

	// Chapter 2: Dream
	public static inline final STAGE_DREAM_1 = "mvz2:dream_1";
	public static inline final STAGE_DREAM_2 = "mvz2:dream_2";
	public static inline final STAGE_DREAM_3 = "mvz2:dream_3";
	public static inline final STAGE_DREAM_4 = "mvz2:dream_4";
	public static inline final STAGE_DREAM_5 = "mvz2:dream_5";
	public static inline final STAGE_DREAM_6 = "mvz2:dream_6";
	public static inline final STAGE_DREAM_7 = "mvz2:dream_7";
	public static inline final STAGE_DREAM_8 = "mvz2:dream_8";
	public static inline final STAGE_DREAM_9 = "mvz2:dream_9";
	public static inline final STAGE_DREAM_10 = "mvz2:dream_10";
	public static inline final STAGE_DREAM_11 = "mvz2:dream_11";
	public static inline final STAGE_DREAM_ENDLESS = "mvz2:dream_endless";

	// Chapter 3: Castle
	public static inline final STAGE_CASTLE_1 = "mvz2:castle_1";
	public static inline final STAGE_CASTLE_2 = "mvz2:castle_2";
	public static inline final STAGE_CASTLE_3 = "mvz2:castle_3";
	public static inline final STAGE_CASTLE_4 = "mvz2:castle_4";
	public static inline final STAGE_CASTLE_5 = "mvz2:castle_5";
	public static inline final STAGE_CASTLE_6 = "mvz2:castle_6";
	public static inline final STAGE_CASTLE_7 = "mvz2:castle_7";
	public static inline final STAGE_CASTLE_8 = "mvz2:castle_8";
	public static inline final STAGE_CASTLE_9 = "mvz2:castle_9";
	public static inline final STAGE_CASTLE_10 = "mvz2:castle_10";
	public static inline final STAGE_CASTLE_11 = "mvz2:castle_11";
	public static inline final STAGE_CASTLE_ENDLESS = "mvz2:castle_endless";

	// Chapter 4: Mausoleum
	public static inline final STAGE_MAUSOLEUM_1 = "mvz2:mausoleum_1";
	public static inline final STAGE_MAUSOLEUM_2 = "mvz2:mausoleum_2";
	public static inline final STAGE_MAUSOLEUM_3 = "mvz2:mausoleum_3";
	public static inline final STAGE_MAUSOLEUM_4 = "mvz2:mausoleum_4";
	public static inline final STAGE_MAUSOLEUM_5 = "mvz2:mausoleum_5";
	public static inline final STAGE_MAUSOLEUM_6 = "mvz2:mausoleum_6";
	public static inline final STAGE_MAUSOLEUM_7 = "mvz2:mausoleum_7";
	public static inline final STAGE_MAUSOLEUM_8 = "mvz2:mausoleum_8";
	public static inline final STAGE_MAUSOLEUM_9 = "mvz2:mausoleum_9";
	public static inline final STAGE_MAUSOLEUM_10 = "mvz2:mausoleum_10";
	public static inline final STAGE_MAUSOLEUM_11 = "mvz2:mausoleum_11";
	public static inline final STAGE_MAUSOLEUM_ENDLESS = "mvz2:mausoleum_endless";

	// Chapter 5: Ship
	public static inline final STAGE_SHIP_1 = "mvz2:ship_1";
	public static inline final STAGE_SHIP_2 = "mvz2:ship_2";
	public static inline final STAGE_SHIP_3 = "mvz2:ship_3";
	public static inline final STAGE_SHIP_4 = "mvz2:ship_4";
	public static inline final STAGE_SHIP_5 = "mvz2:ship_5";
	public static inline final STAGE_SHIP_6 = "mvz2:ship_6";
	public static inline final STAGE_SHIP_7 = "mvz2:ship_7";
	public static inline final STAGE_SHIP_8 = "mvz2:ship_8";
	public static inline final STAGE_SHIP_9 = "mvz2:ship_9";
	public static inline final STAGE_SHIP_10 = "mvz2:ship_10";
	public static inline final STAGE_SHIP_11 = "mvz2:ship_11";
	public static inline final STAGE_SHIP_ENDLESS = "mvz2:ship_endless";

	// Chapter 6: Palace
	public static inline final STAGE_PALACE_1 = "mvz2:palace_1";
	public static inline final STAGE_PALACE_2 = "mvz2:palace_2";
	public static inline final STAGE_PALACE_3 = "mvz2:palace_3";
	public static inline final STAGE_PALACE_4 = "mvz2:palace_4";
	public static inline final STAGE_PALACE_5 = "mvz2:palace_5";
	public static inline final STAGE_PALACE_6 = "mvz2:palace_6";
	public static inline final STAGE_PALACE_7 = "mvz2:palace_7";
	public static inline final STAGE_PALACE_8 = "mvz2:palace_8";
	public static inline final STAGE_PALACE_9 = "mvz2:palace_9";
	public static inline final STAGE_PALACE_10 = "mvz2:palace_10";
	public static inline final STAGE_PALACE_11 = "mvz2:palace_11";
	public static inline final STAGE_PALACE_ENDLESS = "mvz2:palace_endless";

	// Chapter 7: Mountain
	public static inline final STAGE_MOUNTAIN_1 = "mvz2:mountain_1";
	public static inline final STAGE_MOUNTAIN_2 = "mvz2:mountain_2";
	public static inline final STAGE_MOUNTAIN_3 = "mvz2:mountain_3";
	public static inline final STAGE_MOUNTAIN_4 = "mvz2:mountain_4";
	public static inline final STAGE_MOUNTAIN_5 = "mvz2:mountain_5";
	public static inline final STAGE_MOUNTAIN_6 = "mvz2:mountain_6";
	public static inline final STAGE_MOUNTAIN_7 = "mvz2:mountain_7";
	public static inline final STAGE_MOUNTAIN_8 = "mvz2:mountain_8";
	public static inline final STAGE_MOUNTAIN_9 = "mvz2:mountain_9";
	public static inline final STAGE_MOUNTAIN_10 = "mvz2:mountain_10";
	public static inline final STAGE_MOUNTAIN_11 = "mvz2:mountain_11";
	public static inline final STAGE_MOUNTAIN_ENDLESS = "mvz2:mountain_endless";

	// =========================================================================
	// STAGES — Arcade Minigames (6) + Boss Revenges (7) = 13
	// =========================================================================
	public static inline final STAGE_WHACK_A_GHOST = "mvz2:whack_a_ghost";
	public static inline final STAGE_BREAKOUT = "mvz2:breakout";
	public static inline final STAGE_BIG_TROUBLE_AND_LITTLE_ZOMBIE = "mvz2:big_trouble_and_little_zombie";
	public static inline final STAGE_UFO_BLITZ = "mvz2:ufo_blitz";
	public static inline final STAGE_HEAVY_WEAPON = "mvz2:heavy_weapon";
	public static inline final STAGE_PRIMAL_FORCE = "mvz2:primal_force";

	public static inline final STAGE_FRANKENSTEINS_REVENGE = "mvz2:frankensteins_revenge";
	public static inline final STAGE_NIGHTMARES_REVENGE = "mvz2:nightmares_revenge";
	public static inline final STAGE_WITHERS_REVENGE = "mvz2:withers_revenge";
	public static inline final STAGE_THE_GIANTS_REVENGE = "mvz2:the_giants_revenge";
	public static inline final STAGE_RED_DRAGONS_REVENGE = "mvz2:red_dragons_revenge";
	public static inline final STAGE_LOCKED_CHESTS_REVENGE = "mvz2:locked_chests_revenge";
	public static inline final STAGE_KRAKENS_REVENGE = "mvz2:krakens_revenge";

	// =========================================================================
	// STAGES — I-Zombie Puzzles (15 + Debug)
	// =========================================================================
	public static inline final STAGE_PUZZLE_I_ZOMBIE = "mvz2:puzzle_i_zombie";
	public static inline final STAGE_PUZZLE_I_SKELETON = "mvz2:puzzle_i_skeleton";
	public static inline final STAGE_PUZZLE_CAN_YOU_PASS_IT = "mvz2:puzzle_can_you_pass_it";
	public static inline final STAGE_PUZZLE_ABSOLUTE_DEFENSE = "mvz2:puzzle_absolute_defense";
	public static inline final STAGE_PUZZLE_DEAD_BALLOON = "mvz2:puzzle_dead_balloon";
	public static inline final STAGE_PUZZLE_UNBREAKABLE = "mvz2:puzzle_unbreakable";
	public static inline final STAGE_PUZZLE_MINECLEAR = "mvz2:puzzle_mineclear";
	public static inline final STAGE_PUZZLE_FIRE_IN_THE_HOLE = "mvz2:puzzle_fire_in_the_hole";
	public static inline final STAGE_PUZZLE_ALL_YOUR_OBSERVES = "mvz2:puzzle_all_your_observes_are_belong_to_us";
	public static inline final STAGE_PUZZLE_I_ZOMBIE_ENDLESS = "mvz2:puzzle_i_zombie_endless";
	public static inline final STAGE_PUZZLE_AMONG_US = "mvz2:puzzle_among_us";
	public static inline final STAGE_PUZZLE_IM_IN_CHARGE_NOW = "mvz2:puzzle_im_in_charge_now";
	public static inline final STAGE_PUZZLE_BREAK_APART = "mvz2:puzzle_break_apart";
	public static inline final STAGE_PUZZLE_CATZOMWARE = "mvz2:puzzle_catzomware";
	public static inline final STAGE_PUZZLE_I_ZOMBIE_ENDLESS_2 = "mvz2:puzzle_i_zombie_endless_2";
	public static inline final STAGE_I_ZOMBIE_DEBUG = "mvz2:i_zombie_debug";

	// =========================================================================
	// ARTIFACTS (33)
	// =========================================================================
	public static inline final ART_ALMANAC = "mvz2:almanac";
	public static inline final ART_HOE = "mvz2:hoe";
	public static inline final ART_DREAM_KEY = "mvz2:dream_key";
	public static inline final ART_THE_CREATURES_HEART = "mvz2:the_creatures_heart";
	public static inline final ART_SWEET_SLEEP_PILLOW = "mvz2:sweet_sleep_pillow";
	public static inline final ART_PAGODA_BRANCH = "mvz2:pagoda_branch";
	public static inline final ART_DREAM_BUTTERFLY = "mvz2:dream_butterfly";
	public static inline final ART_DARK_MATTER = "mvz2:dark_matter";
	public static inline final ART_BOTTLED_BLACKHOLE = "mvz2:bottled_blackhole";
	public static inline final ART_SMART_PHONE = "mvz2:smart_phone";
	public static inline final ART_INVERTED_MIRROR = "mvz2:inverted_mirror";
	public static inline final ART_MIRACLE_MALLET_REPLICA = "mvz2:miracle_mallet_replica";
	public static inline final ART_NETHER_STAR = "mvz2:nether_star";
	public static inline final ART_BROKEN_LANTERN = "mvz2:broken_lantern";
	public static inline final ART_MANIPULATIVE_TALISMANS = "mvz2:manipulative_talismans";
	public static inline final ART_GREEDY_VACUUM = "mvz2:greedy_vacuum";
	public static inline final ART_LIGHTBOMB = "mvz2:lightbomb";
	public static inline final ART_EYE_OF_THE_GIANT = "mvz2:eye_of_the_giant";
	public static inline final ART_UFO_TOY = "mvz2:ufo_toy";
	public static inline final ART_DOWSING_RODS = "mvz2:dowsing_rods";
	public static inline final ART_SORCERERS_SCROLL = "mvz2:sorcerers_scroll";
	public static inline final ART_DRAGON_TOOTH = "mvz2:dragon_tooth";
	public static inline final ART_COW_HORN = "mvz2:cow_horn";
	public static inline final ART_CONTROL_ROD = "mvz2:control_rod";
	public static inline final ART_GHOSTLY_CART = "mvz2:ghostly_cart";
	public static inline final ART_CENSER_OF_FORGOTTEN = "mvz2:censer_of_forgotten";
	public static inline final ART_BROKEN_LOCK = "mvz2:broken_lock";
	public static inline final ART_MAGMA_STONE = "mvz2:magma_stone";
	public static inline final ART_BUNBUNMARU_NEWSPAPER = "mvz2:bunbunmaru_newspaper";
	public static inline final ART_LILY_PLATFORM = "mvz2:lily_platform";
	public static inline final ART_EXTENDING_ARM = "mvz2:extending_arm";
	public static inline final ART_KRAKENS_TENTACLE = "mvz2:krakens_tentacle";
	public static inline final ART_GALE_LEAF = "mvz2:gale_leaf";

	// =========================================================================
	// CURSES (7)
	// =========================================================================
	public static inline final CURSE_THE_CREATURES_BRAIN = "mvz2:the_creatures_brain";
	public static inline final CURSE_NIGHTMARES_TENTACLE = "mvz2:nightmares_tentacle";
	public static inline final CURSE_WITHERS_SKULL = "mvz2:withers_skull";
	public static inline final CURSE_THE_GIANTS_FLESH = "mvz2:the_giants_flesh";
	public static inline final CURSE_RED_DRAGONS_SCALE = "mvz2:red_dragons_scale";
	public static inline final CURSE_LOCKED_CHESTS_CHAINS = "mvz2:locked_chests_chains";
	public static inline final CURSE_KRAKENS_BACKPLATE = "mvz2:krakens_backplate";

	// =========================================================================
	// BGMs (All 43 musics.xml tracks + 7 boss/horde/jingle aliases = 50)
	// =========================================================================
	public static inline final BGM_MAINMENU = "mainmenu";
	public static inline final BGM_CHOOSING = "choosing";
	public static inline final BGM_DAY = "day";
	public static inline final BGM_HALLOWEEN = "halloween";
	public static inline final BGM_HALLOWEEN_MAP = "halloween_map";
	public static inline final BGM_MINIGAME = "minigame";
	public static inline final BGM_ULTIMATE_BATTLE = "ultimate_battle";
	public static inline final BGM_HALLOWEEN_BOSS = "halloween_boss";
	public static inline final BGM_DREAM_LEVEL = "dream_level";
	public static inline final BGM_DREAM_MAP = "dream_map";
	public static inline final BGM_SUSPENSION = "suspension";
	public static inline final BGM_NIGHTMARE_MAP = "nightmare_map";
	public static inline final BGM_NIGHTMARE_LEVEL = "nightmare_level";
	public static inline final BGM_NIGHTMARE_FINAL = "nightmare_final";
	public static inline final BGM_NIGHTMARE_BOSS = "nightmare_boss";
	public static inline final BGM_NIGHTMARE_BOSS2 = "nightmare_boss2";
	public static inline final BGM_GENSOKYO_MAP = "gensokyo_map";
	public static inline final BGM_DISTRESS = "distress";
	public static inline final BGM_CASTLE_MAP = "castle_map";
	public static inline final BGM_CASTLE_LEVEL = "castle_level";
	public static inline final BGM_PHONE_RING = "phone_ring";
	public static inline final BGM_SEIJA = "seija";
	public static inline final BGM_SAD_SHINMYOUMARU = "sad_shinmyoumaru";
	public static inline final BGM_CASTLE_FINAL = "castle_final";
	public static inline final BGM_WITHER_BOSS = "wither_boss";
	public static inline final BGM_MAUSOLEUM_MAP = "mausoleum_map";
	public static inline final BGM_MAUSOLEUM_LEVEL = "mausoleum_level";
	public static inline final BGM_PUZZLE = "puzzle";
	public static inline final BGM_MAUSOLEUM_FINAL = "mausoleum_final";
	public static inline final BGM_MAUSOLEUM_BOSS = "mausoleum_boss";
	public static inline final BGM_MAUSOLEUM_BOSS_2 = "mausoleum_boss_2";
	public static inline final BGM_SHIP_MAP = "ship_map";
	public static inline final BGM_SHIP_LEVEL = "ship_level";
	public static inline final BGM_SHIP_FINAL = "ship_final";
	public static inline final BGM_SHIP_BOSS = "ship_boss";
	public static inline final BGM_PALACE_MAP = "palace_map";
	public static inline final BGM_PALACE_LEVEL = "palace_level";
	public static inline final BGM_PALACE_FINAL = "palace_final";
	public static inline final BGM_PALACE_BOSS = "palace_boss";
	public static inline final BGM_MOUNTAIN_MAP = "mountain_map";
	public static inline final BGM_MOUNTAIN_LEVEL = "mountain_level";
	public static inline final BGM_MOUNTAIN_FINAL = "mountain_final";
	public static inline final BGM_MOUNTAIN_BOSS = "mountain_boss";
	// Audio control / jingle / horde track IDs
	public static inline final BGM_FADE_OUT = "fade_out";
	public static inline final BGM_WIN_MUSIC = "win_music";
	public static inline final BGM_LOSE_MUSIC = "lose_music";
	public static inline final BGM_FINAL_ITEM = "final_item";
	public static inline final BGM_HORDE_DAY = "day_horde";
	public static inline final BGM_HORDE_HALLOWEEN = "halloween_horde";
	public static inline final BGM_CREDITS = "credits";

	// =========================================================================
	// RECHARGES
	// =========================================================================
	public static inline final RECHARGE_NONE = "mvz2:none";
	public static inline final RECHARGE_SHORT = "mvz2:short";
	public static inline final RECHARGE_LONG = "mvz2:long";
	public static inline final RECHARGE_VERY_LONG = "mvz2:very_long";

	// =========================================================================
	// CANONICAL COLLECTIONS
	// =========================================================================
	public static final PROLOGUE_STARTERS:Array<String> = [DISPENSER, FURNACE, OBSIDIAN, MINE_TNT];

	public static final CH1_CONTRAPTIONS:Array<String> = [
		DISPENSER, FURNACE, OBSIDIAN, MINE_TNT,
		SMALL_DISPENSER, MOONLIGHT_SENSOR, GLOWSTONE, PUNCHTON,
		TNT, SOUL_FURNACE, SILVENSER, MAGICHEST
	];

	public static final STORE_UPGRADE_CONTRAPTIONS:Array<String> = [
		INFECTENSER, FORCE_PAD, GOLDEN_DROPPER, SKYWARD_BEACON, PRISMATIC_PYLON,
		SNIPENSER, ANTI_GRAVITY_PAD, TIME_BOMB,
		DIAMOND_SPIKES, HIGH_FREQUENCY_PULSE_DISPENSER, BRICK_CANNON, CAT_TL_MK_II
	];

	public static final ALL_UNLOCKED_CONTRAPTIONS:Array<String> = [
		// Prologue + Ch1
		DISPENSER, FURNACE, OBSIDIAN, MINE_TNT,
		SMALL_DISPENSER, MOONLIGHT_SENSOR, GLOWSTONE, PUNCHTON,
		TNT, SOUL_FURNACE, SILVENSER, MAGICHEST,
		// Ch2 Dream
		LILY_PAD, DRIVENSER, GRAVITY_PAD, VORTEX_HOPPER,
		PISTENSER, TOTENSER, DREAM_CRYSTAL, DREAM_SILK,
		// Ch3 Castle
		WOODEN_DROPPER, SPIKE_BLOCK, STONE_DROPPER, STONE_SHIELD,
		DIAMOND_SPIKES, GOLDEN_APPLE, THUNDER_DRUM, TESLA_COIL, GIANT_BOWL,
		// Ch4 Mausoleum
		NOTE_BLOCK, LIGHTNING_ORB, SPLITENSER, DEVOURER, COMMAND_BLOCK,
		HELLFIRE, NECROTOMBSTONE, BLACK_HOLE_BOMB, DESIRE_POT,
		// Ch5 Ship
		GUNPOWDER_BARREL, TRIPLENSER, FIREWORK_DISPENSER, REPEATENSER,
		HIGH_FREQUENCY_PULSE_DISPENSER, BEACON, WOODEN_FAN, ELASTIC_CLOUD, JEWELED_PAGODA,
		// Ch6 Palace
		TRANSFENSER, GRAVELPULT, CURSED_CANDLE, STONE_EYE, BRICK_CANNON,
		COOLING_CELL, AMETHYST_PYLON, NUKE, NETHER_REACTOR_CORE,
		// Ch7 Mountain
		MAPLEWHEEL, EJECTOR, TELEPORTER, ONBASHIRA, CAT_TL_MK_II,
		FREEZENSER, AUTOTRAP, NESTING_TNT, LOAN_SIGN,
		// Store Upgrades
		INFECTENSER, FORCE_PAD, GOLDEN_DROPPER, SKYWARD_BEACON, PRISMATIC_PYLON,
		SNIPENSER, ANTI_GRAVITY_PAD, TIME_BOMB
	];

	public static final ALL_BOSSES:Array<String> = [
		FRANKENSTEIN, SLENDERMAN, NIGHTMAREAPER, SEIJA, WITHER,
		THE_GIANT, RED_DRAGON, LOCKED_CHEST, KRAKEN
	];

	public static final ALL_AREAS:Array<String> = [
		AREA_DAY, AREA_HALLOWEEN, AREA_DREAM, AREA_NIGHTMARE,
		AREA_CASTLE, AREA_MAUSOLEUM, AREA_MAUSOLEUM_MINIGAME,
		AREA_SHIP, AREA_PALACE, AREA_MOUNTAIN
	];

	public static final ALL_ARTIFACTS:Array<String> = [
		ART_ALMANAC, ART_HOE, ART_DREAM_KEY, ART_THE_CREATURES_HEART,
		ART_SWEET_SLEEP_PILLOW, ART_PAGODA_BRANCH, ART_DREAM_BUTTERFLY, ART_DARK_MATTER,
		ART_BOTTLED_BLACKHOLE, ART_SMART_PHONE, ART_INVERTED_MIRROR, ART_MIRACLE_MALLET_REPLICA,
		ART_NETHER_STAR, ART_BROKEN_LANTERN, ART_MANIPULATIVE_TALISMANS, ART_GREEDY_VACUUM,
		ART_LIGHTBOMB, ART_EYE_OF_THE_GIANT, ART_UFO_TOY, ART_DOWSING_RODS,
		ART_SORCERERS_SCROLL, ART_DRAGON_TOOTH, ART_COW_HORN, ART_CONTROL_ROD,
		ART_GHOSTLY_CART, ART_CENSER_OF_FORGOTTEN, ART_BROKEN_LOCK, ART_MAGMA_STONE,
		ART_BUNBUNMARU_NEWSPAPER, ART_LILY_PLATFORM, ART_EXTENDING_ARM, ART_KRAKENS_TENTACLE,
		ART_GALE_LEAF
	];

	public static final ALL_CURSES:Array<String> = [
		CURSE_THE_CREATURES_BRAIN, CURSE_NIGHTMARES_TENTACLE, CURSE_WITHERS_SKULL,
		CURSE_THE_GIANTS_FLESH, CURSE_RED_DRAGONS_SCALE, CURSE_LOCKED_CHESTS_CHAINS,
		CURSE_KRAKENS_BACKPLATE
	];

	public static final ALL_ENDLESS_STAGES:Array<String> = [
		STAGE_HALLOWEEN_ENDLESS, STAGE_DREAM_ENDLESS, STAGE_CASTLE_ENDLESS,
		STAGE_MAUSOLEUM_ENDLESS, STAGE_SHIP_ENDLESS, STAGE_PALACE_ENDLESS,
		STAGE_MOUNTAIN_ENDLESS
	];

	public static final ALL_MINIGAME_AND_REVENGE_STAGES:Array<String> = [
		STAGE_WHACK_A_GHOST, STAGE_BREAKOUT, STAGE_BIG_TROUBLE_AND_LITTLE_ZOMBIE,
		STAGE_UFO_BLITZ, STAGE_HEAVY_WEAPON, STAGE_PRIMAL_FORCE,
		STAGE_FRANKENSTEINS_REVENGE, STAGE_NIGHTMARES_REVENGE, STAGE_WITHERS_REVENGE,
		STAGE_THE_GIANTS_REVENGE, STAGE_RED_DRAGONS_REVENGE, STAGE_LOCKED_CHESTS_REVENGE,
		STAGE_KRAKENS_REVENGE
	];

	public static final ALL_PUZZLE_STAGES:Array<String> = [
		STAGE_PUZZLE_I_ZOMBIE, STAGE_PUZZLE_I_SKELETON, STAGE_PUZZLE_CAN_YOU_PASS_IT,
		STAGE_PUZZLE_ABSOLUTE_DEFENSE, STAGE_PUZZLE_DEAD_BALLOON, STAGE_PUZZLE_UNBREAKABLE,
		STAGE_PUZZLE_MINECLEAR, STAGE_PUZZLE_FIRE_IN_THE_HOLE, STAGE_PUZZLE_ALL_YOUR_OBSERVES,
		STAGE_PUZZLE_I_ZOMBIE_ENDLESS, STAGE_PUZZLE_AMONG_US, STAGE_PUZZLE_IM_IN_CHARGE_NOW,
		STAGE_PUZZLE_BREAK_APART, STAGE_PUZZLE_CATZOMWARE, STAGE_PUZZLE_I_ZOMBIE_ENDLESS_2
	];

	public static final ALL_BGMS:Array<String> = [
		BGM_MAINMENU, BGM_CHOOSING, BGM_DAY, BGM_HALLOWEEN, BGM_HALLOWEEN_MAP,
		BGM_MINIGAME, BGM_ULTIMATE_BATTLE, BGM_HALLOWEEN_BOSS, BGM_DREAM_LEVEL, BGM_DREAM_MAP,
		BGM_SUSPENSION, BGM_NIGHTMARE_MAP, BGM_NIGHTMARE_LEVEL, BGM_NIGHTMARE_FINAL, BGM_NIGHTMARE_BOSS,
		BGM_NIGHTMARE_BOSS2, BGM_GENSOKYO_MAP, BGM_DISTRESS, BGM_CASTLE_MAP, BGM_CASTLE_LEVEL,
		BGM_PHONE_RING, BGM_SEIJA, BGM_SAD_SHINMYOUMARU, BGM_CASTLE_FINAL, BGM_WITHER_BOSS,
		BGM_MAUSOLEUM_MAP, BGM_MAUSOLEUM_LEVEL, BGM_PUZZLE, BGM_MAUSOLEUM_FINAL, BGM_MAUSOLEUM_BOSS,
		BGM_MAUSOLEUM_BOSS_2, BGM_SHIP_MAP, BGM_SHIP_LEVEL, BGM_SHIP_FINAL, BGM_SHIP_BOSS,
		BGM_PALACE_MAP, BGM_PALACE_LEVEL, BGM_PALACE_FINAL, BGM_PALACE_BOSS, BGM_MOUNTAIN_MAP,
		BGM_MOUNTAIN_LEVEL, BGM_MOUNTAIN_FINAL, BGM_MOUNTAIN_BOSS,
		BGM_FADE_OUT, BGM_WIN_MUSIC, BGM_LOSE_MUSIC, BGM_FINAL_ITEM,
		BGM_HORDE_DAY, BGM_HORDE_HALLOWEEN, BGM_CREDITS
	];
}
