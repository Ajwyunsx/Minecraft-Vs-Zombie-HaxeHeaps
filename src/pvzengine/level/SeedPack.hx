package pvzengine.level;

import pvzengine.base.NamespaceID;

/**
 * Haxe port of PVZEngine.SeedPacks (RechargeDefinition + ClassicSeedPack).
 */
class RechargeDefinition {
	public final id:NamespaceID;
	public final startMaxRecharge:Int;
	public final maxRecharge:Int;

	public function new(id:NamespaceID, startMaxRecharge:Int, maxRecharge:Int) {
		this.id = id;
		this.startMaxRecharge = startMaxRecharge;
		this.maxRecharge = maxRecharge;
	}
}

class SeedPack {
	public final level:LevelEngine;
	public final entityDef:EntityDefinition;
	public final rechargeDef:RechargeDefinition;
	public var index:Int;
	public var poolIndex:Int = -1;
	public var position:Float = 0;

	public var rechargeTicks:Int;
	public var currentMaxRecharge:Int;

	// Wave 2 extensions: Palace/LockedChest blueprint locking, triggerable contraptions, dynamic artifact costs
	public var lockedTicks:Int = 0;
	public var isTriggerable:Bool = false;
	public var baseCost:Int = 0;

	var rechargeAccum:Float = 0.0;

	public function new(level:LevelEngine, index:Int, entityDef:EntityDefinition, rechargeDef:RechargeDefinition) {
		this.level = level;
		this.index = index;
		this.entityDef = entityDef;
		this.rechargeDef = rechargeDef;
		this.currentMaxRecharge = rechargeDef.startMaxRecharge;
		this.rechargeTicks = rechargeDef.startMaxRecharge;
		this.baseCost = entityDef.getCost();
		this.isTriggerable = entityDef.properties.getBool("mvz2:triggerActive", false);
	}

	public function getEffectiveCost(lvl:LevelEngine):Int {
		if (poolIndex >= 0) return 0;
		if (lvl != null && lvl.artifactManager != null) {
			return lvl.artifactManager.getBlueprintCost(lvl, entityDef.id.full, baseCost);
		}
		return baseCost;
	}

	public inline function getCost():Int {
		return getEffectiveCost(level);
	}

	public inline function isLocked():Bool return lockedTicks > 0;

	public function lock(ticks:Int):Void {
		if (ticks > lockedTicks) lockedTicks = ticks;
	}

	public inline function isCharged():Bool return rechargeTicks <= 0 && lockedTicks <= 0;

	public inline function canAfford():Bool return level.energy >= getCost();

	public inline function canUse():Bool return isCharged() && canAfford();

	/** Returns remaining cooldown ratio [0..1] where 0 = ready, 1 = just used */
	public function getCooldownRatio():Float {
		if (lockedTicks > 0) return 1.0;
		if (currentMaxRecharge <= 0 || rechargeTicks <= 0) return 0.0;
		return rechargeTicks / currentMaxRecharge;
	}

	public function update():Void {
		if (lockedTicks > 0) {
			lockedTicks--;
		}
		if (rechargeTicks > 0) {
			var mult = (level != null && level.artifactManager != null) ? level.artifactManager.getBlueprintRechargeSpeedMultiplier() : 1.0;
			if (mult == 1.0) {
				rechargeTicks--;
			} else {
				rechargeAccum += mult;
				var step = Std.int(Math.floor(rechargeAccum));
				if (step > 0) {
					rechargeAccum -= step;
					rechargeTicks -= step;
					if (rechargeTicks < 0) rechargeTicks = 0;
				}
			}
		}
	}

	public function startCooldown():Void {
		currentMaxRecharge = rechargeDef.maxRecharge;
		rechargeTicks = rechargeDef.maxRecharge;
		rechargeAccum = 0.0;
	}
}
