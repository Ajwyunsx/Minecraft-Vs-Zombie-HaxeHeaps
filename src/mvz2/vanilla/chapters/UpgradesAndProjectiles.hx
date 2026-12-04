package mvz2.vanilla.chapters;

import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import pvzengine.base.NamespaceID;
import pvzengine.level.Buff;
import pvzengine.level.Damage;
import pvzengine.level.Entity;
import pvzengine.level.EntityBehaviour;
import pvzengine.level.EntityDefinition;
import pvzengine.level.EntityTypes;
import pvzengine.level.LawnGrid;
import pvzengine.level.LevelEngine;
import pvzengine.tools.FrameTimer;
import pvzengine.tools.Vec3;

/**
 * Wave 3 Store Upgrades (All 12 MVZ2 0.7 Upgrade Contraptions) & Shared Projectile Behaviours (All 52 Projectiles).
 * Registers via VanillaContent.registerChapterHooks({ chapterId: "upgrades_projectiles", ... }):
 *
 *   12 Store / Upgrade Contraptions (exact VanillaIDs.STORE_UPGRADE_CONTRAPTIONS):
 *     1. Infectenser (small_dispenser -> parabot infection + Evoke detonation)
 *     2. ForcePad (gravity_pad -> 4-way directional pad + projectile speed/knockback + Evoke magnetic drag)
 *     3. GoldenDropper (wooden_dropper -> bouncing emerald-dropping golden_ball + Evoke 30-ball fountain)
 *     4. SkywardBeacon (beacon -> orbital skyward_beam + Trigger retarget + Evoke skyward_sky star rain)
 *     5. PrismaticPylon (amethyst_pylon -> 7-color rainbow light_bullet refraction + Evoke Kaleidoscope)
 *     6. HighFrequencyPulseDispenser (repeatenser -> 4-arrow burst + permanent 6-arrow Evoke upgrade)
 *     7. CattailMKII / cat_tl_mk_ii (lily_pad -> dual homing anti-air spikes + Evoke 9 Meowmere projectiles)
 *     8. DiamondSpikes (spike_block -> 5400 HP rapid spikes + Evoke pull frenzy & 30 diamond caltrops)
 *     9. BrickCannon (gravelpult -> manual Trigger cannon_missile 1800 AoE + Evoke instant reload & 36-fireball Danger nuke)
 *    10. Snipenser (dispenser -> 80-dmg directional turret w/ rapid & spread upgrades + Evoke fan burst)
 *    11. AntiGravityPad (gravity_pad -> strips enemy helmets & levitates + Evoke 640-height launch)
 *    12. TimeBomb (amphibious 50-cost 1000-HP 18000-dmg 10s countdown -> chain explosion Left & Right across lane)
 *
 *   Shared & Chapter Projectiles:
 *     - Hellfire-ignited arrows, chill/freeze arrows & ice bolts, soulfire splash, homing, lobbed/parabolic arcs,
 *       piercing/overflow, bouncing/ricochet, boomerang notes, AoE explosions, poison/weakness, charm, gravel stun,
 *       glowing spectral arrows, orbiting Hell Planets, Frozen Orb, Meowmere, Prismatic Light Bullets, Hookshot.
 */
class UpgradesAndProjectiles {
	public static function register():Void {
		VanillaContent.registerChapterHooks({
			chapterId: "upgrades_projectiles",
			register: registerAll
		});
	}

	public static function registerAll(engine:LevelEngine):Void {
		registerUpgrades(engine);
		registerProjectiles(engine);
	}

	// =========================================================================
	// PART 1: ALL 12 STORE / UPGRADE CONTRAPTIONS
	// =========================================================================

	public static function registerUpgrades(engine:LevelEngine):Void {
		// 1. Infectenser (upgradeFrom small_dispenser)
		var infectDef = VanillaContent.registerContraption(engine, VanillaIDs.INFECTENSER, new InfectenserBehaviour(), {
			cost: 50,
			maxHealth: 200.0,
			damage: 30.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:upgrade",
			upgradeFrom: VanillaIDs.SMALL_DISPENSER
		});
		infectDef.properties.set("mvz2:range", 360.0);
		infectDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.PARABOT));

		// 2. ForcePad (upgradeFrom gravity_pad)
		var forceDef = VanillaContent.registerContraption(engine, VanillaIDs.FORCE_PAD, new ForcePadBehaviour(), {
			cost: 125,
			maxHealth: 200.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:force_pad",
			gridLayers: [LawnGrid.LAYER_CARRIER],
			upgradeFrom: VanillaIDs.GRAVITY_PAD,
			isTriggerable: true,
			onTrigger: ForcePadBehaviour.onTriggerPad
		});
		forceDef.properties.set("mvz2:isFloor", true);
		forceDef.properties.set("mvz2:loyal", true);

		// 3. GoldenDropper (upgradeFrom wooden_dropper)
		var goldDef = VanillaContent.registerContraption(engine, VanillaIDs.GOLDEN_DROPPER, new GoldenDropperBehaviour(), {
			cost: 275,
			maxHealth: 200.0,
			damage: 60.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:upgrade",
			upgradeFrom: VanillaIDs.WOODEN_DROPPER
		});
		goldDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.GOLDEN_BALL));

		// 4. SkywardBeacon (upgradeFrom beacon) + SkywardSky helper effect
		var skyDef = VanillaContent.registerContraption(engine, VanillaIDs.SKYWARD_BEACON, new SkywardBeaconBehaviour(), {
			cost: 225,
			maxHealth: 200.0,
			damage: 147.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:upgrade",
			upgradeFrom: VanillaIDs.BEACON,
			isTriggerable: true,
			onTrigger: SkywardBeaconBehaviour.onTriggerBeacon
		});
		skyDef.properties.set("mvz2:isLightSource", true);
		skyDef.properties.set("mvz2:lightRange", new Vec3(256, 256, 256));
		skyDef.properties.set("mvz2:lightColor", "#FFFFFF");
		registerEffectHelper(engine, "mvz2:skyward_sky", new SkywardSkyBehaviour(), 900);

		// 5. PrismaticPylon (upgradeFrom amethyst_pylon)
		var prismDef = VanillaContent.registerContraption(engine, VanillaIDs.PRISMATIC_PYLON, new PrismaticPylonBehaviour(), {
			cost: 200,
			maxHealth: 200.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:upgrade",
			upgradeFrom: VanillaIDs.AMETHYST_PYLON
		});
		prismDef.properties.set("mvz2:size", new Vec3(36, 100, 36));
		prismDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.LIGHT_BULLET));
		prismDef.properties.set("mvz2:blocksJump", true);

		// 6. HighFrequencyPulseDispenser (upgradeFrom repeatenser)
		var hfpdDef = VanillaContent.registerContraption(engine, VanillaIDs.HIGH_FREQUENCY_PULSE_DISPENSER, new HighFrequencyPulseDispenserBehaviour(), {
			cost: 250,
			maxHealth: 200.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:upgrade",
			upgradeFrom: VanillaIDs.REPEATENSER
		});
		hfpdDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.ARROW));

		// 7. CattailMKII / cat_tl_mk_ii (upgradeFrom lily_pad)
		var catDef = VanillaContent.registerContraption(engine, VanillaIDs.CAT_TL_MK_II, new CattailMKIIBehaviour(), {
			cost: 225,
			maxHealth: 200.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:cattail",
			gridLayers: [LawnGrid.LAYER_MAIN, LawnGrid.LAYER_CARRIER],
			upgradeFrom: VanillaIDs.LILY_PAD
		});
		catDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.SPIKE));
		catDef.properties.set("mvz2:shotVelocity", new Vec3(20, 0, 0));

		// 8. DiamondSpikes (upgradeFrom spike_block)
		var dSpikesDef = VanillaContent.registerContraption(engine, VanillaIDs.DIAMOND_SPIKES, new DiamondSpikesBehaviour(), {
			cost: 125,
			maxHealth: 5400.0,
			damage: 20.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:upgrade",
			gridLayers: [LawnGrid.LAYER_CARRIER, LawnGrid.LAYER_MAIN],
			upgradeFrom: VanillaIDs.SPIKE_BLOCK
		});
		dSpikesDef.properties.set("mvz2:takenCrushDamage", 600.0);
		dSpikesDef.properties.set("mvz2:isFloor", true);
		dSpikesDef.properties.set("mvz2:shell", NamespaceID.parse("mvz2:diamond"));

		// 9. BrickCannon (upgradeFrom gravelpult)
		var cannonDef = VanillaContent.registerContraption(engine, VanillaIDs.BRICK_CANNON, new BrickCannonBehaviour(), {
			cost: 500,
			maxHealth: 200.0,
			damage: 1800.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:brick_cannon",
			gridLayers: [LawnGrid.LAYER_MAIN, LawnGrid.LAYER_PROTECTOR],
			upgradeFrom: VanillaIDs.GRAVELPULT,
			isTriggerable: true,
			onTrigger: BrickCannonBehaviour.onTriggerCannon
		});
		cannonDef.properties.set("mvz2:range", 120.0);
		cannonDef.properties.set("mvz2:size", new Vec3(126, 66, 66));
		cannonDef.properties.set("mvz2:projectileId", NamespaceID.parse(VanillaIDs.CANNON_MISSILE));
		cannonDef.properties.set("mvz2:anchored_contraption", true);

		// 10. Snipenser (upgradeFrom dispenser; also used in Heavy Weapon 6-6)
		var snipeDef = VanillaContent.registerContraption(engine, VanillaIDs.SNIPENSER, new SnipenserBehaviour(), {
			cost: 100,
			maxHealth: 200.0,
			damage: 80.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:upgrade",
			upgradeFrom: VanillaIDs.DISPENSER
		});
		snipeDef.properties.set("mvz2:shotVelocity", new Vec3(20, 0, 0));

		// 11. AntiGravityPad (upgradeFrom gravity_pad)
		var antiDef = VanillaContent.registerContraption(engine, VanillaIDs.ANTI_GRAVITY_PAD, new AntiGravityPadBehaviour(), {
			cost: 125,
			maxHealth: 200.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:force_pad",
			gridLayers: [LawnGrid.LAYER_CARRIER],
			upgradeFrom: VanillaIDs.GRAVITY_PAD
		});
		antiDef.properties.set("mvz2:isFloor", true);
		antiDef.properties.set("mvz2:loyal", true);

		// 12. TimeBomb (amphibious 10s countdown chain-explosion bomb) + chain helper effect
		var bombDef = VanillaContent.registerContraption(engine, VanillaIDs.TIME_BOMB, new TimeBombBehaviour(), {
			cost: 50,
			maxHealth: 1000.0,
			damage: 18000.0,
			rechargeId: VanillaIDs.RECHARGE_VERY_LONG,
			placement: "mvz2:amphibious"
		});
		bombDef.properties.set("mvz2:range", 30.0);
		bombDef.properties.set("mvz2:no_evoke", true);
		bombDef.properties.set("mvz2:dynamite", true);
		registerEffectHelper(engine, "mvz2:time_bomb_chain", new TimeBombChainBehaviour(), 60);
	}

	// =========================================================================
	// PART 2: ALL SHARED & CHAPTER PROJECTILES
	// =========================================================================

	public static function registerProjectiles(engine:LevelEngine):Void {
		// Shared modifier behaviours attached to Wave 1 projectiles (arrow / snowball / soulfire_ball)
		var igniteBeh = new HellfireIgnitedArrowBehaviour();
		var chillBeh = new ChillProjectileBehaviour();
		var soulSplashBeh = new SoulfireSplashBehaviour();
		engine.registerBehaviour(igniteBeh);
		engine.registerBehaviour(chillBeh);
		engine.registerBehaviour(soulSplashBeh);

		// Prepend chill & hellfire-ignite before mvz2:projectile_common on arrow so they execute before removal!
		var arrowDef = engine.getEntityDefinition(VanillaIDs.ARROW);
		if (arrowDef != null) {
			prependBehaviourId(arrowDef, chillBeh.id.full);
			prependBehaviourId(arrowDef, igniteBeh.id.full);
		}
		var soulDef = engine.getEntityDefinition(VanillaIDs.SOULFIRE_BALL);
		if (soulDef != null) {
			prependBehaviourId(soulDef, soulSplashBeh.id.full);
		}
		var snowDef = engine.getEntityDefinition(VanillaIDs.SNOWBALL);
		if (snowDef != null) {
			var snowBeh = new SnowballMeltBehaviour();
			engine.registerBehaviour(snowBeh);
			prependBehaviourId(snowDef, snowBeh.id.full);
		}

		// Register ALL 46 remaining projectiles cleanly via VanillaContent.registerProjectile
		// (stripping basic mvz2:projectile_common so specialized physics/pierce/bounce/groundY/AoE run cleanly!)

		// --- Ch1 Extra Projectiles ---
		regProj(engine, VanillaIDs.MINE_TNT_SEED, new MineTNTSeedProjectile(), {damage: 0.0, gravity: 1.0});
		regProj(engine, VanillaIDs.LARGE_SNOWBALL, new LargeSnowballProjectile(), {damage: 0.0, gravity: 1.0});
		regProj(engine, VanillaIDs.FLYING_TNT, new FlyingTNTProjectile(), {damage: 1800.0, gravity: 1.0});
		regProj(engine, VanillaIDs.SHURIKEN, new MvzProjectileBehaviour(VanillaIDs.SHURIKEN, {spinSpeed: 30.0}), {damage: 20.0, gravity: 0.0});

		// --- Ch2 Dream Projectiles ---
		regProj(engine, VanillaIDs.LARGE_ARROW, new LargeArrowProjectile(), {damage: 600.0, gravity: 0.0});
		regProj(engine, VanillaIDs.SPIKE, new MvzProjectileBehaviour(VanillaIDs.SPIKE, {}), {damage: 20.0, gravity: 0.0});
		regProj(engine, VanillaIDs.SPIKE_BALL, new SpikeBallProjectile(), {damage: 100.0, gravity: 1.0});
		regProj(engine, VanillaIDs.DART, new DartProjectile(), {damage: 20.0, gravity: 0.0});
		regProj(engine, VanillaIDs.POISON_JAVELIN, new PoisonJavelinProjectile(), {damage: 40.0, gravity: 1.0});
		regProj(engine, VanillaIDs.PARABOT, new ParabotProjectile(), {damage: 30.0, gravity: 0.0});
		regProj(engine, VanillaIDs.BREAKOUT_PEARL, new BreakoutPearlProjectile(), {damage: 800.0, gravity: 0.0});

		// --- Ch3 Castle Projectiles ---
		regProj(engine, VanillaIDs.WOODEN_BALL, new WoodenBallProjectile(), {damage: 20.0, gravity: 1.0});
		regProj(engine, VanillaIDs.COBBLE, new MvzProjectileBehaviour(VanillaIDs.COBBLE, {killOnGround: false, rolls: true}), {damage: 20.0, gravity: 1.0});
		regProj(engine, VanillaIDs.BOULDER, new BoulderProjectile(), {damage: 80.0, gravity: 1.0});
		regProj(engine, VanillaIDs.GOLDEN_BALL, new GoldenBallProjectile(), {damage: 60.0, gravity: 1.0});
		regProj(engine, VanillaIDs.DIAMOND_CALTROP, new DiamondCaltropProjectile(), {damage: 100.0, gravity: 1.0, maxTimeout: 900});
		regProj(engine, VanillaIDs.COMPELLING_ORB, new CompellingOrbProjectile(), {damage: 0.0, gravity: 0.0});
		regProj(engine, VanillaIDs.SEIJA_MAGIC_BOMB, new SeijaMagicBombProjectile(), {damage: 100.0, gravity: 1.0});
		regProj(engine, VanillaIDs.SEIJA_BULLET, new SeijaBulletProjectile(), {damage: 20.0, gravity: 0.0});
		regProj(engine, VanillaIDs.WITHER_SKULL, new WitherSkullProjectile(), {damage: 60.0, gravity: 0.0});

		// --- Ch4 Mausoleum Projectiles ---
		regProj(engine, VanillaIDs.CROSSBOW_BOLT, new MvzProjectileBehaviour(VanillaIDs.CROSSBOW_BOLT, {piercing: true, maxPierce: 99, hitBothArmorAndBody: true}), {damage: 40.0, gravity: 0.0});
		regProj(engine, VanillaIDs.REFLECTION_BULLET, new MvzProjectileBehaviour(VanillaIDs.REFLECTION_BULLET, {}), {damage: 40.0, gravity: 0.0});
		regProj(engine, VanillaIDs.NOTE, new NoteProjectile(), {damage: 5.0, gravity: 0.0, maxTimeout: 900});
		regProj(engine, VanillaIDs.FIREBALL, new FireballProjectile(), {damage: 40.0, gravity: 0.0});
		regProj(engine, VanillaIDs.ICE_BOLT, new IceBoltProjectile(), {damage: 20.0, gravity: 0.0});
		regProj(engine, VanillaIDs.CHARGED_BOLT, new ChargedBoltProjectile(), {damage: 30.0, gravity: 0.0});
		regProj(engine, VanillaIDs.HELL_PLANET_OTHERWORLD, new HellPlanetProjectile(VanillaIDs.HELL_PLANET_OTHERWORLD), {damage: 999.0, gravity: 0.0});
		regProj(engine, VanillaIDs.HELL_PLANET_EARTH, new HellPlanetProjectile(VanillaIDs.HELL_PLANET_EARTH), {damage: 333.0, gravity: 0.0});
		regProj(engine, VanillaIDs.HELL_PLANET_MOON, new HellPlanetProjectile(VanillaIDs.HELL_PLANET_MOON), {damage: 111.0, gravity: 0.0});

		// --- Ch5 Ship Projectiles ---
		regProj(engine, VanillaIDs.FIRE_CHARGE, new ExplodeProjectileBehaviour(VanillaIDs.FIRE_CHARGE, 40.0, true, false), {damage: 40.0, gravity: 0.0});
		regProj(engine, VanillaIDs.BEACON_METEOR, new MeteorProjectile(), {damage: 200.0, gravity: 0.0});
		regProj(engine, VanillaIDs.FIREWORK, new FireworkProjectile(VanillaIDs.FIREWORK, 120.0), {damage: 200.0, gravity: 0.0, maxTimeout: 10});
		regProj(engine, VanillaIDs.FIREWORK_BIG, new FireworkProjectile(VanillaIDs.FIREWORK_BIG, 280.0), {damage: 200.0, gravity: 0.0, maxTimeout: 10});
		regProj(engine, VanillaIDs.FALLING_STAR, new FallingStarProjectile(), {damage: 55.0, gravity: 0.0});
		regProj(engine, VanillaIDs.EXPLOSIVE_LARGE_FIREBALL, new ExplosiveLargeFireballProjectile(), {damage: 1800.0, gravity: 0.0});

		// --- Ch6 Palace Projectiles ---
		regProj(engine, VanillaIDs.SPECTRAL_ARROW, new SpectralArrowProjectile(), {damage: 30.0, gravity: 0.0});
		regProj(engine, VanillaIDs.FLINT, new MvzProjectileBehaviour(VanillaIDs.FLINT, {killOnGround: true, ignoreShields: true}), {damage: 20.0, gravity: 1.0});
		regProj(engine, VanillaIDs.GRAVEL, new GravelProjectile(), {damage: 40.0, gravity: 1.0});
		regProj(engine, VanillaIDs.CANNON_MISSILE, new CannonMissileProjectile(), {damage: 1800.0, gravity: 0.0, maxTimeout: 60});
		regProj(engine, VanillaIDs.LOCKED_CHEST_TRASH, new LockedChestTrashProjectile(), {damage: 40.0, gravity: 1.0});
		regProj(engine, VanillaIDs.EXPLOSIVE_SOUL, new ExplosiveSoulProjectile(), {damage: 80.0, gravity: 0.0});

		// --- Ch7 Mountain & Upgrade Projectiles ---
		regProj(engine, VanillaIDs.FROZEN_ORB, new FrozenOrbProjectile(), {damage: 60.0, gravity: 0.0, maxTimeout: 60});
		regProj(engine, VanillaIDs.MEOWMERE_PROJECTILE, new MeowmereProjectile(), {damage: 80.0, gravity: 1.0, maxTimeout: 150});
		regProj(engine, VanillaIDs.AIR_SLASH, new MvzProjectileBehaviour(VanillaIDs.AIR_SLASH, {}), {damage: 20.0, gravity: 0.0});
		regProj(engine, VanillaIDs.LIGHT_BULLET, new LightBulletProjectile(), {damage: 20.0, gravity: 0.0});
		regProj(engine, VanillaIDs.HOOKSHOT, new HookshotProjectile(), {damage: 0.0, gravity: 0.0, maxTimeout: 300});
	}

	static function regProj(engine:LevelEngine, id:String, beh:EntityBehaviour, spec:ProjectileRegistration):EntityDefinition {
		spec.includeCommonBehaviour = false;
		var def = VanillaContent.registerProjectile(engine, id, beh, spec);
		stripBehaviourId(def, "mvz2:projectile_common");
		return def;
	}

	static function registerEffectHelper(engine:LevelEngine, id:String, beh:EntityBehaviour, maxTimeout:Int):EntityDefinition {
		var def = engine.getEntityDefinition(id);
		if (def == null) {
			def = new EntityDefinition(NamespaceID.parse(id), EntityTypes.EFFECT);
			def.properties.set("mvz2:maxTimeout", maxTimeout);
			engine.registerEntityDef(def);
		}
		engine.registerBehaviour(beh);
		var has = false;
		for (b in def.behaviourIds) if (b.full == beh.id.full) { has = true; break; }
		if (!has) def.behaviourIds.push(beh.id);
		return def;
	}

	static function prependBehaviourId(def:EntityDefinition, behId:String):Void {
		stripBehaviourId(def, behId);
		def.behaviourIds.unshift(NamespaceID.parse(behId));
	}

	static function stripBehaviourId(def:EntityDefinition, behId:String):Void {
		var i = def.behaviourIds.length - 1;
		while (i >= 0) {
			if (def.behaviourIds[i].full == behId) def.behaviourIds.splice(i, 1);
			i--;
		}
	}
}

// =============================================================================
// SHARED STATUS BUFFS (PARABOT, WITHER, WEAKNESS, GLOWING)
// =============================================================================

/** Exact ParabotBuff.cs: infected enemy fires parabot every 45t at uninfected allies within 360px; explodes for 500 dmg when evoked! */
class ParabotBuffDef extends BuffDefinition {
	public static final INSTANCE = new ParabotBuffDef();
	public static inline final MAX_COOLDOWN:Int = 45;
	public static inline final MAX_TIMEOUT:Int = 180;
	public static inline final EXPLODE_DAMAGE:Float = 500.0;
	public static inline final RANGE:Float = 360.0;

	public function new() {
		super(NamespaceID.parse("mvz2:parabot_buff"));
	}

	public static function infect(target:Entity, faction:Int):Void {
		if (target == null || target.removed || target.isDead) return;
		var already = target.getBool("parabotInfected", false);
		target.setBool("parabotInfected", true);
		target.setNum("parabotFaction", faction);
		target.setNum("parabotTimeout", MAX_TIMEOUT);
		if (!already) {
			target.setNum("parabotCooldown", MAX_COOLDOWN);
			target.setNum("parabotExplodeTime", 0);
			target.addBuff(new Buff(INSTANCE, -1));
		}
	}

	public static function armExplosion(target:Entity, ticks:Int = 24):Void {
		target.setNum("parabotExplodeTime", ticks);
	}

	static function explode(entity:Entity):Void {
		if (entity.getBool("parabotExploded", false)) return;
		entity.setBool("parabotExploded", true);
		var faction = Std.int(entity.getNum("parabotFaction", 0));
		var center = entity.position.clone();
		for (other in entity.level.entities) {
			if (other.removed || other.isDead) continue;
			if (other.faction == faction) continue;
			if (center.distXZ(other.position) <= 50.0) {
				entity.level.damageEntity(other, EXPLODE_DAMAGE, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, entity);
			}
		}
		entity.level.spawnVfx("explosion", center.x, center.y + 24.0, center.z, 0x99FF44, 50.0);
		entity.level.spawnEffect("parabot_explode", center.x, center.z, {radius: 50.0});
		entity.level.playSound("explosion1");
		entity.level.screenShake(10, 15);
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		var explodeTime = entity.getNum("parabotExplodeTime", 0);
		if (entity.isDead || entity.removed) {
			if (explodeTime > 0) explode(entity);
			entity.setBool("parabotInfected", false);
			buff.remainingTicks = 1;
			return;
		}

		if (explodeTime > 0) {
			explodeTime--;
			entity.setNum("parabotExplodeTime", explodeTime);
			if (explodeTime <= 0) {
				explode(entity);
				entity.setBool("parabotInfected", false);
				buff.remainingTicks = 1;
			}
			return;
		}

		// Spread cooldown (every 45 ticks)
		var cd = entity.getNum("parabotCooldown", MAX_COOLDOWN) - 1;
		if (cd <= 0) {
			cd = MAX_COOLDOWN;
			spreadParabot(entity);
		}
		entity.setNum("parabotCooldown", cd);

		// Infection duration countdown
		var t = entity.getNum("parabotTimeout", MAX_TIMEOUT) - 1;
		entity.setNum("parabotTimeout", t);
		if (t <= 0) {
			entity.setBool("parabotInfected", false);
			buff.remainingTicks = 1;
		}
	}

	function spreadParabot(entity:Entity):Void {
		var faction = Std.int(entity.getNum("parabotFaction", 0));
		var best:Null<Entity> = null;
		var bestScore = Math.POSITIVE_INFINITY;
		for (other in entity.level.entities) {
			if (other == entity || !other.canBeTargeted() || !EntityTypes.isEnemyType(other.type)) continue;
			if (other.faction == faction) continue;
			var dist = entity.position.distXZ(other.position);
			if (dist > RANGE) continue;
			var score = dist + (other.getBool("parabotInfected", false) ? 1000000.0 : 0.0);
			if (score < bestScore) {
				bestScore = score;
				best = other;
			}
		}
		if (best == null) return;
		var startPos = entity.position.add(new Vec3(0, 24, 0));
		var dx = best.position.x - startPos.x;
		var dz = best.position.z - startPos.z;
		var len = Math.sqrt(dx * dx + dz * dz);
		if (len < 0.01) len = 1.0;
		var proj = entity.level.spawn(VanillaIDs.PARABOT, startPos, entity);
		if (proj != null) {
			proj.faction = faction;
			proj.velocity.set((dx / len) * 10.0, 0.0, (dz / len) * 10.0);
			proj.properties.set("mvz2:damage", 30.0);
			proj.timeout = Std.int(Math.ceil(RANGE / 10.0));
			proj.setNum("lockedTargetId", best.id);
		}
		entity.level.playSound("bow");
	}
}

/** Wither Skull periodic wither DoT (900 ticks on non-undead targets). */
class WitherBuffDef extends BuffDefinition {
	public static final INSTANCE = new WitherBuffDef();

	public function new() {
		super(NamespaceID.parse("mvz2:wither_buff"));
	}

	public static function apply(target:Entity, ticks:Int = 900):Void {
		if (target == null || target.removed || target.isDead) return;
		if (target.properties.getBool("mvz2:undead", false)) return;
		var already = target.getNum("witherTicks", 0) > 0;
		target.setNum("witherTicks", Math.max(target.getNum("witherTicks", 0), ticks));
		if (!already) target.addBuff(new Buff(INSTANCE, -1));
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		var rem = entity.getNum("witherTicks", 0);
		if (entity.isDead || entity.removed || rem <= 0) {
			entity.setNum("witherTicks", 0);
			buff.remainingTicks = 1;
			return;
		}
		if (Std.int(rem) % 30 == 0) {
			entity.level.damageEntity(entity, 10.0, DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE | DamageEffects.NO_DAMAGE_BLINK, null);
		}
		entity.setNum("witherTicks", rem - 1);
	}
}

/** Dart / Poison Javelin weakness & Spectral Arrow glowing timer helper buff. */
class StatusTimerBuffDef extends BuffDefinition {
	public static final INSTANCE = new StatusTimerBuffDef();

	public function new() {
		super(NamespaceID.parse("mvz2:status_timer_buff"));
	}

	public static function applyWeakness(target:Entity, ticks:Int = 150):Void {
		if (target == null || target.removed || target.isDead) return;
		var had = target.getBool("hasStatusTimerBuff", false);
		target.setNum("weaknessTicks", Math.max(target.getNum("weaknessTicks", 0), ticks));
		if (!had) {
			target.setBool("hasStatusTimerBuff", true);
			target.addBuff(new Buff(INSTANCE, -1));
		}
	}

	public static function applyGlowing(target:Entity, ticks:Int = 150):Void {
		if (target == null || target.removed || target.isDead) return;
		var had = target.getBool("hasStatusTimerBuff", false);
		target.setNum("glowingTicks", Math.max(target.getNum("glowingTicks", 0), ticks));
		target.isInvisible = false;
		if (!had) {
			target.setBool("hasStatusTimerBuff", true);
			target.addBuff(new Buff(INSTANCE, -1));
		}
	}

	override public function onUpdate(buff:Buff, entity:Entity):Void {
		if (entity.isDead || entity.removed) {
			entity.setBool("hasStatusTimerBuff", false);
			buff.remainingTicks = 1;
			return;
		}
		var w = entity.getNum("weaknessTicks", 0);
		if (w > 0) entity.setNum("weaknessTicks", w - 1);
		var g = entity.getNum("glowingTicks", 0);
		if (g > 0) {
			entity.isInvisible = false;
			entity.setNum("glowingTicks", g - 1);
		}
		if (w <= 1 && g <= 1) {
			entity.setBool("hasStatusTimerBuff", false);
			buff.remainingTicks = 1;
		}
	}
}

// =============================================================================
// 12 STORE / UPGRADE CONTRAPTION BEHAVIOURS
// =============================================================================

/** 1. Infectenser (upgrade on small_dispenser): shoots Parabot; Evoke detonates all friendly Parabots! */
class InfectenserBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.INFECTENSER));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.SMALL_DISPENSER;
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(40, 46)));
	}

	override public function onEvoke(entity:Entity):Void {
		var detonatedAny = false;
		for (target in entity.level.entities) {
			if (target.removed || target.isDead) continue;
			if (!target.getBool("parabotInfected", false)) continue;
			if (Std.int(target.getNum("parabotFaction", 0)) == entity.faction) {
				ParabotBuffDef.armExplosion(target, 24);
				detonatedAny = true;
			}
		}
		if (detonatedAny) {
			entity.level.playSound("parabot_tick");
			entity.level.spawnEffect("parabot_arm", entity.position.x, entity.position.z);
		}
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			var range = entity.getModFloat("mvz2:range", 360.0);
			if (hasEnemyInLaneRange(entity, range)) {
				var pos = entity.position.add(new Vec3(25, 15, 0));
				var proj = entity.level.spawn(VanillaIDs.PARABOT, pos, entity);
				if (proj != null) {
					proj.faction = entity.faction;
					proj.velocity.set(entity.getFacingX() * 10.0, 0.0, 0.0);
					proj.properties.set("mvz2:damage", entity.getDamage());
					proj.timeout = Std.int(Math.ceil((range - 25.0) / 10.0));
				}
				entity.shootAnimTicks = 12;
				entity.level.playSound("bow");
			}
			timer.resetTime(entity.rng.nextInt(40, 46));
		}
	}

	static function hasEnemyInLaneRange(entity:Entity, range:Float):Bool {
		var lane = entity.getLane();
		var facing = entity.getFacingX();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			var dx = (e.position.x - entity.position.x) * facing;
			if (e.getLane() == lane && dx >= -10.0 && dx <= range) return true;
		}
		return false;
	}
}

/** 2. ForcePad (upgrade on gravity_pad): 4-way directional pad pushing enemies & redirecting/boosting projectiles; Trigger rotates; Evoke drags enemies! */
class ForcePadBehaviour extends EntityBehaviour {
	public static inline final DIR_RIGHT:Int = 0;
	public static inline final DIR_DOWN:Int = 1;
	public static inline final DIR_LEFT:Int = 2;
	public static inline final DIR_UP:Int = 3;
	public static inline final AFFECT_HEIGHT:Float = 64.0;
	public static inline final DRAG_RADIUS:Float = 150.0;
	public static inline final MAX_DRAG_TIMEOUT:Int = 150;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.FORCE_PAD));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.GRAVITY_PAD;
		entity.isCarrier = true;
		entity.triggerReady = true;
		entity.setNum("padDirection", DIR_RIGHT);
		entity.setField("affectedIds", ([] : Array<Int>));
		entity.setField("dragIds", ([] : Array<Int>));
		entity.setNum("dragTimeout", 0);
	}

	public static function onTriggerPad(entity:Entity):Bool {
		var dir = (Std.int(entity.getNum("padDirection", DIR_RIGHT)) + 1) % 4;
		entity.setNum("padDirection", dir);
		entity.setField("affectedIds", ([] : Array<Int>));
		entity.level.playSound("wakeup");
		entity.level.spawnEffect("force_pad_flash", entity.position.x, entity.position.z, {dir: dir});
		return true;
	}

	override public function onEvoke(entity:Entity):Void {
		var dragIds:Array<Int> = [];
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || e.type != EntityTypes.ENEMY || !entity.isHostile(e)) continue;
			if (entity.position.distXZ(e.position) < DRAG_RADIUS) {
				dragIds.push(e.id);
				entity.level.spawnEffect("magnetic_line", entity.position.x, entity.position.z, {targetId: e.id});
			}
		}
		entity.setField("dragIds", dragIds);
		if (dragIds.length > 0) {
			entity.setNum("dragTimeout", MAX_DRAG_TIMEOUT);
			entity.evoked = true;
			// Default drag target pushes enemies toward rear of lawn if UI hasn't set custom dragTargetX/Z
			if (!entity.customData.exists("dragTargetX")) {
				entity.setNum("dragTargetX", entity.level.getEntityColumnX(entity.level.maxColumnCount - 1));
				entity.setNum("dragTargetZ", entity.position.z);
			}
		}
		entity.level.playSound("magnetic");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		if (entity.evoked) {
			updateEvokeDrag(entity);
		}
		var affected:Array<Int> = entity.getField("affectedIds");
		if (affected == null) {
			affected = [];
			entity.setField("affectedIds", affected);
		}
		var dir = Std.int(entity.getNum("padDirection", DIR_RIGHT));
		var presentIds:Array<Int> = [];

		for (other in entity.level.entities) {
			if (other == entity || other.removed || other.isDead) continue;
			if (other.type != EntityTypes.ENEMY && other.type != EntityTypes.PROJECTILE) continue;
			if (other.properties.getBool("mvz2:ignore_force_pad", false)) continue;
			if (other.position.y - other.groundY > AFFECT_HEIGHT) continue;
			if (!entity.overlapsXZ(other)) continue;

			presentIds.push(other.id);
			var isStart = affected.indexOf(other.id) < 0;
			if (isStart) affected.push(other.id);

			if (other.type == EntityTypes.ENEMY) {
				affectEnemy(entity, other, dir, isStart);
			} else if (isStart) {
				affectProjectile(entity, other, dir);
			}
		}

		// Prune entities that left the pad
		var i = affected.length - 1;
		while (i >= 0) {
			if (presentIds.indexOf(affected[i]) < 0) affected.splice(i, 1);
			i--;
		}
	}

	function affectEnemy(pad:Entity, enemy:Entity, dir:Int, isStart:Bool):Void {
		var facing = pad.getFacingX();
		if (dir == DIR_RIGHT || dir == DIR_LEFT) {
			var sign = (dir == DIR_RIGHT ? 1.0 : -1.0) * facing;
			enemy.position.x += sign * 0.233333;
		} else if (isStart) {
			var pointZ = (dir == DIR_UP ? 1 : -1);
			var newLane = Std.int(Math.max(0, Math.min(pad.level.maxLaneCount - 1, pad.getLane() - pointZ)));
			enemy.position.z = pad.level.getEntityLaneZ(newLane);
		}
	}

	function affectProjectile(pad:Entity, proj:Entity, dir:Int):Void {
		var facing = pad.getFacingX();
		var nx = 0.0;
		var nz = 0.0;
		if (dir == DIR_RIGHT) nx = facing
		else if (dir == DIR_LEFT) nx = -facing
		else if (dir == DIR_UP) nz = 1.0
		else nz = -1.0;

		var speed = Math.sqrt(proj.velocity.x * proj.velocity.x + proj.velocity.z * proj.velocity.z);
		if (speed < 0.01) speed = 10.0;
		var dot = (proj.velocity.x * nx + proj.velocity.z * nz) / speed;
		if (dot >= 0.7071) { // Within 45 degrees -> knockback + speed boost!
			proj.setBool("knockback", true);
			speed += 1.0;
		}
		proj.velocity.x = nx * speed;
		proj.velocity.z = nz * speed;
		if (dir == DIR_LEFT || dir == DIR_RIGHT) {
			proj.position.z = pad.position.z;
		} else {
			proj.position.x = pad.position.x;
		}
	}

	function updateEvokeDrag(pad:Entity):Void {
		var dragIds:Array<Int> = pad.getField("dragIds");
		var tx = pad.getNum("dragTargetX", pad.position.x);
		var tz = pad.getNum("dragTargetZ", pad.position.z);
		var anyAlive = false;
		if (dragIds != null) {
			for (tid in dragIds) {
				var target = findById(pad.level, tid);
				if (target == null || target.removed || target.isDead) continue;
				anyAlive = true;
				var ty = pad.level.getGroundY(tx, tz) + 10.0;
				target.position.x = target.position.x * 0.5 + tx * 0.5;
				target.position.y = target.position.y * 0.5 + ty * 0.5;
				target.position.z = target.position.z * 0.5 + tz * 0.5;
				target.velocity.set(0, 0, 0);
			}
		}
		var rem = pad.getNum("dragTimeout", 0) - 1;
		pad.setNum("dragTimeout", rem);
		if (rem <= 0 || !anyAlive) {
			pad.evoked = false;
			pad.setField("dragIds", ([] : Array<Int>));
			pad.setNum("dragTimeout", 0);
		}
	}

	static function findById(level:LevelEngine, id:Int):Null<Entity> {
		for (e in level.entities) if (e.id == id) return e;
		return null;
	}
}

/** 3. GoldenDropper (upgrade on wooden_dropper): lobs bouncing emerald-dropping golden_ball; Evoke fires 30 golden balls! */
class GoldenDropperBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.GOLDEN_DROPPER));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.WOODEN_DROPPER;
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(40, 46)));
	}

	override public function onEvoke(entity:Entity):Void {
		var facing = entity.getFacingX();
		for (_ in 0...30) {
			var pos = entity.position.add(new Vec3(facing * 25.0, 12.0, 0));
			var ball = entity.level.spawn(VanillaIDs.GOLDEN_BALL, pos, entity);
			if (ball != null) {
				ball.faction = entity.faction;
				ball.velocity.set(
					facing * entity.rng.nextRange(10.0, 18.0),
					entity.rng.nextRange(0.0, 30.0),
					entity.rng.nextRange(-1.5, 1.5)
				);
				ball.properties.set("mvz2:damage", entity.getDamage());
			}
		}
		entity.level.playSound("launch");
		entity.level.spawnEffect("golden_fountain", entity.position.x, entity.position.z);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInLane(entity)) {
				var facing = entity.getFacingX();
				var pos = entity.position.add(new Vec3(facing * 25.0, 6.0, 0));
				var ball = entity.level.spawn(VanillaIDs.GOLDEN_BALL, pos, entity);
				if (ball != null) {
					ball.faction = entity.faction;
					ball.velocity.set(facing * 10.0, 2.0, 0.0);
					ball.properties.set("mvz2:damage", entity.getDamage());
				}
				entity.shootAnimTicks = 12;
				entity.level.playSound("click");
			}
			timer.resetTime(entity.rng.nextInt(40, 46));
		}
	}

	static function hasEnemyInLane(entity:Entity):Bool {
		var lane = entity.getLane();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() == lane && e.position.x >= entity.position.x - 10) return true;
		}
		return false;
	}
}

/** 4. SkywardBeacon (upgrade on beacon): calls down orbital skyward_beam every 3s; Trigger aims tile; Evoke triggers skyward_sky star rain! */
class SkywardBeaconBehaviour extends EntityBehaviour {
	static inline final ATTACK_INTERVAL_TICKS:Int = 90; // 3 seconds

	public function new() {
		super(NamespaceID.parse(VanillaIDs.SKYWARD_BEACON));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.BEACON;
		entity.triggerReady = true;
		entity.setNum("targetCol", -1);
		entity.setNum("targetLane", -1);
		entity.setField("shootTimer", new FrameTimer(ATTACK_INTERVAL_TICKS));
	}

	public static function onTriggerBeacon(entity:Entity):Bool {
		var nextCol = Std.int(entity.getNum("nextTargetCol", -1));
		var nextLane = Std.int(entity.getNum("nextTargetLane", -1));
		if (nextCol >= 0 && nextLane >= 0) {
			entity.setNum("targetCol", nextCol);
			entity.setNum("targetLane", nextLane);
			entity.setNum("nextTargetCol", -1);
			entity.setNum("nextTargetLane", -1);
		} else {
			// Auto-acquire frontmost hostile enemy tile
			var front:Null<Entity> = findFrontEnemy(entity);
			if (front != null) {
				entity.setNum("targetCol", Std.int(Math.max(0, Math.min(entity.level.maxColumnCount - 1, front.getColumn()))));
				entity.setNum("targetLane", Std.int(Math.max(0, Math.min(entity.level.maxLaneCount - 1, front.getLane()))));
			}
		}
		var pos = getStrikePosition(entity);
		entity.level.spawnEffect("skyward_beacon_target", pos.x, pos.z);
		return true;
	}

	override public function onEvoke(entity:Entity):Void {
		var existing:Null<Entity> = null;
		for (e in entity.level.entities) {
			if (!e.removed && e.definition.id.full == "mvz2:skyward_sky") {
				existing = e;
				break;
			}
		}
		if (existing != null) {
			existing.timeout = 900;
		} else {
			var cx = entity.level.gridLeftX + entity.level.maxColumnCount * entity.level.gridWidth * 0.5;
			var cz = entity.level.gridBottomZ + entity.level.maxLaneCount * entity.level.gridHeight * 0.5;
			var sky = entity.level.spawn("mvz2:skyward_sky", new Vec3(cx, 0, cz), entity);
			if (sky != null) {
				sky.faction = entity.faction;
				sky.timeout = 900;
			}
		}
		entity.level.playSound("sparkle");
		entity.level.spawnEffect("skyward_sky", entity.position.x, entity.position.z);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(entity.getAttackSpeed())) {
			var strikePos = getStrikePosition(entity);
			var hasTarget = false;
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
				if (Math.abs(e.position.x - strikePos.x) <= 48.0 && Math.abs(e.position.z - strikePos.z) <= 48.0) {
					hasTarget = true;
					break;
				}
			}
			// If untargeted (-1,-1), auto-strike frontmost hostile enemy on lawn!
			if (!hasTarget && Std.int(entity.getNum("targetCol", -1)) < 0) {
				var front = findFrontEnemy(entity);
				if (front != null) {
					strikePos = front.position.clone();
					hasTarget = true;
				}
			}
			if (hasTarget) {
				fireBeam(entity, strikePos);
			}
			timer.resetTime(ATTACK_INTERVAL_TICKS);
		}
	}

	function fireBeam(entity:Entity, pos:Vec3):Void {
		var dmg = entity.getModFloat("mvz2:damage", 147.0);
		if (!entity.level.isDay()) dmg *= 1.25; // Night boost!
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
			if (Math.abs(other.position.x - pos.x) <= 48.0 && Math.abs(other.position.z - pos.z) <= 48.0) {
				entity.level.damageEntity(other, dmg, DamageEffects.NONE, entity);
			}
		}
		entity.shootAnimTicks = 12;
		entity.level.playSound("lightbeam");
		entity.level.spawnEffect("skyward_beam", pos.x, pos.z, {damage: dmg});
		entity.level.spawnVfx("evoke", pos.x, 40.0, pos.z, 0xFFFFEE, 40.0);
	}

	static function getStrikePosition(entity:Entity):Vec3 {
		var tc = Std.int(entity.getNum("targetCol", -1));
		var tl = Std.int(entity.getNum("targetLane", -1));
		if (tc >= 0 && tl >= 0 && entity.level.getGrid(tc, tl) != null) {
			return entity.level.getEntityGridPosition(tc, tl);
		}
		return entity.position.clone();
	}

	static function findFrontEnemy(entity:Entity):Null<Entity> {
		var best:Null<Entity> = null;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (best == null || e.position.x < best.position.x) best = e;
		}
		return best;
	}
}

/** Exact SkywardSky.cs: rains falling_star projectiles every 3 ticks for 900 ticks (30s). */
class SkywardSkyBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:skyward_sky"));
	}

	override public function update(entity:Entity):Void {
		if (entity.removed || entity.ageTicks % 3 != 0) return;
		var level = entity.level;
		var col = entity.rng.nextInt(0, level.maxColumnCount);
		var lane = entity.rng.nextInt(0, level.maxLaneCount);
		var targetPos = level.getEntityGridPosition(col, lane);
		var vel = new Vec3(20.0, -20.0, 0.0);
		var startPos = new Vec3(targetPos.x - vel.x * 30.0, targetPos.y - vel.y * 30.0, targetPos.z);
		var star = level.spawn(VanillaIDs.FALLING_STAR, startPos, entity);
		if (star != null) {
			star.faction = entity.faction;
			star.velocity = vel;
			star.properties.set("mvz2:damage", 55.0);
		}
		if (entity.ageTicks % 12 == 0) {
			level.playSound("star");
		}
	}
}

/**
 * 5. PrismaticPylon (upgrade on amethyst_pylon):
 *   - Refracts passing friendly projectiles into 3 rainbow-enchanted light_bullets (choosing 3 of 7 modes:
 *     Red=parallel twin, Orange=ricochet+1 pierce, Yellow=firework AoE, Green=+-90 deg split, Cyan=dazzling aura, Blue=+2 pierce, Purple=homing!).
 *   - Evoke grants +4 Kaleidoscope charges (3 fan bullets at -10/0/+10 deg carrying ALL 7 rainbow modes combined!).
 */
class PrismaticPylonBehaviour extends EntityBehaviour {
	static final ALL_MODES:Array<String> = ["red", "orange", "yellow", "green", "cyan", "blue", "purple"];

	public function new() {
		super(NamespaceID.parse(VanillaIDs.PRISMATIC_PYLON));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.AMETHYST_PYLON;
		entity.setNum("kaleidoscopeCount", 0);
	}

	override public function onEvoke(entity:Entity):Void {
		var count = Std.int(entity.getNum("kaleidoscopeCount", 0)) + 4;
		entity.setNum("kaleidoscopeCount", count);
		entity.properties.set("mvz2:isLightSource", true);
		entity.level.playSound("sparkle");
		entity.level.spawnEffect("prism_evoke", entity.position.x, entity.position.z, {charges: count});
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var charges = Std.int(entity.getNum("kaleidoscopeCount", 0));
		entity.properties.set("mvz2:isLightSource", charges > 0);
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.isDead || entity.removed || other.removed) return;
		if (other.type != EntityTypes.PROJECTILE || !entity.isFriendly(other)) return;
		if (other.properties.getBool("mvz2:ignore_prismatic_pylon", false)) return;
		if (other.definition.id.full == VanillaIDs.LIGHT_BULLET) return;
		if (other.getBool("prismTransformed", false)) return;
		other.setBool("prismTransformed", true);

		var charges = Std.int(entity.getNum("kaleidoscopeCount", 0));
		if (charges > 0) {
			transformEvoked(entity, other);
			entity.setNum("kaleidoscopeCount", charges - 1);
		} else {
			transformNormal(entity, other);
		}
		entity.level.spawnEffect("prism_refract", entity.position.x, entity.position.z);
		other.remove();
	}

	function transformNormal(pylon:Entity, proj:Entity):Void {
		var pool = ALL_MODES.copy();
		var chosen:Array<String> = [];
		for (_ in 0...3) {
			var idx = pylon.rng.nextInt(0, pool.length);
			chosen.push(pool[idx]);
			pool.splice(idx, 1);
		}
		for (i in 0...chosen.length) {
			var mode = chosen[i];
			var mult = 1.0 + i * 0.25;
			var vel = new Vec3(proj.velocity.x * mult, proj.velocity.y * mult, proj.velocity.z * mult);
			if (mode == "red") {
				spawnLight(pylon, proj, offsetPerp(proj.position, vel, -10.0), vel, ["red"]);
				spawnLight(pylon, proj, offsetPerp(proj.position, vel, 10.0), vel, ["red"]);
			} else {
				spawnLight(pylon, proj, proj.position.clone(), vel, [mode]);
			}
		}
	}

	function transformEvoked(pylon:Entity, proj:Entity):Void {
		var angles = [-10.0, 0.0, 10.0];
		for (ang in angles) {
			var rad = ang * Math.PI / 180.0;
			var c = Math.cos(rad);
			var s = Math.sin(rad);
			var vel = new Vec3(
				proj.velocity.x * c - proj.velocity.z * s,
				proj.velocity.y,
				proj.velocity.x * s + proj.velocity.z * c
			);
			// Red mode duplicates each fan bullet into parallel twins with all 7 enchantments!
			spawnLight(pylon, proj, offsetPerp(proj.position, vel, -10.0), vel, ALL_MODES);
			spawnLight(pylon, proj, offsetPerp(proj.position, vel, 10.0), vel, ALL_MODES);
		}
	}

	function spawnLight(pylon:Entity, orig:Entity, pos:Vec3, vel:Vec3, modes:Array<String>):Null<Entity> {
		var b = pylon.level.spawn(VanillaIDs.LIGHT_BULLET, pos, orig.spawner != null ? orig.spawner : pylon);
		if (b == null) return null;
		b.faction = orig.faction;
		b.velocity = vel;
		b.properties.set("mvz2:damage", orig.getDamage());
		for (m in modes) {
			b.setBool("prism_" + m, true);
			if (m == "purple") {
				var spd = Math.sqrt(vel.x * vel.x + vel.z * vel.z);
				MvzProjectileBehaviour.makeHoming(b, null, spd > 1.0 ? spd : 12.0, 30.0);
			}
		}
		var extraPierce = 0;
		if (modes.indexOf("orange") >= 0) extraPierce += 1;
		if (modes.indexOf("blue") >= 0) extraPierce += 2;
		if (extraPierce > 0) b.setNum("maxPierce", extraPierce + 1);
		return b;
	}

	static function offsetPerp(pos:Vec3, vel:Vec3, dist:Float):Vec3 {
		var len = Math.sqrt(vel.x * vel.x + vel.z * vel.z);
		if (len < 0.01) return new Vec3(pos.x, pos.y, pos.z + dist);
		var px = -vel.z / len;
		var pz = vel.x / len;
		return new Vec3(pos.x + px * dist, pos.y, pos.z + pz * dist);
	}
}

/** 6. HighFrequencyPulseDispenser (upgrade on repeatenser): fires 4-arrow burst (6-arrow burst after permanent Evoke upgrade!). */
class HighFrequencyPulseDispenserBehaviour extends EntityBehaviour {
	static inline final REPEAT_COUNT:Int = 4;
	static inline final REPEAT_COUNT_UPGRADED:Int = 6;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.HIGH_FREQUENCY_PULSE_DISPENSER));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.REPEATENSER;
		entity.setBool("hfpdUpgraded", false);
		entity.setBool("gatlinAlt", false);
		entity.setNum("repeatLeft", 0);
		entity.setField("shootTimer", new FrameTimer(entity.rng.nextInt(40, 46)));
		entity.setField("repeatTimer", new FrameTimer(3));
	}

	override public function canEvoke(entity:Entity):Bool {
		return !entity.getBool("hfpdUpgraded", false);
	}

	override public function onEvoke(entity:Entity):Void {
		if (entity.getBool("hfpdUpgraded", false)) return;
		entity.setBool("hfpdUpgraded", true);
		entity.level.playSound("gun_reload");
		entity.level.playSound("power_up");
		entity.level.playSound("motor");
		entity.level.spawnEffect("hfpd_upgrade", entity.position.x, entity.position.z);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var shootTimer:FrameTimer = entity.getField("shootTimer");
		var repeatTimer:FrameTimer = entity.getField("repeatTimer");
		var repeatLeft = Std.int(entity.getNum("repeatLeft", 0));

		if (shootTimer != null && shootTimer.runToExpired(entity.getAttackSpeed())) {
			if (hasEnemyInLane(entity)) {
				var count = entity.getBool("hfpdUpgraded", false) ? REPEAT_COUNT_UPGRADED : REPEAT_COUNT;
				repeatLeft = count;
				entity.setNum("repeatLeft", repeatLeft);
				if (repeatTimer != null) {
					repeatTimer.resetTime(Std.int(Math.max(1, Math.floor(15.0 / count))));
					repeatTimer.frame = 0;
				}
			}
			shootTimer.resetTime(entity.rng.nextInt(40, 46));
		}

		if (repeatLeft > 0 && repeatTimer != null && repeatTimer.runToExpired(entity.getAttackSpeed())) {
			fireArrow(entity);
			entity.setNum("repeatLeft", repeatLeft - 1);
			repeatTimer.reset();
		}
	}

	function fireArrow(entity:Entity):Void {
		entity.setBool("gatlinAlt", !entity.getBool("gatlinAlt", false));
		var facing = entity.getFacingX();
		var pos = entity.position.add(new Vec3(facing * 25.0, 30.0, 0.0));
		var arrow = entity.level.spawn(VanillaIDs.ARROW, pos, entity);
		if (arrow != null) {
			arrow.faction = entity.faction;
			arrow.velocity.set(facing * 10.0, 0.0, 0.0);
			arrow.properties.set("mvz2:damage", entity.getDamage());
			arrow.properties.set("mvz2:gravity", 0.0);
			arrow.properties.set("mvz2:friction", 0.0);
		}
		entity.shootAnimTicks = 8;
		entity.level.playSound("bow");
	}

	static function hasEnemyInLane(entity:Entity):Bool {
		var lane = entity.getLane();
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			if (e.getLane() == lane && e.position.x >= entity.position.x - 10) return true;
		}
		return false;
	}
}

/** 7. CattailMKII / cat_tl_mk_ii (upgrade on lily_pad): fires 2 homing anti-air spikes across all lanes; Evoke fires 9 bouncing Meowmere projectiles! */
class CattailMKIIBehaviour extends EntityBehaviour {
	static inline final STATE_CAT_IDLE:Int = 0;
	static inline final STATE_CAT_SHOOT1:Int = 1;
	static inline final STATE_CAT_SHOOT2:Int = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.CAT_TL_MK_II));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.LILY_PAD;
		entity.isAquatic = true;
		entity.isCarrier = true;
		entity.setNum("catState", STATE_CAT_IDLE);
		entity.setField("catTimer", new FrameTimer(23));
	}

	override public function onEvoke(entity:Entity):Void {
		var dmg = entity.getDamage() * 4.0;
		for (i in 0...9) {
			var rad = (i * 40.0) * Math.PI / 180.0;
			var vx = Math.cos(rad) * 20.0;
			var vz = Math.sin(rad) * 20.0;
			var proj = entity.level.spawn(VanillaIDs.MEOWMERE_PROJECTILE, entity.position.add(new Vec3(0, 24, 0)), entity);
			if (proj != null) {
				proj.faction = entity.faction;
				proj.velocity.set(vx, 10.0, vz);
				proj.properties.set("mvz2:damage", dmg);
			}
		}
		entity.level.playSound("meowmere");
		entity.level.spawnEffect("meowmere_burst", entity.position.x, entity.position.z);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var timer:FrameTimer = entity.getField("catTimer");
		if (timer == null) return;
		var st = Std.int(entity.getNum("catState", STATE_CAT_IDLE));
		if (!timer.runToExpired(entity.getAttackSpeed())) return;

		switch (st) {
			case STATE_CAT_IDLE:
				var target = findPriorityTarget(entity);
				if (target != null) {
					entity.setNum("catTargetId", target.id);
					entity.setNum("catState", STATE_CAT_SHOOT1);
					timer.resetTime(10);
				} else {
					timer.resetTime(23);
				}
			case STATE_CAT_SHOOT1:
				fireHomingSpike(entity);
				entity.setNum("catState", STATE_CAT_SHOOT2);
				timer.resetTime(12);
			default:
				fireHomingSpike(entity);
				entity.setNum("catState", STATE_CAT_IDLE);
				timer.resetTime(23);
		}
	}

	function fireHomingSpike(entity:Entity):Void {
		var tid = Std.int(entity.getNum("catTargetId", -1));
		var target:Null<Entity> = null;
		for (e in entity.level.entities) {
			if (e.id == tid && e.canBeTargeted()) { target = e; break; }
		}
		if (target == null) target = findPriorityTarget(entity);

		var pos = entity.position.add(new Vec3(-20.0 * entity.getFacingX(), 30.0, 0.0));
		var spike = entity.level.spawn(VanillaIDs.SPIKE, pos, entity);
		if (spike != null) {
			spike.faction = entity.faction;
			spike.properties.set("mvz2:damage", entity.getDamage());
			var dirX = target != null ? (target.position.x - pos.x) : entity.getFacingX();
			var dirZ = target != null ? (target.position.z - pos.z) : 0.0;
			var len = Math.sqrt(dirX * dirX + dirZ * dirZ);
			if (len < 0.01) { dirX = entity.getFacingX(); dirZ = 0.0; len = 1.0; }
			spike.velocity.set((dirX / len) * 20.0, 0.0, (dirZ / len) * 20.0);
			MvzProjectileBehaviour.makeHoming(spike, target, 20.0, 30.0);
		}
		entity.shootAnimTicks = 10;
		entity.level.playSound("shot");
	}

	static function findPriorityTarget(entity:Entity):Null<Entity> {
		var best:Null<Entity> = null;
		var bestPriority = Math.POSITIVE_INFINITY;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			var prio = entity.position.distXZ(e.position);
			if (e.isFlying || (e.position.y - e.groundY) >= 40.0) prio -= 10000.0;
			if (prio < bestPriority) {
				bestPriority = prio;
				best = e;
			}
		}
		return best;
	}
}

/** 8. DiamondSpikes (upgrade on spike_block): 5400 HP rapid ground spikes (15t); destroys vehicles; Evoke pulls lane enemies & scatters 30 diamond caltrops! */
class DiamondSpikesBehaviour extends EntityBehaviour {
	static inline final ATTACK_COOLDOWN:Int = 15;
	static inline final EVOKE_DURATION:Int = 120;
	static inline final EVOKE_COOLDOWN:Int = 2;
	static inline final MAX_CALTROPS:Int = 100;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.DIAMOND_SPIKES));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.SPIKE_BLOCK;
		var atk = new FrameTimer(ATTACK_COOLDOWN);
		atk.frame = 1;
		entity.setField("attackTimer", atk);
		entity.setField("evokeTimer", new FrameTimer(EVOKE_DURATION));
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.resetTime(EVOKE_DURATION);
		var at:FrameTimer = entity.getField("attackTimer");
		if (at != null) at.resetTime(EVOKE_COOLDOWN);

		// Scatter up to 30 diamond caltrops in 3 concentric 10-caltrop rings (capped at 100 total on lawn)
		var existing = 0;
		for (e in entity.level.entities) {
			if (!e.removed && e.definition.id.full == VanillaIDs.DIAMOND_CALTROP) existing++;
		}
		var count = Std.int(Math.min(30, Math.max(0, MAX_CALTROPS - existing)));
		for (i in 0...count) {
			var layer = Std.int(Math.floor(i / 10));
			var idx = i % 10;
			var rad = (idx * 36.0) * Math.PI / 180.0;
			var spd = 3.0 + layer * 2.0;
			var caltrop = entity.level.spawn(VanillaIDs.DIAMOND_CALTROP, entity.position.add(new Vec3(0, 16, 0)), entity);
			if (caltrop != null) {
				caltrop.faction = entity.faction;
				caltrop.velocity.set(Math.cos(rad) * spd, 10.0, Math.sin(rad) * spd);
				caltrop.properties.set("mvz2:damage", entity.getDamage() * 5.0);
			}
		}
		entity.level.playSound("fling");
		entity.level.spawnEffect("diamond_spike_particles", entity.position.x, entity.position.z);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var atk:FrameTimer = entity.getField("attackTimer");
		if (atk == null) return;

		if (entity.evoked) {
			var lane = entity.getLane();
			var laneEnemies:Array<Entity> = [];
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
				if (e.getLane() != lane || e.isFlying || (e.position.y - e.groundY) > 20.0) continue;
				laneEnemies.push(e);
			}
			// Pull grounded enemies in lane toward spikes
			for (e in laneEnemies) {
				if (e.type == EntityTypes.ENEMY) {
					var dx = entity.position.x - e.position.x;
					if (Math.abs(dx) > 10.0) e.position.x += (dx > 0 ? 10.0 : -10.0);
				}
			}
			if (atk.runToExpired(entity.getAttackSpeed())) {
				atk.resetTime(EVOKE_COOLDOWN);
				var dmg = entity.getDamage();
				for (e in laneEnemies) {
					entity.level.damageEntity(e, dmg, DamageEffects.IGNORE_ARMOR, entity);
				}
				entity.level.spawnEffect("diamond_spike_particles", entity.position.x, entity.position.z);
			}
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null && et.runToExpired()) {
				entity.evoked = false;
				atk.resetTime(ATTACK_COOLDOWN);
			}
			return;
		}

		if (atk.runToExpired(entity.getAttackSpeed())) {
			var hitAny = false;
			var dmg = entity.getDamage();
			for (e in entity.level.entities) {
				if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
				if (e.isFlying || (e.position.y - e.groundY) > 20.0) continue;
				if (!entity.overlapsXZ(e)) continue;
				hitAny = true;
				var eid = e.definition.id.full;
				if (eid == VanillaIDs.HELL_CHARIOT || eid == VanillaIDs.AXOLOTL_SUIT) {
					// Punctures vehicle instantly while taking crush damage (600 HP out of 5400)
					entity.level.damageEntity(e, 1000000.0, DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, entity);
					entity.takeDamage(new DamageInput(entity.getModFloat("mvz2:takenCrushDamage", 600.0), DamageEffects.CRUSH | DamageEffects.IGNORE_ARMOR, e));
				} else {
					entity.level.damageEntity(e, dmg, DamageEffects.IGNORE_ARMOR, entity);
				}
			}
			if (hitAny) {
				entity.shootAnimTicks = 8;
				atk.resetTime(ATTACK_COOLDOWN);
			}
		}
	}
}

/** 9. BrickCannon (upgrade on gravelpult): manual Trigger artillery firing cannon_missile (1800 AoE); Evoke reloads immediately & arms 36-fireball Danger warhead! */
class BrickCannonBehaviour extends EntityBehaviour {
	public static inline final STATE_BC_IDLE:Int = 0;
	public static inline final STATE_BC_RELOAD:Int = 1;
	public static inline final STATE_BC_LAUNCH:Int = 2;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.BRICK_CANNON));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.GRAVELPULT;
		entity.setBool("noMissile", true);
		entity.setBool("danger", false);
		entity.setNum("bcState", STATE_BC_IDLE);
		entity.setNum("bcSub", 0);
		entity.setField("bcTimer", new FrameTimer(150)); // 5s initial reload
		entity.triggerReady = false;
	}

	public static function onTriggerCannon(entity:Entity):Bool {
		if (Std.int(entity.getNum("bcState", STATE_BC_IDLE)) != STATE_BC_IDLE) return false;
		if (entity.getBool("noMissile", true)) return false;

		var tx = entity.getNum("aimTargetX", -1.0);
		var tz = entity.getNum("aimTargetZ", -1.0);
		if (tx < 0 || tz < 0) {
			// Auto-target densest / frontmost hostile enemy cluster!
			var target = findBestBombTarget(entity);
			if (target != null) {
				tx = target.position.x;
				tz = target.position.z;
			} else {
				tx = entity.level.getEntityColumnX(entity.level.maxColumnCount - 2);
				tz = entity.position.z;
			}
		}
		entity.setNum("launchTargetX", tx);
		entity.setNum("launchTargetZ", tz);
		entity.setNum("aimTargetX", -1.0);
		entity.setNum("aimTargetZ", -1.0);
		entity.setNum("bcState", STATE_BC_LAUNCH);
		entity.setNum("bcSub", 0);
		entity.triggerReady = false;
		var t:FrameTimer = entity.getField("bcTimer");
		if (t != null) t.resetTime(40); // 1.333s launch windup
		return true;
	}

	override public function canEvoke(entity:Entity):Bool {
		return Std.int(entity.getNum("bcState", STATE_BC_IDLE)) != STATE_BC_LAUNCH && !entity.getBool("danger", false);
	}

	override public function onEvoke(entity:Entity):Void {
		entity.setBool("danger", true);
		// Reload immediately if waiting in idle
		if (entity.getBool("noMissile", true) && Std.int(entity.getNum("bcState", STATE_BC_IDLE)) == STATE_BC_IDLE) {
			var t:FrameTimer = entity.getField("bcTimer");
			if (t != null) t.frame = 0;
		}
		entity.level.playSound("reverse_vampire");
		entity.level.spawnEffect("brick_cannon_danger", entity.position.x, entity.position.z);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var t:FrameTimer = entity.getField("bcTimer");
		if (t == null) return;
		var st = Std.int(entity.getNum("bcState", STATE_BC_IDLE));
		var sub = Std.int(entity.getNum("bcSub", 0));

		switch (st) {
			case STATE_BC_IDLE:
				if (entity.getBool("noMissile", true)) {
					entity.triggerReady = false;
					if (t.runToExpired(entity.getAttackSpeed())) {
						entity.setNum("bcState", STATE_BC_RELOAD);
						entity.setNum("bcSub", 0);
						t.resetTime(30);
					}
				} else {
					entity.triggerReady = true;
				}
			case STATE_BC_RELOAD:
				if (t.runToExpired(entity.getAttackSpeed())) {
					if (sub == 0) {
						entity.level.playSound("gun_reload");
						entity.setBool("noMissile", false);
						entity.setNum("bcSub", 1);
						t.resetTime(15);
					} else {
						entity.setNum("bcState", STATE_BC_IDLE);
						entity.triggerReady = true;
					}
				}
			case STATE_BC_LAUNCH:
				if (t.runToExpired(entity.getAttackSpeed())) {
					if (sub == 0) {
						launchMissile(entity);
						entity.setBool("noMissile", true);
						entity.setBool("danger", false);
						entity.setNum("bcSub", 1);
						t.resetTime(30);
					} else {
						entity.setNum("bcState", STATE_BC_IDLE);
						t.resetTime(900); // 30s reload
					}
				}
			default:
				entity.setNum("bcState", STATE_BC_IDLE);
		}
	}

	function launchMissile(entity:Entity):Void {
		var isDanger = entity.getBool("danger", false);
		var pos = entity.position.add(new Vec3(-40.0 * entity.getFacingX(), 100.0, 5.0));
		var missile = entity.level.spawn(VanillaIDs.CANNON_MISSILE, pos, entity);
		if (missile != null) {
			missile.faction = entity.faction;
			missile.velocity.set(0.0, 30.0, 0.0);
			missile.properties.set("mvz2:damage", entity.getDamage());
			missile.properties.set("mvz2:range", entity.getModFloat("mvz2:range", 120.0));
			missile.setNum("targetX", entity.getNum("launchTargetX", entity.position.x + 240.0));
			missile.setNum("targetZ", entity.getNum("launchTargetZ", entity.position.z));
			missile.setNum("variant", isDanger ? 1 : 0);
		}
		entity.level.playSound("launch");
		entity.level.spawnEffect("cannon_launch", pos.x, pos.z);
	}

	static function findBestBombTarget(entity:Entity):Null<Entity> {
		var best:Null<Entity> = null;
		var bestScore = -1.0;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			var cluster = 0.0;
			for (o in entity.level.entities) {
				if (!o.canBeTargeted() || !EntityTypes.isEnemyType(o.type) || !entity.isHostile(o)) continue;
				if (e.position.distXZ(o.position) <= 120.0) cluster += 1.0 + (o.health / 400.0);
			}
			if (cluster > bestScore) {
				bestScore = cluster;
				best = e;
			}
		}
		return best;
	}
}

/** 10. Snipenser (upgrade on dispenser; also 6-6 Heavy Weapon turret): 80-dmg directional turret with rapid (0..4) & spread (0..4) upgrades! */
class SnipenserBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse(VanillaIDs.SNIPENSER));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.DISPENSER;
		entity.setNum("rapidLevel", 0);
		entity.setNum("spreadLevel", 0);
		entity.setNum("aimDeg", 0.0);
		entity.setField("shootTimer", new FrameTimer(10));
		entity.setField("evokeTimer", new FrameTimer(60));
	}

	override public function onEvoke(entity:Entity):Void {
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.resetTime(60);
		entity.evoked = true;
		entity.level.playSound("gun_reload");
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		// When controlled by HeavyWeaponRunner, let HeavyWeaponRunner handle rail fire without duplicating
		if (entity.getField("heavyWeaponSnipenser") == true) return;

		var rapid = Std.int(entity.getNum("rapidLevel", 0));
		var spdMult = entity.getAttackSpeed() * (1.0 + rapid * 0.25);

		if (entity.evoked) {
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null) {
				et.run();
				if (et.passedInterval(4)) {
					var target = findNearestHostile(entity);
					if (target != null) updateAimToward(entity, target.position.x, target.position.z);
					shootSpread(entity, 5, 28.0);
				}
				if (et.expired) entity.evoked = false;
			}
			return;
		}

		var timer:FrameTimer = entity.getField("shootTimer");
		if (timer == null) return;
		if (timer.runToExpired(spdMult)) {
			var target = findNearestHostile(entity);
			if (target != null) {
				if (entity.customData.exists("aimX") && entity.customData.exists("aimZ")) {
					updateAimToward(entity, entity.getNum("aimX", target.position.x), entity.getNum("aimZ", target.position.z));
				} else {
					updateAimToward(entity, target.position.x, target.position.z);
				}
				var spread = Std.int(entity.getNum("spreadLevel", 0)) + 1;
				shootSpread(entity, spread, 20.0);
				timer.resetTime(10);
			}
		}
	}

	function updateAimToward(entity:Entity, tx:Float, tz:Float):Void {
		var rad = Math.atan2(tz - entity.position.z, tx - entity.position.x);
		entity.setNum("aimDeg", rad * 180.0 / Math.PI);
	}

	function shootSpread(entity:Entity, count:Int, speed:Float):Void {
		var baseDeg = entity.getNum("aimDeg", 0.0);
		var startOff = -5.0 * ((count - 1) * 0.5);
		for (i in 0...count) {
			var rad = (baseDeg + startOff + i * 5.0) * Math.PI / 180.0;
			var pos = entity.position.add(new Vec3(Math.cos(rad) * 24.0, 28.0, Math.sin(rad) * 24.0));
			var arrow = entity.level.spawn(VanillaIDs.ARROW, pos, entity);
			if (arrow != null) {
				arrow.faction = entity.faction;
				arrow.velocity.set(Math.cos(rad) * speed, 0.0, Math.sin(rad) * speed);
				arrow.properties.set("mvz2:damage", entity.getDamage());
				arrow.properties.set("mvz2:gravity", 0.0);
				arrow.properties.set("mvz2:friction", 0.0);
			}
		}
		entity.shootAnimTicks = 8;
		entity.level.playSound("bow");
	}

	static function findNearestHostile(entity:Entity):Null<Entity> {
		var best:Null<Entity> = null;
		var bestDist = Math.POSITIVE_INFINITY;
		for (e in entity.level.entities) {
			if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !entity.isHostile(e)) continue;
			var d = entity.position.distXZ(e.position);
			if (d < bestDist) { bestDist = d; best = e; }
		}
		return best;
	}
}

/** 11. AntiGravityPad (upgrade on gravity_pad): strips enemy helmets & levitates them; Evoke expands height to 640 and launches enemies upward for 5s! */
class AntiGravityPadBehaviour extends EntityBehaviour {
	static inline final AFFECT_HEIGHT:Float = 64.0;
	static inline final EVOKED_AFFECT_HEIGHT:Float = 640.0;
	static inline final EVOKED_TICKS:Int = 150;

	public function new() {
		super(NamespaceID.parse(VanillaIDs.ANTI_GRAVITY_PAD));
	}

	override public function init(entity:Entity):Void {
		entity.isUpgrade = true;
		entity.upgradeBaseId = VanillaIDs.GRAVITY_PAD;
		entity.isCarrier = true;
		entity.setField("evokeTimer", new FrameTimer(EVOKED_TICKS));
	}

	override public function onEvoke(entity:Entity):Void {
		entity.evoked = true;
		var et:FrameTimer = entity.getField("evokeTimer");
		if (et != null) et.resetTime(EVOKED_TICKS);
		entity.level.playSound("magnetic");
		entity.level.spawnEffect("anti_gravity_beam", entity.position.x, entity.position.z);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead) return;
		var maxH = entity.evoked ? EVOKED_AFFECT_HEIGHT : AFFECT_HEIGHT;

		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || other.type != EntityTypes.ENEMY || !entity.isHostile(other)) continue;
			if (!entity.overlapsXZ(other)) continue;
			if (other.position.y - other.groundY > maxH) continue;

			// Strip helmet armor!
			if (other.mainArmor != null) {
				var armorId = other.mainArmor.definition.id.full;
				other.mainArmor = null;
				entity.level.spawnVfx("broken_armor", other.position.x, other.position.y + 68.0, other.position.z, 0xFFFFFF, 24, armorId);
				entity.level.playSound("magnetic");
			}

			// Anti-gravity levitation
			other.properties.set("mvz2:gravity", 0.0);
			if (entity.evoked) {
				other.velocity.y += 3.0;
			} else if (other.position.y < other.groundY + 28.0) {
				other.velocity.y = Math.max(other.velocity.y, 1.5);
			}
		}

		if (entity.evoked) {
			var et:FrameTimer = entity.getField("evokeTimer");
			if (et != null && et.runToExpired()) {
				entity.evoked = false;
			}
		}
	}
}

/** 12. TimeBomb (amphibious 10s countdown bomb): ticks down 300t (or detonates on Fire death), unleashing 18000-dmg chain explosion Left & Right across the lane! */
class TimeBombBehaviour extends EntityBehaviour {
	static inline final EXPLOSION_TICKS:Int = 300; // 10 seconds

	public function new() {
		super(NamespaceID.parse(VanillaIDs.TIME_BOMB));
	}

	override public function canEvoke(entity:Entity):Bool return false;

	override public function init(entity:Entity):Void {
		entity.setField("boomTimer", new FrameTimer(EXPLOSION_TICKS));
		entity.setBool("detonated", false);
	}

	override public function update(entity:Entity):Void {
		if (entity.isDead || entity.removed) return;
		var t:FrameTimer = entity.getField("boomTimer");
		if (t == null) return;
		t.run();
		if (t.passedInterval(30)) {
			entity.level.playSound("time_bomb_tick");
		}
		if (t.frame == 40 || t.frame == 20) {
			entity.level.playSound("parabot_tick");
		}
		entity.armProgress = t.getProgress();
		if (t.expired) {
			detonate(entity);
		}
	}

	override public function postDeath(entity:Entity, info:DeathInfo):Void {
		if ((info.effects & DamageEffects.FIRE) != 0 && !entity.getBool("detonated", false)) {
			detonate(entity);
		}
	}

	public static function detonate(entity:Entity):Void {
		if (entity.getBool("detonated", false)) return;
		entity.setBool("detonated", true);
		var range = entity.getModFloat("mvz2:range", 30.0);
		var dmg = entity.getDamage();
		explodeAt(entity.level, entity.position.clone(), range, dmg, entity.faction, entity);

		var chain = entity.level.spawn("mvz2:time_bomb_chain", entity.position.clone(), entity);
		if (chain != null) {
			chain.faction = entity.faction;
			chain.setNum("centerCol", entity.getColumn());
			chain.setNum("lane", entity.getLane());
			chain.setNum("step", 1);
			chain.setNum("range", range);
			chain.setNum("damage", dmg);
		}
		entity.level.playSound("time_bomb_explosion");
		entity.level.screenShake(10, 15);
		entity.die(new DeathInfo(entity, DamageEffects.EXPLOSION));
		entity.remove();
	}

	public static function explodeAt(level:LevelEngine, pos:Vec3, range:Float, dmg:Float, faction:Int, ?source:Entity):Void {
		var hitRadius = range + 40.0;
		for (other in level.entities) {
			if (other.removed || other.isDead || other.faction == faction) continue;
			if (!EntityTypes.isEnemyType(other.type) && other.type != EntityTypes.OBSTACLE && other.type != EntityTypes.PLANT) continue;
			if (pos.distXZ(other.position) <= hitRadius) {
				level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, source);
			}
		}
		level.spawnVfx("explosion", pos.x, pos.y + 24.0, pos.z, 0xFF4411, hitRadius);
		level.spawnEffect("time_bomb_blast", pos.x, pos.z, {radius: hitRadius});
	}
}

/** Propagates TimeBomb chain explosion 1 column Left & Right per tick until lawn boundaries. */
class TimeBombChainBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:time_bomb_chain"));
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;
		var centerCol = Std.int(entity.getNum("centerCol", 0));
		var lane = Std.int(entity.getNum("lane", 0));
		var step = Std.int(entity.getNum("step", 1));
		var range = entity.getNum("range", 30.0);
		var dmg = entity.getNum("damage", 18000.0);

		var leftCol = centerCol - step;
		var rightCol = centerCol + step;
		var any = false;
		if (leftCol >= 0) {
			TimeBombBehaviour.explodeAt(entity.level, entity.level.getEntityGridPosition(leftCol, lane), range, dmg, entity.faction, entity);
			any = true;
		}
		if (rightCol < entity.level.maxColumnCount) {
			TimeBombBehaviour.explodeAt(entity.level, entity.level.getEntityGridPosition(rightCol, lane), range, dmg, entity.faction, entity);
			any = true;
		}
		if (!any) {
			entity.remove();
		} else {
			entity.setNum("step", step + 1);
		}
	}
}

// =============================================================================
// SHARED PROJECTILE MODIFIERS (HELLFIRE IGNITE, CHILL, SOULFIRE SPLASH, SNOWBALL MELT)
// =============================================================================

/** Exact HellfireIgnitedArrowBehaviour.cs: ignites arrows/large_arrow/spectral_arrow (2x fire dmg or 3x cursed + splash!). */
class HellfireIgnitedArrowBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:hellfire_ignited_arrow"));
	}

	public static function ignite(proj:Entity, cursed:Bool = false):Void {
		if (proj == null || proj.removed) return;
		if (proj.getBool("chilled", false)) {
			proj.setBool("chilled", false);
			return;
		}
		var prev = Std.int(proj.getNum("ignited", 0));
		var next = cursed ? 2 : (prev < 1 ? 1 : prev);
		if (next > prev) {
			var mult = (prev == 0) ? (cursed ? 3.0 : 2.0) : 1.5;
			proj.properties.set("mvz2:damage", proj.getDamage() * mult);
			proj.setNum("ignited", next);
			proj.properties.set("mvz2:isLightSource", true);
			proj.properties.set("mvz2:lightColor", cursed ? "#00FFFF" : "#FF7F00");
		}
	}

	override public function update(entity:Entity):Void {
		var ignited = Std.int(entity.getNum("ignited", 0));
		if (ignited == 1) {
			var g = entity.level.getGrid(entity.getColumn(), entity.getLane());
			if (g != null && g.isWater && entity.position.y <= entity.groundY + 4.0) {
				entity.setNum("ignited", 0);
				entity.properties.set("mvz2:damage", entity.getDamage() * 0.5);
			}
		}
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		var ignited = Std.int(entity.getNum("ignited", 0));
		if (ignited <= 0 || entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) return;

		// Thaw target + deal AoE fire splash (1/4 dmg normal, 1/2 dmg cursed)
		other.frozenTicks = 0;
		other.chilledTicks = 0;
		var splashMult = (ignited >= 2) ? 0.5 : 0.25;
		var splashDmg = entity.getDamage() * splashMult;
		for (t in entity.level.entities) {
			if (t == other || !t.canBeTargeted() || !entity.isHostile(t)) continue;
			if (entity.faction == 0 && !EntityTypes.isEnemyType(t.type)) continue;
			if (entity.position.distXZ(t.position) <= 40.0) {
				entity.level.damageEntity(t, splashDmg, DamageEffects.FIRE | DamageEffects.MUTE, entity);
			}
		}
		entity.level.spawnEffect(ignited >= 2 ? "soulfire" : "fireburn", entity.position.x, entity.position.z);
	}
}

/** Exact ChillProjectileBehaviour.cs: applies chill (300t) on hit when arrow/projectile is chilled. */
class ChillProjectileBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:projectile_chill"));
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (!entity.getBool("chilled", false)) return;
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		other.applyChill(300);
	}
}

/** Exact SoulfireBall.cs AoE splash: deals 1/4 fire damage to nearby hostiles within radius 40! */
class SoulfireSplashBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:soulfire_splash"));
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (entity.removed || other.removed || other.isDead || !entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		var splashDmg = entity.getDamage() * 0.25;
		for (t in entity.level.entities) {
			if (t == other || !t.canBeTargeted() || !entity.isHostile(t)) continue;
			if (entity.faction == 0 && !EntityTypes.isEnemyType(t.type)) continue;
			if (entity.position.distXZ(t.position) <= 40.0) {
				entity.level.damageEntity(t, splashDmg, DamageEffects.FIRE | DamageEffects.MUTE, entity);
			}
		}
		entity.level.spawnEffect("soulfire", entity.position.x, entity.position.z);
	}
}

/** Exact Snowball.cs Hellfire melt flag. */
class SnowballMeltBehaviour extends EntityBehaviour {
	public function new() {
		super(NamespaceID.parse("mvz2:snowball_melt"));
	}
}

// =============================================================================
// UNIFIED SHARED PROJECTILE BASE CLASS (LOBBED, HOMING, PIERCING, KNOCKBACK, SPLASH, CHILL, FIRE)
// =============================================================================

typedef ProjectileConfig = {
	?piercing:Bool,
	?maxPierce:Int,
	?killOnGround:Bool,
	?noHitEntities:Bool,
	?noDestroyOutsideLawn:Bool,
	?ignoreShields:Bool,
	?rolls:Bool,
	?hitBothArmorAndBody:Bool,
	?spinSpeed:Float,
	?damageEffects:Int
};

/**
 * Unified MVZ2 Projectile base behaviour cleanly handling:
 *   - Parabolic lobbed arcs & groundY impact callbacks (onGroundContact)
 *   - Homing target steering (makeHoming)
 *   - Piercing hit-ID tracking (maxPierce)
 *   - Knockback (ForcePad / Boulder)
 *   - Chill/Freeze, Fire/Hellfire, Ghost darkness resistance, Shield-bypass, Timeout expiration hooks
 */
class MvzProjectileBehaviour extends EntityBehaviour {
	final cfg:ProjectileConfig;

	public function new(id:String, cfg:ProjectileConfig) {
		super(NamespaceID.parse(id));
		this.cfg = cfg;
	}

	// ---- Public Static Helpers for Ch2-Ch7 Contraptions & Enemies ----

	public static function makeHoming(proj:Entity, ?target:Entity, speed:Float = 16.0, turnRateDeg:Float = 30.0):Void {
		if (proj == null) return;
		proj.setBool("homing", true);
		proj.setNum("homingSpeed", speed);
		proj.setNum("homingTurnRate", turnRateDeg);
		proj.setBool("ignoreShields", true);
		if (target != null) proj.setNum("homingTargetId", target.id);
	}

	public static function ignite(proj:Entity, cursed:Bool = false):Void {
		HellfireIgnitedArrowBehaviour.ignite(proj, cursed);
	}

	public static function chill(proj:Entity):Void {
		if (proj == null) return;
		proj.setBool("chilled", true);
		proj.setNum("ignited", 0);
	}

	public static function applyKnockback(proj:Entity, force:Float = 5.0):Void {
		if (proj == null) return;
		proj.setBool("knockback", true);
		proj.setNum("knockbackForce", force);
	}

	/** Computes an exact parabolic launch velocity hitting targetPos with given peak arcHeight & gravity. */
	public static function launchLobbed(proj:Entity, targetPos:Vec3, arcHeight:Float = 80.0, gravity:Float = 1.0):Void {
		if (proj == null) return;
		var g = gravity > 0.01 ? gravity : 1.0;
		proj.properties.set("mvz2:gravity", g);
		var startY = proj.position.y;
		var peakY = Math.max(startY, targetPos.y) + arcHeight;
		var tUp = Math.sqrt(2.0 * Math.max(1.0, peakY - startY) / g);
		var tDown = Math.sqrt(2.0 * Math.max(1.0, peakY - targetPos.y) / g);
		var totalT = Math.max(6.0, tUp + tDown);
		proj.velocity.set(
			(targetPos.x - proj.position.x) / totalT,
			g * tUp,
			(targetPos.z - proj.position.z) / totalT
		);
	}

	override public function update(entity:Entity):Void {
		if (entity.removed) return;

		// 1. Homing steering (exact HomingProjectileBuff.cs)
		if (entity.getBool("homing", false)) {
			updateHoming(entity);
		}

		// 2. Spin angle tracking
		if (cfg.spinSpeed != null && cfg.spinSpeed != 0) {
			entity.setNum("rotZ", (entity.getNum("rotZ", 0.0) + cfg.spinSpeed) % 360.0);
		}

		// 3. Out-of-bounds cleanup
		var noDestroyOut = cfg.noDestroyOutsideLawn == true || entity.properties.getBool("mvz2:noDestroyOutsideLawn", false);
		if (!noDestroyOut) {
			var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 140.0 : 1220.0;
			if (entity.position.x > maxX || entity.position.x < -40.0 || entity.position.z < -80.0 || entity.position.z > entity.level.getGridTopZ() + 140.0) {
				entity.remove();
				return;
			}
		}

		// 4. Ground contact detection (runs right before Entity.hx physics clamps y -> floorY!)
		var floorY = entity.groundY < 0.0 ? 0.0 : entity.groundY;
		var nextY = entity.position.y + entity.velocity.y;
		if (entity.velocity.y < 0.0 && nextY <= floorY + 0.01) {
			onGroundContact(entity, entity.velocity.y);
			if (entity.removed) return;
		} else if (cfg.killOnGround == true && entity.ageTicks > 1 && entity.position.y <= floorY + 0.01 && entity.velocity.y <= 0.0) {
			onGroundContact(entity, 0.0);
			if (entity.removed) return;
		}

		// 5. Timeout hook right before Entity.hx deletes at timeout <= 0
		if (entity.timeout == 1) {
			onTimeoutExpire(entity);
		}
	}

	function updateHoming(proj:Entity):Void {
		var tid = Std.int(proj.getNum("homingTargetId", -1));
		var target:Null<Entity> = null;
		if (tid >= 0) {
			for (e in proj.level.entities) {
				if (e.id == tid && isValidHomingTarget(proj, e)) { target = e; break; }
			}
		}
		if (target == null && proj.ageTicks % 4 == 0) {
			var bestDist = Math.POSITIVE_INFINITY;
			for (e in proj.level.entities) {
				if (!isValidHomingTarget(proj, e)) continue;
				var d = proj.position.distXZ(e.position);
				if (d < bestDist) { bestDist = d; target = e; }
			}
			proj.setNum("homingTargetId", target != null ? target.id : -1);
		}
		if (target == null) return;

		var spd = proj.getNum("homingSpeed", 16.0);
		var turnRad = proj.getNum("homingTurnRate", 30.0) * Math.PI / 180.0;
		var tx = target.position.x - proj.position.x;
		var ty = (target.position.y + target.size.y * 0.5) - proj.position.y;
		var tz = target.position.z - proj.position.z;
		var tlen = Math.sqrt(tx * tx + ty * ty + tz * tz);
		if (tlen < 0.01) return;
		tx /= tlen; ty /= tlen; tz /= tlen;

		var curLen = Math.sqrt(proj.velocity.x * proj.velocity.x + proj.velocity.y * proj.velocity.y + proj.velocity.z * proj.velocity.z);
		var cx = curLen > 0.01 ? proj.velocity.x / curLen : 1.0;
		var cy = curLen > 0.01 ? proj.velocity.y / curLen : 0.0;
		var cz = curLen > 0.01 ? proj.velocity.z / curLen : 0.0;

		var blend = Math.min(1.0, turnRad);
		var nx = cx + (tx - cx) * blend;
		var ny = cy + (ty - cy) * blend;
		var nz = cz + (tz - cz) * blend;
		var nlen = Math.sqrt(nx * nx + ny * ny + nz * nz);
		if (nlen < 0.01) nlen = 1.0;
		proj.velocity.set((nx / nlen) * spd, (ny / nlen) * spd, (nz / nlen) * spd);
	}

	function isValidHomingTarget(proj:Entity, e:Entity):Bool {
		if (!e.canBeTargeted() || !EntityTypes.isEnemyType(e.type) || !proj.isHostile(e)) return false;
		var hitIds:Array<Int> = proj.getField("hitIds");
		if (hitIds != null && hitIds.indexOf(e.id) >= 0) return false;
		return true;
	}

	function onGroundContact(entity:Entity, impactVy:Float):Void {
		if (cfg.killOnGround == true) {
			entity.remove();
		}
	}

	function onTimeoutExpire(entity:Entity):Void {}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (cfg.noHitEntities == true) return;
		if (entity.removed || other.removed || other.isDead) return;
		if (!entity.isHostile(other)) return;
		if (entity.faction == 0 && !EntityTypes.isEnemyType(other.type)) return;
		if (entity.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE && !(entity.level.artifactManager.canEnemyProjectileHitEnemies() && EntityTypes.isEnemyType(other.type))) return;

		var lockedId = Std.int(entity.getNum("lockedTargetId", -1));
		if (lockedId >= 0 && other.id != lockedId) return;

		// Track pierced targets so piercing projectiles don't double-hit same enemy every tick
		var maxPierce = Std.int(entity.getNum("maxPierce", cfg.maxPierce != null ? cfg.maxPierce : (cfg.piercing == true ? 999 : 1)));
		var hitIds:Array<Int> = entity.getField("hitIds");
		if (hitIds == null) {
			hitIds = [];
			entity.setField("hitIds", hitIds);
		}
		if (hitIds.indexOf(other.id) >= 0) return;
		hitIds.push(other.id);

		var dmg = entity.getDamage();
		if (other.definition.id.full == VanillaIDs.GHOST && !entity.level.isIlluminated(other)) {
			dmg *= 0.4;
		}
		if (other.getNum("weaknessTicks", 0) > 0) {
			dmg *= 1.5;
		}
		var effects = cfg.damageEffects != null ? cfg.damageEffects : DamageEffects.NONE;
		if (cfg.ignoreShields == true || entity.getBool("ignoreShields", false)) {
			effects |= DamageEffects.IGNORE_ARMOR;
		}
		if (entity.getNum("ignited", 0) > 0) {
			effects |= DamageEffects.FIRE;
		}

		var preTotalHp = other.health + other.shieldArmor + (other.mainArmor != null ? other.mainArmor.health : 0.0);
		var out = entity.level.damageEntity(other, dmg, effects, entity);
		entity.setNum("_lastOverflow", out.fatal ? Math.max(0.0, dmg - preTotalHp) : 0.0);
		if (cfg.hitBothArmorAndBody == true && out.armorDamage > 0 && !other.isDead) {
			entity.level.damageEntity(other, dmg, effects | DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, entity);
		}
		if (entity.getBool("chilled", false)) {
			other.applyChill(300);
		}
		if (entity.getBool("knockback", false) && other.type == EntityTypes.ENEMY && !other.isDead) {
			var dir = entity.velocity.x >= 0 ? 1.0 : -1.0;
			other.position.x += dir * entity.getNum("knockbackForce", 8.0);
		}

		var shouldRemove = (hitIds.length >= maxPierce);
		var keepAlive = onHitTarget(entity, other, out, shouldRemove);
		if (shouldRemove && !keepAlive && !entity.removed) {
			entity.remove();
		}
	}

	/** Subclass hook after hitting target. Return true to prevent automatic removal. */
	function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		return false;
	}
}

// =============================================================================
// SPECIALIZED PROJECTILE IMPLEMENTATIONS (CH1 – CH7 + UPGRADES)
// =============================================================================

class MineTNTSeedProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.MINE_TNT_SEED, {noHitEntities: true, killOnGround: true});
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		var col = entity.getColumn();
		var lane = entity.getLane();
		var grid = entity.level.getGrid(col, lane);
		var def = entity.level.getEntityDefinition(VanillaIDs.MINE_TNT);
		if (grid != null && def != null && grid.canPlace(def)) {
			var pos = entity.level.getEntityGridPosition(col, lane);
			var mine = entity.level.spawn(VanillaIDs.MINE_TNT, pos, entity);
			if (mine != null) {
				grid.setEntity(mine);
				var rt:FrameTimer = mine.getField("riseTimer");
				if (rt != null) rt.frame = 30;
			}
		}
		entity.remove();
	}
}

class LargeSnowballProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.LARGE_SNOWBALL, {piercing: true, killOnGround: false, rolls: true, hitBothArmorAndBody: true});
	}

	override public function init(entity:Entity):Void {
		entity.setNum("snowScale", 1.0);
	}

	override public function update(entity:Entity):Void {
		var speed = Math.sqrt(entity.velocity.x * entity.velocity.x + entity.velocity.z * entity.velocity.z);
		if (speed > 0.01) {
			entity.velocity.x += (entity.velocity.x / speed) / 3.0;
			entity.velocity.z += (entity.velocity.z / speed) / 3.0;
		}
		var scale = Math.min(10.0, Math.max(1.0, entity.getNum("snowScale", 1.0) + 0.1));
		entity.setNum("snowScale", scale);
		entity.scaleX = scale;
		entity.scaleY = scale;
		entity.properties.set("mvz2:damage", Math.max(0.0, (scale - 1.0) * 300.0));
		super.update(entity);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		if (out.fatal) proj.level.playSound("grind");
		return true;
	}
}

class FlyingTNTProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.FLYING_TNT, {noHitEntities: true, noDestroyOutsideLawn: true, killOnGround: true});
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		var range = entity.getModFloat("mvz2:range", 120.0);
		var dmg = entity.getDamage();
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !entity.isHostile(other)) continue;
			if (entity.position.distXZ(other.position) <= range) {
				entity.level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, entity);
			}
		}
		entity.level.spawnVfx("explosion", entity.position.x, 24.0, entity.position.z, 0xFF6622, range);
		entity.level.playSound("explosion1");
		entity.level.screenShake(10, 15);
		entity.remove();
	}
}

class LargeArrowProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.LARGE_ARROW, {piercing: true, maxPierce: 999});
	}

	override public function update(entity:Entity):Void {
		var len = Math.sqrt(entity.velocity.x * entity.velocity.x + entity.velocity.z * entity.velocity.z);
		if (len > 0.01) {
			entity.velocity.x += (entity.velocity.x / len) * 0.3;
			entity.velocity.z += (entity.velocity.z / len) * 0.3;
		}
		super.update(entity);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		// Exact LargeArrow.cs: carries remaining overflow damage through killed targets!
		var overflow = proj.getNum("_lastOverflow", 0.0);
		if (!out.fatal || overflow <= 0.0) {
			proj.remove();
			return false;
		}
		proj.properties.set("mvz2:damage", overflow);
		return true;
	}
}

class SpikeBallProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.SPIKE_BALL, {noHitEntities: true, killOnGround: true});
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		var dmg = entity.getDamage();
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !entity.isHostile(other)) continue;
			if (entity.position.distXZ(other.position) <= 48.0) {
				entity.level.damageEntity(other, dmg, DamageEffects.IGNORE_ARMOR, entity);
			}
		}
		entity.level.playSound("giant_spike");
		entity.level.spawnEffect("giant_spike", entity.position.x, entity.position.z);
		entity.remove();
	}
}

class DartProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.DART, {});
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		if (target.type == EntityTypes.ENEMY && out.bodyDamage > 0 && out.hitShell == "mvz2:flesh") {
			StatusTimerBuffDef.applyWeakness(target, 150);
		}
		return false;
	}
}

class PoisonJavelinProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.POISON_JAVELIN, {piercing: true, maxPierce: 99, hitBothArmorAndBody: true, killOnGround: true});
	}

	override public function update(entity:Entity):Void {
		if (entity.ageTicks % 3 == 0) {
			entity.level.spawnEffect("weakness_gas", entity.position.x, entity.position.z);
			for (other in entity.level.entities) {
				if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
				if (entity.position.distXZ(other.position) <= 44.0) {
					StatusTimerBuffDef.applyWeakness(other, 150);
				}
			}
		}
		super.update(entity);
	}
}

class ParabotProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.PARABOT, {});
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		if (target.shieldArmor <= 0) {
			ParabotBuffDef.infect(target, proj.faction);
		}
		return false;
	}
}

class BreakoutPearlProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.BREAKOUT_PEARL, {piercing: true, maxPierce: 9999, noDestroyOutsideLawn: true});
	}

	override public function update(entity:Entity):Void {
		var maxX = entity.level.area != null ? entity.level.area.enemySpawnX - 20.0 : 1040.0;
		var minZ = entity.level.gridBottomZ;
		var maxZ = entity.level.getGridTopZ();
		if (entity.position.x < entity.level.gridLeftX - 80.0) {
			entity.remove();
			return;
		}
		if (entity.position.x > maxX) {
			entity.position.x = maxX;
			entity.velocity.x = -Math.abs(entity.velocity.x);
			entity.level.playSound("pearl_touch");
		}
		if (entity.position.z > maxZ) {
			entity.position.z = maxZ;
			entity.velocity.z = -Math.abs(entity.velocity.z);
			entity.level.playSound("pearl_touch");
		} else if (entity.position.z < minZ) {
			entity.position.z = minZ;
			entity.velocity.z = Math.abs(entity.velocity.z);
			entity.level.playSound("pearl_touch");
		}
		// Allow re-hitting enemies after bouncing away
		if (entity.ageTicks % 6 == 0) entity.setField("hitIds", ([] : Array<Int>));
		super.update(entity);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		var dx = proj.position.x - target.position.x;
		var dz = proj.position.z - target.position.z;
		var len = Math.sqrt(dx * dx + dz * dz);
		if (len < 0.01) { dx = -1.0; dz = 0.0; len = 1.0; }
		var spd = Math.sqrt(proj.velocity.x * proj.velocity.x + proj.velocity.z * proj.velocity.z);
		if (spd < 1.0) spd = 12.0;
		proj.velocity.set((dx / len) * spd, 0.0, (dz / len) * spd);
		return true;
	}
}

class WoodenBallProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.WOODEN_BALL, {killOnGround: false, rolls: true});
	}

	override public function update(entity:Entity):Void {
		// Drift with Mountain river current if on water
		var g = entity.level.getGrid(entity.getColumn(), entity.getLane());
		if (g != null && g.isWater && entity.level.areaId == VanillaIDs.AREA_MOUNTAIN) {
			entity.position.x += 0.5;
		}
		super.update(entity);
	}
}

class BoulderProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.BOULDER, {killOnGround: false, rolls: true});
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		if (target.type == EntityTypes.ENEMY && !target.isDead) {
			var dir = proj.velocity.x >= 0 ? 1.0 : -1.0;
			target.position.x += 12.0 * dir;
			proj.level.playSound("bash");
		}
		// Shatters into 3 cobbles!
		var cobbleDmg = proj.getDamage() * 0.25;
		for (_ in 0...3) {
			var c = proj.level.spawn(VanillaIDs.COBBLE, proj.position.add(new Vec3(proj.rng.nextRange(-12, 12), 12, proj.rng.nextRange(-12, 12))), proj);
			if (c != null) {
				c.faction = proj.faction;
				c.velocity.set(proj.rng.nextRange(-10.0, 10.0), proj.rng.nextRange(4.0, 10.0), proj.rng.nextRange(-1.5, 1.5));
				c.properties.set("mvz2:damage", cobbleDmg);
			}
		}
		proj.level.playSound("stone1");
		return false;
	}
}

class GoldenBallProjectile extends MvzProjectileBehaviour {
	static inline final MAX_HITS:Int = 5;

	public function new() {
		super(VanillaIDs.GOLDEN_BALL, {killOnGround: false, rolls: true, piercing: true, maxPierce: MAX_HITS});
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		if (proj.rng.nextInt(0, 100) < 25) {
			var em = proj.level.spawn(VanillaIDs.EMERALD, proj.position.add(new Vec3(0, 14, 0)), proj);
			if (em != null) em.velocity.set(proj.rng.nextRange(-1.5, 1.5), 5.0, 0.0);
		}
		proj.properties.set("mvz2:damage", Math.max(1.0, proj.getDamage() * 0.5));
		var hits = Std.int(proj.getNum("goldHits", 0)) + 1;
		proj.setNum("goldHits", hits);
		if (hits >= MAX_HITS) {
			proj.remove();
			return false;
		}
		// Bounce at 60 degrees into adjacent lane!
		var spd = Math.sqrt(proj.velocity.x * proj.velocity.x + proj.velocity.z * proj.velocity.z);
		if (spd < 1.0) spd = 10.0;
		var sx = proj.velocity.x >= 0 ? 1.0 : -1.0;
		var lane = proj.getLane();
		var zDir = (lane <= 0) ? -1.0 : (lane >= proj.level.maxLaneCount - 1 ? 1.0 : (proj.rng.nextInt(0, 2) * 2 - 1));
		proj.velocity.x = sx * spd * 0.5;
		proj.velocity.z = zDir * spd * 0.866025;
		return true;
	}
}

class DiamondCaltropProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.DIAMOND_CALTROP, {piercing: true, maxPierce: 999, killOnGround: false, damageEffects: DamageEffects.IGNORE_ARMOR});
	}

	override public function init(entity:Entity):Void {
		entity.properties.set("mvz2:friction", 0.1);
		entity.timeout = 900;
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		if (Math.abs(impactVy) > 1.5) {
			entity.position.y = Math.max(0.0, entity.groundY) + 0.5;
			entity.velocity.y = -impactVy * 0.2;
		}
	}
}

class CompellingOrbProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.COMPELLING_ORB, {});
	}

	override public function init(entity:Entity):Void {
		entity.setNum("orbState", 0);
		entity.setField("orbTimer", new FrameTimer(30));
	}

	override public function update(entity:Entity):Void {
		if (Std.int(entity.getNum("orbState", 0)) == 0) {
			var t:FrameTimer = entity.getField("orbTimer");
			if (t != null && t.runToExpired()) {
				entity.setNum("orbState", 1);
				var target:Null<Entity> = null;
				for (e in entity.level.entities) {
					if (e.canBeTargeted() && entity.isHostile(e) && (e.type == EntityTypes.PLANT || e.type == EntityTypes.ENEMY)) {
						target = e;
						break;
					}
				}
				if (target != null) {
					var dx = target.position.x - entity.position.x;
					var dz = target.position.z - entity.position.z;
					var len = Math.sqrt(dx * dx + dz * dz);
					if (len < 0.01) len = 1.0;
					entity.velocity.set((dx / len) * 20.0, 0.0, (dz / len) * 20.0);
				} else {
					entity.velocity.set(entity.getFacingX() * 20.0, 0.0, 0.0);
				}
			}
		}
		super.update(entity);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		if (target.shieldArmor <= 0 && !target.properties.getBool("mvz2:loyal", false) && !target.charmed) {
			target.applyCharm();
			proj.level.playSound("mind_control");
			proj.level.spawnEffect("mind_control", target.position.x, target.position.z);
		} else {
			proj.level.playSound("mind_clear");
		}
		return false;
	}
}

class SeijaMagicBombProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.SEIJA_MAGIC_BOMB, {noHitEntities: true, killOnGround: true});
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		var range = entity.getModFloat("mvz2:range", 120.0);
		var dmg = entity.getDamage();
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !entity.isHostile(other)) continue;
			if (entity.position.distXZ(other.position) <= range) {
				entity.level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, entity);
				if (!other.isDead && other.type == EntityTypes.ENEMY) other.velocity.y += 15.0;
			}
		}
		entity.level.playSound("evocation");
		entity.level.spawnEffect("magic_bomb_explosion", entity.position.x, entity.position.z, {radius: range});
		entity.remove();
	}
}

class SeijaBulletProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.SEIJA_BULLET, {});
	}

	override public function init(entity:Entity):Void {
		entity.setNum("phase", 0);
		entity.setBool("dark", false);
		entity.setField("phaseTimer", new FrameTimer(15));
	}

	override public function update(entity:Entity):Void {
		var phase = Std.int(entity.getNum("phase", 0));
		if (phase < 2) {
			var t:FrameTimer = entity.getField("phaseTimer");
			if (t != null && t.runToExpired()) {
				t.resetTime(15);
				entity.setNum("phase", phase + 1);
				entity.setBool("dark", !entity.getBool("dark", false));
			}
		}
		var targetSpd = entity.getBool("dark", false) ? 10.0 : 3.0;
		var len = Math.sqrt(entity.velocity.x * entity.velocity.x + entity.velocity.z * entity.velocity.z);
		if (len > 0.01) {
			var newSpd = len * 0.9 + targetSpd * 0.1;
			entity.velocity.x = (entity.velocity.x / len) * newSpd;
			entity.velocity.z = (entity.velocity.z / len) * newSpd;
		}
		super.update(entity);
	}
}

class ExplodeProjectileBehaviour extends MvzProjectileBehaviour {
	final defaultRange:Float;
	final isFire:Bool;
	final shake:Bool;

	public function new(id:String, defaultRange:Float, isFire:Bool, shake:Bool) {
		super(id, {damageEffects: isFire ? (DamageEffects.FIRE | DamageEffects.EXPLOSION) : DamageEffects.EXPLOSION});
		this.defaultRange = defaultRange;
		this.isFire = isFire;
		this.shake = shake;
	}

	function doExplode(proj:Entity):Void {
		if (proj.getBool("exploded", false)) return;
		proj.setBool("exploded", true);
		var range = proj.getModFloat("mvz2:range", defaultRange);
		var dmg = proj.getDamage();
		var fx = DamageEffects.EXPLOSION | DamageEffects.MUTE | (isFire ? DamageEffects.FIRE : 0);
		for (other in proj.level.entities) {
			if (!other.canBeTargeted() || !proj.isHostile(other)) continue;
			if (proj.faction == 0 && !EntityTypes.isEnemyType(other.type)) continue;
			if (proj.faction == 1 && other.type != EntityTypes.PLANT && other.type != EntityTypes.OBSTACLE) continue;
			if (proj.position.distXZ(other.position) <= range + 20.0) {
				proj.level.damageEntity(other, dmg, fx, proj);
			}
		}
		proj.level.spawnVfx("explosion", proj.position.x, proj.position.y + 12.0, proj.position.z, isFire ? 0xFF6622 : 0xAA66FF, range);
		proj.level.playSound("explosion1");
		if (shake) proj.level.screenShake(10, 15);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		doExplode(proj);
		return false;
	}
}

class WitherSkullProjectile extends ExplodeProjectileBehaviour {
	public function new() {
		super(VanillaIDs.WITHER_SKULL, 40.0, false, false);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		WitherBuffDef.apply(target, 900);
		return super.onHitTarget(proj, target, out, willRemove);
	}
}

class NoteProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.NOTE, {piercing: true, maxPierce: 999});
	}

	override public function init(entity:Entity):Void {
		entity.setNum("damageGrowth", 0.1);
		entity.setBool("noteCharged", true);
		entity.timeout = 900;
	}

	override public function update(entity:Entity):Void {
		var g = entity.getNum("damageGrowth", 0.1);
		g = Math.min(1.0, g + (1.0 - g) * 0.25);
		entity.setNum("damageGrowth", g);
		super.update(entity);
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		// Recharging bounce when returning through parent note_block!
		if (other.definition.id.full == VanillaIDs.NOTE_BLOCK && entity.isFriendly(other) && !entity.getBool("noteCharged", true)) {
			entity.properties.set("mvz2:damage", other.getDamage());
			entity.setNum("damageGrowth", 0.1);
			entity.velocity.x = Math.abs(entity.velocity.x) * other.getFacingX();
			entity.setBool("noteCharged", true);
			entity.setField("hitIds", ([] : Array<Int>));
			entity.timeout = 900;
			entity.level.playSound("harp");
			return;
		}
		super.postCollision(entity, other);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		proj.velocity.x = -proj.velocity.x;
		proj.setBool("noteCharged", false);
		proj.setField("hitIds", ([] : Array<Int>)); // Can hit again on return bounce
		var nextDmg = proj.getDamage() - 1.0;
		proj.properties.set("mvz2:damage", nextDmg);
		if (nextDmg <= 0.0) {
			proj.remove();
			return false;
		}
		return true;
	}
}

class FireballProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.FIREBALL, {damageEffects: DamageEffects.FIRE});
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		var splash = proj.getDamage() * 0.25;
		for (other in proj.level.entities) {
			if (other == target || !other.canBeTargeted() || !proj.isHostile(other)) continue;
			if (proj.position.distXZ(other.position) <= 40.0) {
				proj.level.damageEntity(other, splash, DamageEffects.FIRE | DamageEffects.MUTE, proj);
			}
		}
		proj.level.spawnEffect("fireburn", proj.position.x, proj.position.z);
		return false;
	}
}

class IceBoltProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.ICE_BOLT, {});
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		target.applyChill(300);
		return false;
	}
}

class ChargedBoltProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.CHARGED_BOLT, {damageEffects: Entity.DAMAGE_EFFECT_LIGHTNING});
	}

	override public function update(entity:Entity):Void {
		entity.velocity.z = entity.rng.nextInt(-1, 2) * 5.0;
		super.update(entity);
	}
}

class HellPlanetProjectile extends MvzProjectileBehaviour {
	public function new(id:String) {
		super(id, {piercing: true, maxPierce: 9999, killOnGround: false, noDestroyOutsideLawn: true});
	}

	override public function update(entity:Entity):Void {
		var ang = entity.getNum("orbitAngle", 0.0) + entity.getNum("orbitSpeed", 6.0);
		entity.setNum("orbitAngle", ang);
		var parent = entity.spawner;
		if (parent != null && !parent.removed && !parent.isDead) {
			var dist = entity.getNum("orbitDistance", 60.0);
			var rad = ang * Math.PI / 180.0;
			var tx = parent.position.x + Math.cos(rad) * dist;
			var tz = parent.position.z + Math.sin(rad) * dist;
			entity.velocity.set(tx - entity.position.x, 0.0, tz - entity.position.z);
		}
		super.update(entity);
	}
}

class MeteorProjectile extends ExplodeProjectileBehaviour {
	public function new() {
		super(VanillaIDs.BEACON_METEOR, 120.0, true, true);
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		doExplode(entity);
		entity.level.playSound("meteor_land");
		entity.remove();
	}
}

class FireworkProjectile extends MvzProjectileBehaviour {
	final blastRange:Float;

	public function new(id:String, blastRange:Float) {
		super(id, {noHitEntities: true, noDestroyOutsideLawn: true});
		this.blastRange = blastRange;
	}

	override public function init(entity:Entity):Void {
		if (entity.timeout <= 0) entity.timeout = 10;
	}

	override function onTimeoutExpire(entity:Entity):Void {
		var range = entity.getModFloat("mvz2:range", blastRange);
		var dmg = entity.getDamage();
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !entity.isHostile(other)) continue;
			if (!EntityTypes.isEnemyType(other.type)) continue;
			if (entity.position.distXZ(other.position) <= range) {
				entity.level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, entity);
			}
		}
		entity.level.spawnEffect("firework_blast", entity.position.x, entity.position.z, {radius: range});
		entity.level.playSound("firework_blast");
		entity.level.playSound("firework_twinkle");
	}
}

class FallingStarProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.FALLING_STAR, {piercing: true, maxPierce: 99, noDestroyOutsideLawn: true, killOnGround: true});
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		entity.level.spawnEffect("star_particles", entity.position.x, entity.position.z);
		entity.remove();
	}
}

class ExplosiveLargeFireballProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.EXPLOSIVE_LARGE_FIREBALL, {noHitEntities: true});
	}

	override public function init(entity:Entity):Void {
		entity.setBool("triggered", false);
		entity.setField("trigTimer", new FrameTimer(300)); // 10s
	}

	override public function update(entity:Entity):Void {
		var t:FrameTimer = entity.getField("trigTimer");
		if (t != null && t.runToExpired()) {
			if (!entity.getBool("triggered", false)) {
				entity.setBool("triggered", true);
				entity.velocity.set(0, 0, 0);
				entity.level.playSound("fire_charge");
				t.resetTime(30); // 1s fuse
			} else {
				explode(entity);
				return;
			}
		}
		super.update(entity);
	}

	override public function postCollision(entity:Entity, other:Entity):Void {
		if (!entity.removed && other.type == EntityTypes.BOSS && entity.isHostile(other)) {
			explode(entity);
		}
	}

	public static function explode(entity:Entity):Void {
		if (entity.removed) return;
		var range = entity.getModFloat("mvz2:range", 120.0);
		var dmg = entity.getDamage();
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !entity.isHostile(other)) continue;
			if (entity.position.distXZ(other.position) <= range) {
				entity.level.damageEntity(other, dmg, DamageEffects.FIRE | DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR, entity);
			}
		}
		entity.level.spawnEffect("grid_fire", entity.position.x, entity.position.z, {radius: range});
		entity.level.spawnVfx("explosion", entity.position.x, 36.0, entity.position.z, 0xFF2200, range);
		entity.level.playSound("meteor_land");
		entity.level.screenShake(20, 30);
		entity.remove();
	}
}

class SpectralArrowProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.SPECTRAL_ARROW, {});
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		StatusTimerBuffDef.applyGlowing(target, 150);
		return false;
	}
}

class GravelProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.GRAVEL, {killOnGround: true, ignoreShields: true, damageEffects: DamageEffects.MUTE});
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		if (target.type == EntityTypes.ENEMY && target.properties.getBool("mvz2:canDeactive", true)) {
			target.applyPetrify(150);
		}
		proj.level.playSound("butter");
		proj.level.spawnEffect("gravel_splat", proj.position.x, proj.position.z);
		return false;
	}
}

class CannonMissileProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.CANNON_MISSILE, {noHitEntities: true, noDestroyOutsideLawn: true, killOnGround: true});
	}

	override public function init(entity:Entity):Void {
		entity.setBool("falling", false);
		entity.setField("fallTimer", new FrameTimer(30));
		entity.timeout = 90;
	}

	override public function update(entity:Entity):Void {
		if (!entity.getBool("falling", false)) {
			var t:FrameTimer = entity.getField("fallTimer");
			if (t != null && t.runToExpired()) {
				entity.setBool("falling", true);
				var spd = Math.max(20.0, Math.abs(entity.velocity.y));
				var tx = entity.getNum("targetX", entity.position.x);
				var tz = entity.getNum("targetZ", entity.position.z);
				entity.position.set(tx, entity.level.getGroundY(tx, tz) + spd * 30.0, tz);
				entity.velocity.set(0.0, -spd, 0.0);
			}
		}
		super.update(entity);
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		var range = entity.getModFloat("mvz2:range", 120.0);
		var dmg = entity.getDamage();
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !entity.isHostile(other)) continue;
			if (entity.position.distXZ(other.position) <= range) {
				entity.level.damageEntity(other, dmg, DamageEffects.EXPLOSION | DamageEffects.IGNORE_ARMOR | DamageEffects.MUTE, entity);
			}
		}
		// Danger / Evoked Nuclear variant spawns 36 radial fire_charges!
		if (Std.int(entity.getNum("variant", 0)) == 1) {
			var fcDmg = dmg * 0.075;
			for (i in 0...36) {
				var rad = (i * 10.0) * Math.PI / 180.0;
				var fc = entity.level.spawn(VanillaIDs.FIRE_CHARGE, entity.position.add(new Vec3(0, 24, 0)), entity);
				if (fc != null) {
					fc.faction = entity.faction;
					fc.velocity.set(Math.cos(rad) * 10.0, 0.0, Math.sin(rad) * 10.0);
					fc.properties.set("mvz2:damage", fcDmg);
				}
			}
		}
		entity.level.spawnEffect("nuke_smoke", entity.position.x, entity.position.z, {radius: range});
		entity.level.spawnVfx("explosion", entity.position.x, 24.0, entity.position.z, 0xFF7722, range);
		entity.level.playSound("doom");
		entity.level.screenShake(10, 5);
		entity.remove();
	}
}

class LockedChestTrashProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.LOCKED_CHEST_TRASH, {killOnGround: true});
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		entity.level.playSound("small_explosion");
		entity.level.screenShake(1, 1);
		entity.level.spawnVfx("explosion", entity.position.x, 16.0, entity.position.z, 0xFFAA44, 24.0);
		entity.remove();
	}
}

class ExplosiveSoulProjectile extends ExplodeProjectileBehaviour {
	public function new() {
		super(VanillaIDs.EXPLOSIVE_SOUL, 200.0, false, false);
	}

	override public function update(entity:Entity):Void {
		entity.velocity.x += entity.getFacingX();
		super.update(entity);
	}
}

class FrozenOrbProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.FROZEN_ORB, {piercing: true, maxPierce: 99});
	}

	override public function init(entity:Entity):Void {
		if (entity.timeout <= 0) entity.timeout = 60;
	}

	override public function update(entity:Entity):Void {
		fireIceBolt(entity, entity.rng.nextRange(0.0, 360.0));
		if (entity.ageTicks % 6 == 0) entity.level.playSound("frozen_orb");
		super.update(entity);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		target.applyFreeze(300);
		iceBlast(proj);
		return true;
	}

	override function onTimeoutExpire(entity:Entity):Void {
		iceBlast(entity);
	}

	function fireIceBolt(orb:Entity, angleDeg:Float):Void {
		var rad = angleDeg * Math.PI / 180.0;
		var velRad = (angleDeg + 30.0) * Math.PI / 180.0;
		var pos = orb.position.add(new Vec3(Math.cos(rad) * 24.0, 12.0, Math.sin(rad) * 24.0));
		var bolt = orb.level.spawn(VanillaIDs.ICE_BOLT, pos, orb);
		if (bolt != null) {
			bolt.faction = orb.faction;
			bolt.velocity.set(Math.cos(velRad) * 20.0, 0.0, Math.sin(velRad) * 20.0);
			bolt.properties.set("mvz2:damage", orb.getDamage() * 0.25);
		}
	}

	function iceBlast(orb:Entity):Void {
		var offset = orb.rng.nextRange(0.0, 30.0);
		for (i in 0...16) {
			fireIceBolt(orb, i * 22.5 + offset);
		}
	}
}

class MeowmereProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.MEOWMERE_PROJECTILE, {piercing: true, maxPierce: 999, killOnGround: false, noDestroyOutsideLawn: true});
	}

	override public function init(entity:Entity):Void {
		if (entity.timeout <= 0) entity.timeout = 150;
	}

	override public function update(entity:Entity):Void {
		var left = entity.level.gridLeftX - 40.0;
		var right = (entity.level.area != null ? entity.level.area.enemySpawnX : 1080.0) - 40.0;
		var down = entity.level.gridBottomZ;
		var up = entity.level.getGridTopZ();
		var bounces = 0;

		if (entity.position.x < left) { entity.position.x = left; entity.velocity.x = Math.abs(entity.velocity.x); bounces++; }
		if (entity.position.x > right) { entity.position.x = right; entity.velocity.x = -Math.abs(entity.velocity.x); bounces++; }
		if (entity.position.z < down) { entity.position.z = down; entity.velocity.z = Math.abs(entity.velocity.z); bounces++; }
		if (entity.position.z > up) { entity.position.z = up; entity.velocity.z = -Math.abs(entity.velocity.z); bounces++; }

		for (_ in 0...bounces) onBounce(entity);
		super.update(entity);
	}

	override function onGroundContact(entity:Entity, impactVy:Float):Void {
		entity.position.y = Math.max(0.0, entity.groundY) + 0.5;
		entity.velocity.y = Math.abs(impactVy) + 1.0;
		onBounce(entity);
	}

	function onBounce(entity:Entity):Void {
		var t = 1.0 - (Math.max(0.0, entity.timeout) / 150.0);
		var radius = 40.0 + 40.0 * t;
		var dmg = entity.getDamage();
		for (other in entity.level.entities) {
			if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
			if (entity.position.distXZ(other.position) <= radius) {
				entity.level.damageEntity(other, dmg, DamageEffects.EXPLOSION, entity);
			}
		}
		entity.level.playSound("meowmere");
		entity.level.spawnEffect("firework_blast", entity.position.x, entity.position.z, {radius: radius});
	}
}

/** Exact PrismaticPylon enchanted LightBullet supporting all 7 rainbow modes (Red/Orange/Yellow/Green/Cyan/Blue/Purple). */
class LightBulletProjectile extends MvzProjectileBehaviour {
	public function new() {
		super(VanillaIDs.LIGHT_BULLET, {});
	}

	override public function update(entity:Entity):Void {
		// Cyan mode: dazzling 0.2x LIGHT aura every 4 ticks in radius 80!
		if (entity.getBool("prism_cyan", false) && entity.ageTicks % 4 == 0) {
			var auraDmg = entity.getDamage() * 0.2;
			for (other in entity.level.entities) {
				if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !entity.isHostile(other)) continue;
				if (entity.position.distXZ(other.position) <= 80.0) {
					entity.level.damageEntity(other, auraDmg, DamageEffects.MUTE, entity);
				}
			}
		}
		super.update(entity);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		// Yellow mode: firework AoE explosion (radius 40, 0.5x damage)
		if (proj.getBool("prism_yellow", false)) {
			var blastDmg = proj.getDamage() * 0.5;
			for (other in proj.level.entities) {
				if (!other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !proj.isHostile(other)) continue;
				if (proj.position.distXZ(other.position) <= 40.0) {
					proj.level.damageEntity(other, blastDmg, DamageEffects.EXPLOSION | DamageEffects.MUTE, proj);
				}
			}
			proj.level.spawnEffect("firework_blast", proj.position.x, proj.position.z, {radius: 40.0});
			proj.level.playSound("firework_blast");
		}

		// Green mode: split +-90 degrees at 0.5x damage (once)
		if (proj.getBool("prism_green", false) && !proj.getBool("prism_green_split", false)) {
			proj.setBool("prism_green_split", true);
			var splitDmg = proj.getDamage() * 0.5;
			for (dir in [-1.0, 1.0]) {
				var c = proj.level.spawn(VanillaIDs.LIGHT_BULLET, proj.position.clone(), proj.spawner);
				if (c != null) {
					c.faction = proj.faction;
					c.velocity.set(-proj.velocity.z * dir, 0.0, proj.velocity.x * dir);
					c.properties.set("mvz2:damage", splitDmg);
					c.setBool("prism_green_split", true);
					c.setField("hitIds", [target.id]);
				}
			}
		}

		// Orange mode: ricochet toward nearest OTHER hostile enemy!
		if (proj.getBool("prism_orange", false) && !willRemove) {
			var next:Null<Entity> = null;
			var bestDist = Math.POSITIVE_INFINITY;
			for (other in proj.level.entities) {
				if (other == target || !other.canBeTargeted() || !EntityTypes.isEnemyType(other.type) || !proj.isHostile(other)) continue;
				var d = proj.position.distXZ(other.position);
				if (d < bestDist) { bestDist = d; next = other; }
			}
			if (next != null) {
				var spd = Math.sqrt(proj.velocity.x * proj.velocity.x + proj.velocity.z * proj.velocity.z);
				if (spd < 1.0) spd = 12.0;
				var dx = next.position.x - proj.position.x;
				var dz = next.position.z - proj.position.z;
				var len = Math.sqrt(dx * dx + dz * dz);
				if (len > 0.01) proj.velocity.set((dx / len) * spd, 0.0, (dz / len) * spd);
			}
		}
		return false;
	}
}

/** Exact Hookshot.cs: 3-state grappling hook (IDLE -> CAUGHT dragging enemy/contraption -> RETURNING to parent). */
class HookshotProjectile extends MvzProjectileBehaviour {
	static inline final HS_IDLE:Int = 0;
	static inline final HS_CAUGHT:Int = 1;
	static inline final HS_RETURNING:Int = 2;

	public function new() {
		super(VanillaIDs.HOOKSHOT, {piercing: true, maxPierce: 1, noDestroyOutsideLawn: true, killOnGround: false, ignoreShields: true});
	}

	override public function init(entity:Entity):Void {
		entity.setNum("hsState", HS_IDLE);
		entity.setNum("hsTargetId", -1);
		entity.setNum("catchTicks", 15);
		entity.timeout = 300;
		entity.level.playSound("hookshot_fire");
	}

	override public function update(entity:Entity):Void {
		var st = Std.int(entity.getNum("hsState", HS_IDLE));
		var parent = entity.spawner;
		switch (st) {
			case HS_IDLE:
				var maxX = entity.level.area != null ? entity.level.area.enemySpawnX + 40.0 : 1120.0;
				if (entity.position.x > maxX || entity.position.x < entity.level.gridLeftX - 60.0) {
					entity.setNum("hsState", HS_RETURNING);
				}
			case HS_CAUGHT:
				var tid = Std.int(entity.getNum("hsTargetId", -1));
				var target:Null<Entity> = null;
				for (e in entity.level.entities) if (e.id == tid && !e.removed && !e.isDead) { target = e; break; }
				if (parent == null || parent.removed || parent.isDead || target == null) {
					entity.setNum("hsState", HS_RETURNING);
				} else {
					entity.position.set(target.position.x, target.position.y + 24.0, target.position.z);
					entity.velocity.set(0, 0, 0);
					var heavy = target.type == EntityTypes.BOSS || target.properties.getBool("mvz2:anchored_contraption", false);
					if (heavy) {
						var dir = target.position.x >= parent.position.x ? 1.0 : -1.0;
						parent.position.x += dir * 3.0;
					} else if (target.type == EntityTypes.ENEMY) {
						var dir = parent.position.x >= target.position.x ? 1.0 : -1.0;
						target.position.x += dir * 3.0;
					}
					var rem = entity.getNum("catchTicks", 15) - 1;
					entity.setNum("catchTicks", rem);
					if (rem <= 0 || Math.abs(parent.position.x - target.position.x) <= 9.0) {
						entity.setNum("hsState", HS_RETURNING);
					}
				}
			case HS_RETURNING:
				if (parent == null || parent.removed || parent.isDead) {
					entity.remove();
					return;
				}
				var dx = parent.position.x - entity.position.x;
				var dz = parent.position.z - entity.position.z;
				var dist = Math.sqrt(dx * dx + dz * dz);
				if (dist <= 18.0) {
					entity.remove();
					return;
				}
				entity.velocity.set((dx / dist) * 10.0, 0.0, (dz / dist) * 10.0);
			default:
		}
		super.update(entity);
	}

	override function onHitTarget(proj:Entity, target:Entity, out:DamageOutput, willRemove:Bool):Bool {
		if (Std.int(proj.getNum("hsState", HS_IDLE)) != HS_IDLE) return true;
		proj.setNum("hsState", HS_CAUGHT);
		proj.setNum("hsTargetId", target.id);
		proj.setNum("catchTicks", 15);
		proj.level.playSound("hookshot_target");
		return true;
	}
}
