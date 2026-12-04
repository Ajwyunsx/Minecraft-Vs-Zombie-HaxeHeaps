package pvzengine.level;

import pvzengine.base.Definition;
import pvzengine.base.NamespaceID;

/**
 * Haxe port of PVZEngine.Armors (ArmorDefinition + Armor runtime instance).
 */
class ArmorDefinition extends Definition {
	public var armorType:NamespaceID;

	public function new(id:NamespaceID, armorType:NamespaceID) {
		super(id);
		this.armorType = armorType;
	}

	public inline function getMaxHealth():Float {
		return getFloat("mvz2:maxHealth", 100.0);
	}

	public inline function getShell():String {
		var s = getID("mvz2:shell");
		return s != null ? s.full : "mvz2:metal";
	}
}

class Armor {
	public final definition:ArmorDefinition;
	public final slot:String;
	public var health:Float;
	public final maxHealth:Float;

	public function new(definition:ArmorDefinition, slot:String = "main") {
		this.definition = definition;
		this.slot = slot;
		this.maxHealth = definition.getMaxHealth();
		this.health = this.maxHealth;
	}

	public inline function isDestroyed():Bool {
		return health <= 0;
	}

	/** 0 = intact, 1 = damaged (<66%), 2 = heavily damaged (<33%) — matches damage_state_3 */
	public function getDamageStage():Int {
		if (maxHealth <= 0) return 0;
		var ratio = health / maxHealth;
		if (ratio > 0.666) return 0;
		if (ratio > 0.333) return 1;
		return 2;
	}
}
