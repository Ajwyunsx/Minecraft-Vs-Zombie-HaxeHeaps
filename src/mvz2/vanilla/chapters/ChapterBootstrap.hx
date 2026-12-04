package mvz2.vanilla.chapters;

import mvz2.vanilla.stages.StageRegistry;
import pvzengine.level.LevelEngine;

/**
 * Central idempotent bootstrap registering ALL 8 MVZ2 Wave 3 chapter & upgrade modules
 * (UpgradesAndProjectiles, Ch1Extra, Ch2Dream, Ch3Castle, Ch4Mausoleum, Ch5Ship, Ch6Palace, Ch7Mountain)
 * and ALL Ch2–Ch7 Boss spawn hooks (SlenderMan, Nightmareaper, Seija, Wither, PinkWither,
 * TheGiant, RedDragon, LockedChest, Kraken) onto VanillaContent & StageRegistry.
 */
class ChapterBootstrap {
	static var chaptersRegistered:Bool = false;

	public static inline function isRegistered():Bool return chaptersRegistered;

	/**
	 * Registers all 8 Wave 3 chapter & upgrade modules in canonical order (idempotent).
	 * Optionally attaches all Boss spawn hooks onto `registry` if provided.
	 */
	public static function registerAll(?registry:StageRegistry):Void {
		if (!chaptersRegistered) {
			chaptersRegistered = true;
			// Canonical order: shared upgrades/projectiles first, then Ch1 extra -> Ch2..Ch7
			UpgradesAndProjectiles.register();
			Ch1Extra.register();
			Ch2Dream.register();
			Ch3Castle.register();
			Ch4Mausoleum.register();
			Ch5Ship.register();
			Ch6Palace.register();
			Ch7Mountain.register();
		}
		if (registry != null) {
			registerAllBossHooks(registry);
		}
	}

	/**
	 * Wires every Ch2–Ch7 Boss spawn hook onto a StageRegistry instance:
	 *   - Ch2 Dream/Nightmare: SlenderMan -> Nightmareaper (dream_11, nightmare_11, nightmares_revenge)
	 *   - Ch3 Castle: Seija (castle_7), Wither (castle_11, withers_revenge), PinkWither
	 *   - Ch4 Mausoleum: TheGiant (mausoleum_11, the_giants_revenge)
	 *   - Ch5 Ship: RedDragon (ship_11, red_dragons_revenge)
	 *   - Ch6 Palace: LockedChest (palace_11, locked_chests_revenge)
	 *   - Ch7 Mountain: Kraken (mountain_11, krakens_revenge)
	 */
	public static function registerAllBossHooks(registry:StageRegistry):Void {
		if (registry == null) return;
		Ch2Dream.registerBossHooks(registry);
		Ch3Castle.registerBossHooks(registry);
		Ch4Mausoleum.registerBossHooks(registry);
		Ch5Ship.registerBossHooks(registry);
		Ch6Palace.registerStageHooks(registry);
		Ch7Mountain.registerStageHooks(registry);
	}

	/**
	 * Dispatches per-click interactive chapter hooks (e.g. Ch2 Nightmareaper CrushingWalls pushback).
	 */
	public static function onPointerClick(level:LevelEngine):Void {
		if (level == null) return;
		Ch2Dream.onPointerClick(level);
	}
}
