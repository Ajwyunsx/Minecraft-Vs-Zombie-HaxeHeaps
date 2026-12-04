package pvzengine.level;

import pvzengine.tools.Rng;

/**
 * 1:1 Port of MVZ2 Shell hit-sound registry (Assets/Scripts/Vanilla/GameContent/Shells/).
 * Every entity & armor declares `mvz2:shell` in XML (flesh, bone, leather, metal, apparition, stone, grass, glass, etc.),
 * and each shell resolves to its own authentic randomized hit sound variant!
 */
class ShellRegistry {
	final shellHitSounds:Map<String, Array<String>> = new Map();

	public function new() {
		registerDefaults();
	}

	function registerDefaults():Void {
		// Exact MVZ2 *Shell.cs + sounds.xml mapping:
		// FleshShell / NormalShell / ShadowShell -> VanillaSoundID.splat (splat1..3, classic PVZ splat!)
		register("mvz2:flesh", ["splat1", "splat2", "splat3"]);
		register("mvz2:normal", ["splat1", "splat2", "splat3"]);
		register("mvz2:shadow", ["splat1", "splat2", "splat3"]);
		register("mvz2:bone", ["bone_hit1", "bone_hit2", "bone_hit3"]);
		register("mvz2:wither_bone", ["bone_hit1", "bone_hit2", "bone_hit3"]);
		register("mvz2:leather", ["leather_hit1", "leather_hit2"]);
		register("mvz2:metal", ["shield_hit1", "shield_hit2"]);
		register("mvz2:diamond", ["shield_hit1", "shield_hit2"]);
		register("mvz2:apparition", ["cloth1", "cloth2", "cloth3", "cloth4"]);
		register("mvz2:cloud", ["cloth1", "cloth2", "cloth3", "cloth4"]);
		register("mvz2:stone", ["stone1", "stone2", "stone3"]);
		register("mvz2:grass", ["grass1", "grass2", "grass3"]);
		register("mvz2:wood", ["wood1", "wood2", "wood3", "wood4"]);
		register("mvz2:ice", ["glass_break1"]);
		register("mvz2:glass", ["glass_break1"]);
	}

	public function register(shellId:String, soundKeys:Array<String>):Void {
		shellHitSounds.set(shellId, soundKeys);
	}

	public function pickHitSound(shellId:String, rng:Rng):String {
		var list = shellHitSounds.get(shellId);
		if (list == null || list.length == 0) {
			list = shellHitSounds.get("mvz2:flesh");
		}
		if (list == null || list.length == 0) return "splat1";
		return list[rng.nextInt(0, list.length)];
	}
}
