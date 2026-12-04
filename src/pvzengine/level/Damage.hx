package pvzengine.level;

/**
 * Haxe port of PVZEngine.Damages (DamageEffectList, DamageInput, DamageOutput, DeathInfo).
 */
class DamageEffects {
	public static inline final NONE:Int = 0;
	public static inline final MUTE:Int = 1 << 0;
	public static inline final EXPLOSION:Int = 1 << 1;
	public static inline final ENEMY_MELEE:Int = 1 << 2;
	public static inline final CRUSH:Int = 1 << 3;
	public static inline final IGNORE_ARMOR:Int = 1 << 4;
	public static inline final NO_DAMAGE_BLINK:Int = 1 << 5;
	public static inline final FIRE:Int = 1 << 6;
}

class DamageInput {
	public var amount:Float;
	public var effects:Int;
	public var source:Null<Entity>;

	public function new(amount:Float, effects:Int = 0, ?source:Entity) {
		this.amount = amount;
		this.effects = effects;
		this.source = source;
	}

	public inline function hasEffect(flag:Int):Bool {
		return (effects & flag) != 0;
	}
}

class DamageOutput {
	public var bodyDamage:Float = 0;
	public var armorDamage:Float = 0;
	public var armorDestroyed:Bool = false;
	public var fatal:Bool = false;
	public var hitShell:String = "mvz2:flesh";

	public function new() {}
}

class DeathInfo {
	public var source:Null<Entity>;
	public var effects:Int;

	public function new(?source:Entity, effects:Int = 0) {
		this.source = source;
		this.effects = effects;
	}
}
