package mvz2.vanilla;

import mvz2.data.MetaLoader;
import mvz2.data.SaveManager;
import mvz2.vanilla.Behaviours;
import mvz2.vanilla.chapters.ChapterBootstrap;
import mvz2.vanilla.stages.StageRegistry;
import pvzengine.base.NamespaceID;
import pvzengine.level.Entity;
import pvzengine.level.EntityBehaviour;
import pvzengine.level.EntityDefinition;
import pvzengine.level.EntityTypes;
import pvzengine.level.LevelEngine;
import pvzengine.level.SeedPack.RechargeDefinition;

typedef EntityStatDefaults = {
	id:String,
	entityType:Int,
	cost:Int,
	maxHealth:Float,
	damage:Float,
	speed:Float,
	attackSpeed:Float,
	produceSpeed:Float,
	rechargeId:String,
	placement:String,
	upgradeFrom:String,
	isTriggerable:Bool,
	isFlying:Bool,
	shell:String
};

typedef ContraptionRegistration = {
	?id:String,
	?behaviour:EntityBehaviour,
	?onTrigger:Entity->Bool,
	?cost:Int,
	?maxHealth:Float,
	?damage:Float,
	?rechargeId:String,
	?placement:String,
	?gridLayers:Array<String>,
	?upgradeFrom:String,
	?isTriggerable:Bool
};

typedef EnemyRegistration = {
	?id:String,
	?behaviour:EntityBehaviour,
	?maxHealth:Float,
	?damage:Float,
	?speed:Float,
	?attackSpeed:Float,
	?startingArmor:String,
	?startingShield:String,
	?shell:String,
	?isFlying:Bool,
	?includeCoreBehaviour:Bool
};

typedef BossRegistration = {
	?id:String,
	?behaviour:EntityBehaviour,
	?maxHealth:Float,
	?hpTheme:String,
	?bgmTrack:String,
	?bgmPhase2Track:String,
	?shell:String
};

typedef ProjectileRegistration = {
	?id:String,
	?behaviour:EntityBehaviour,
	?damage:Float,
	?speed:Float,
	?gravity:Float,
	?maxTimeout:Int,
	?includeCommonBehaviour:Bool
};

typedef CartRegistration = {
	?id:String,
	?behaviour:EntityBehaviour,
	?speed:Float,
	?includeCommonBehaviour:Bool
};

typedef PickupRegistration = {
	?id:String,
	?behaviour:EntityBehaviour,
	?energyValue:Int,
	?moneyValue:Int,
	?maxTimeout:Int,
	?includeCommonBehaviour:Bool
};

typedef ChapterHook = {
	chapterId:String,
	register:LevelEngine->Void,
	?onStageStart:LevelEngine->String->Void,
	?onStageUpdate:LevelEngine->String->Void,
	?onBossSpawn:LevelEngine->String->Null<Entity>
};

typedef BossRegistryMeta = {
	id:String,
	hpTheme:String,
	bgmTrack:String,
	bgmPhase2Track:String
};

/**
 * Registers MVZ2 Vanilla recharges, XML metas, Prologue + Halloween Chapter 1 behaviours,
 * plug-in registration hooks for Wave 3 chapter modules (Ch1Extra, UpgradesAndProjectiles, Ch2Dream..Ch7Mountain),
 * XML-backed entity stat lookups, and stage launchers.
 */
class VanillaContent {
	public static final chapterHooks:Array<ChapterHook> = [];
	public static final registeredBossMeta:Map<String, BossRegistryMeta> = new Map();

	static inline function normId(id:String):String {
		return id.indexOf(":") >= 0 ? id : 'mvz2:$id';
	}

	static function ensureEntityDef(engine:LevelEngine, id:String, entityType:Int):EntityDefinition {
		var full = normId(id);
		var def = engine.getEntityDefinition(full);
		if (def == null) {
			def = new EntityDefinition(NamespaceID.parse(full), entityType);
			engine.registerEntityDef(def);
		}
		return def;
	}

	static function attachBehaviour(engine:LevelEngine, def:EntityDefinition, beh:Null<EntityBehaviour>):Void {
		if (beh == null) return;
		engine.registerBehaviour(beh);
		var hasId = false;
		for (bid in def.behaviourIds) {
			if (bid.full == beh.id.full) {
				hasId = true;
				break;
			}
		}
		if (!hasId) def.behaviourIds.push(beh.id);
		if (def.behaviours.indexOf(beh) < 0) def.behaviours.push(beh);
	}

	static function attachBehaviourById(engine:LevelEngine, def:EntityDefinition, behId:String):Void {
		var full = normId(behId);
		var b = engine.behaviourDefs.get(full);
		if (b == null) return;
		var hasId = false;
		for (bid in def.behaviourIds) {
			if (bid.full == full) {
				hasId = true;
				break;
			}
		}
		if (!hasId) def.behaviourIds.push(b.id);
		if (def.behaviours.indexOf(b) < 0) def.behaviours.push(b);
	}

	// =========================================================================
	// WAVE 3 PLUG-IN REGISTRATION HOOKS
	// =========================================================================

	/**
	 * Registers a chapter module (e.g. Ch1Extra, UpgradesAndProjectiles, Ch2Dream..Ch7Mountain).
	 * Idempotent by chapterId. Call before or after VanillaContent.setup(); if called after, invoke applyChapterHooks(engine).
	 */
	public static function registerChapterHooks(hook:ChapterHook):Void {
		if (hook == null || hook.chapterId == null || hook.chapterId.length == 0) return;
		for (i in 0...chapterHooks.length) {
			if (chapterHooks[i].chapterId == hook.chapterId) {
				chapterHooks[i] = hook;
				return;
			}
		}
		chapterHooks.push(hook);
	}

	/** Invokes all registered ChapterHook.register(engine) callbacks and binds behaviours. */
	public static function applyChapterHooks(engine:LevelEngine):Void {
		for (h in chapterHooks) {
			if (h.register != null) h.register(engine);
		}
		engine.bindBehavioursToDefinitions();
	}

	/** Bootstraps ALL 8 Wave 3 chapter modules (UpgradesAndProjectiles, Ch1Extra, Ch2–Ch7) & binds behaviours on engine. */
	public static function registerAll(engine:LevelEngine, ?registry:StageRegistry):Void {
		ChapterBootstrap.registerAll(registry);
		applyChapterHooks(engine);
	}

	/** Registers a contraption behaviour, optional trigger callback, and XML-fallback properties. */
	public static function registerContraption(
		engine:LevelEngine,
		id:String,
		?behaviour:EntityBehaviour,
		?spec:ContraptionRegistration
	):EntityDefinition {
		var full = normId(id);
		var def = ensureEntityDef(engine, full, EntityTypes.PLANT);
		if (spec != null) {
			if (spec.cost != null) def.properties.set("mvz2:cost", spec.cost);
			if (spec.maxHealth != null) def.properties.set("mvz2:maxHealth", spec.maxHealth);
			if (spec.damage != null) def.properties.set("mvz2:damage", spec.damage);
			if (spec.rechargeId != null) def.properties.set("mvz2:rechargeId", NamespaceID.parse(normId(spec.rechargeId)));
			if (spec.placement != null) def.properties.set("mvz2:placement", NamespaceID.parse(normId(spec.placement)));
			if (spec.upgradeFrom != null) def.properties.set("mvz2:upgradeFrom", NamespaceID.parse(normId(spec.upgradeFrom)));
			if (spec.isTriggerable != null) def.properties.set("mvz2:triggerActive", spec.isTriggerable);
			if (spec.gridLayers != null && spec.gridLayers.length > 0) {
				def.properties.set("mvz2:gridLayers", [for (g in spec.gridLayers) NamespaceID.parse(normId(g))]);
			}
			if (spec.onTrigger != null) {
				def.properties.set("mvz2:triggerActive", true);
				engine.registerTriggerHandler(full, spec.onTrigger);
			}
			if (spec.behaviour != null) attachBehaviour(engine, def, spec.behaviour);
		}
		attachBehaviour(engine, def, behaviour);
		return def;
	}

	/** Registers an enemy behaviour (auto-attaching EnemyCoreBehaviour by default) and XML-fallback stats. */
	public static function registerEnemy(
		engine:LevelEngine,
		id:String,
		?behaviour:EntityBehaviour,
		?spec:EnemyRegistration
	):EntityDefinition {
		var full = normId(id);
		var def = ensureEntityDef(engine, full, EntityTypes.ENEMY);
		var includeCore = (spec == null || spec.includeCoreBehaviour != false);
		if (includeCore) attachBehaviourById(engine, def, "mvz2:enemy_core");
		if (spec != null) {
			if (spec.maxHealth != null) def.properties.set("mvz2:maxHealth", spec.maxHealth);
			if (spec.damage != null) def.properties.set("mvz2:damage", spec.damage);
			if (spec.speed != null) def.properties.set("mvz2:speed", spec.speed);
			if (spec.attackSpeed != null) def.properties.set("mvz2:attackSpeed", spec.attackSpeed);
			if (spec.startingArmor != null) def.properties.set("mvz2:starting_armor", NamespaceID.parse(normId(spec.startingArmor)));
			if (spec.startingShield != null) def.properties.set("mvz2:starting_shield", NamespaceID.parse(normId(spec.startingShield)));
			if (spec.shell != null) def.properties.set("mvz2:shell", NamespaceID.parse(normId(spec.shell)));
			if (spec.isFlying != null) def.properties.set("mvz2:isFlying", spec.isFlying);
			if (spec.behaviour != null) attachBehaviour(engine, def, spec.behaviour);
		}
		attachBehaviour(engine, def, behaviour);
		return def;
	}

	/** Registers a Boss behaviour + HP bar theme & BGM metadata. */
	public static function registerBoss(
		engine:LevelEngine,
		id:String,
		?behaviour:EntityBehaviour,
		?spec:BossRegistration
	):EntityDefinition {
		var full = normId(id);
		var def = ensureEntityDef(engine, full, EntityTypes.BOSS);
		if (spec != null) {
			if (spec.maxHealth != null) def.properties.set("mvz2:maxHealth", spec.maxHealth);
			if (spec.shell != null) def.properties.set("mvz2:shell", NamespaceID.parse(normId(spec.shell)));
			registeredBossMeta.set(full, {
				id: full,
				hpTheme: spec.hpTheme != null ? spec.hpTheme : def.id.path,
				bgmTrack: spec.bgmTrack != null ? spec.bgmTrack : "",
				bgmPhase2Track: spec.bgmPhase2Track != null ? spec.bgmPhase2Track : ""
			});
			if (spec.behaviour != null) attachBehaviour(engine, def, spec.behaviour);
		}
		attachBehaviour(engine, def, behaviour);
		return def;
	}

	/** Registers a projectile behaviour (optionally sharing ProjectileCommonBehaviour) and XML-fallback stats. */
	public static function registerProjectile(
		engine:LevelEngine,
		id:String,
		?behaviour:EntityBehaviour,
		?spec:ProjectileRegistration
	):EntityDefinition {
		var full = normId(id);
		var def = ensureEntityDef(engine, full, EntityTypes.PROJECTILE);
		var includeCommon = (spec == null || spec.includeCommonBehaviour != false);
		if (includeCommon) attachBehaviourById(engine, def, "mvz2:projectile_common");
		if (spec != null) {
			if (spec.damage != null) def.properties.set("mvz2:damage", spec.damage);
			if (spec.speed != null) def.properties.set("mvz2:speed", spec.speed);
			if (spec.gravity != null) def.properties.set("mvz2:gravity", spec.gravity);
			if (spec.maxTimeout != null) def.properties.set("mvz2:maxTimeout", spec.maxTimeout);
			if (spec.behaviour != null) attachBehaviour(engine, def, spec.behaviour);
		}
		attachBehaviour(engine, def, behaviour);
		return def;
	}

	/** Registers an area cart behaviour (sharing CartCommonBehaviour by default). */
	public static function registerCart(
		engine:LevelEngine,
		id:String,
		?behaviour:EntityBehaviour,
		?spec:CartRegistration
	):EntityDefinition {
		var full = normId(id);
		var def = ensureEntityDef(engine, full, EntityTypes.CART);
		var includeCommon = (spec == null || spec.includeCommonBehaviour != false);
		if (includeCommon) attachBehaviourById(engine, def, "mvz2:cart_common");
		if (spec != null) {
			if (spec.speed != null) def.properties.set("mvz2:speed", spec.speed);
			if (spec.behaviour != null) attachBehaviour(engine, def, spec.behaviour);
		}
		attachBehaviour(engine, def, behaviour);
		return def;
	}

	/** Registers a pickup behaviour (sharing PickupMotionBehaviour by default without duplicating core pickups). */
	public static function registerPickup(
		engine:LevelEngine,
		id:String,
		?behaviour:EntityBehaviour,
		?spec:PickupRegistration
	):EntityDefinition {
		var full = normId(id);
		var existed = engine.getEntityDefinition(full) != null;
		var def = ensureEntityDef(engine, full, EntityTypes.PICKUP);
		var includeCommon = (spec == null || spec.includeCommonBehaviour != false);
		var hasOwnPickupBeh = engine.behaviourDefs.exists(full);
		if (includeCommon && !hasOwnPickupBeh) attachBehaviourById(engine, def, "mvz2:pickup_common");
		if (spec != null) {
			if (spec.energyValue != null && (!existed || !def.properties.hasOwn("mvz2:energyValue"))) {
				def.properties.set("mvz2:energyValue", spec.energyValue);
			}
			if (spec.moneyValue != null && (!existed || !def.properties.hasOwn("mvz2:moneyValue"))) {
				def.properties.set("mvz2:moneyValue", spec.moneyValue);
			}
			if (spec.maxTimeout != null && (!existed || !def.properties.hasOwn("mvz2:maxTimeout"))) {
				def.properties.set("mvz2:maxTimeout", spec.maxTimeout);
			}
			if (spec.behaviour != null) attachBehaviour(engine, def, spec.behaviour);
		}
		attachBehaviour(engine, def, behaviour);
		return def;
	}

	// =========================================================================
	// XML-BACKED DEFAULT STAT / COST / RECHARGE / HP LOOKUPS (WITH FALLBACKS)
	// =========================================================================

	public static function getEntityStats(engine:LevelEngine, id:String):EntityStatDefaults {
		var full = normId(id);
		var def = engine != null ? engine.getEntityDefinition(full) : null;
		if (def == null) {
			return {
				id: full,
				entityType: EntityTypes.PLANT,
				cost: 100,
				maxHealth: 200.0,
				damage: 20.0,
				speed: 1.0,
				attackSpeed: 1.0,
				produceSpeed: 1.0,
				rechargeId: VanillaIDs.RECHARGE_SHORT,
				placement: "normal",
				upgradeFrom: "",
				isTriggerable: false,
				isFlying: false,
				shell: "mvz2:flesh"
			};
		}
		var rec = def.getRechargeId();
		var pl = def.properties.getID("mvz2:placement");
		var upg = def.properties.getID("mvz2:upgradeFrom");
		var sh = def.properties.getID("mvz2:shell");
		return {
			id: full,
			entityType: def.entityType,
			cost: def.getCost(),
			maxHealth: def.getMaxHealth(),
			damage: def.properties.getFloat("mvz2:damage", 20.0),
			speed: def.properties.getFloat("mvz2:speed", 1.0),
			attackSpeed: def.properties.getFloat("mvz2:attackSpeed", 1.0),
			produceSpeed: def.properties.getFloat("mvz2:produceSpeed", 1.0),
			rechargeId: rec != null ? rec.full : VanillaIDs.RECHARGE_SHORT,
			placement: pl != null ? pl.path : "normal",
			upgradeFrom: upg != null ? upg.full : "",
			isTriggerable: def.properties.getBool("mvz2:triggerActive", false),
			isFlying: def.properties.getBool("mvz2:isFlying", false) || def.properties.getBool("mvz2:flying", false),
			shell: sh != null ? sh.full : "mvz2:flesh"
		};
	}

	public static inline function getDefaultCost(engine:LevelEngine, id:String, fallback:Int = 100):Int {
		var def = engine != null ? engine.getEntityDefinition(normId(id)) : null;
		return def != null ? def.getCost() : fallback;
	}

	public static inline function getDefaultMaxHealth(engine:LevelEngine, id:String, fallback:Float = 200.0):Float {
		var def = engine != null ? engine.getEntityDefinition(normId(id)) : null;
		return def != null ? def.getMaxHealth() : fallback;
	}

	public static inline function getDefaultRechargeId(engine:LevelEngine, id:String, fallback:String = VanillaIDs.RECHARGE_SHORT):String {
		var def = engine != null ? engine.getEntityDefinition(normId(id)) : null;
		var rec = def != null ? def.getRechargeId() : null;
		return rec != null ? rec.full : fallback;
	}

	public static inline function getDefaultDamage(engine:LevelEngine, id:String, fallback:Float = 20.0):Float {
		var def = engine != null ? engine.getEntityDefinition(normId(id)) : null;
		return def != null ? def.properties.getFloat("mvz2:damage", fallback) : fallback;
	}

	// =========================================================================
	// CORE SETUP & STAGE LAUNCHERS (100% BACKWARDS-COMPATIBLE)
	// =========================================================================

	public static function setup(engine:LevelEngine, readText:String->String):PrologueStageRunner {
		// 1. Register Recharges (exact ShortRecharge / LongRecharge / VeryLongRecharge)
		engine.registerRechargeDef(new RechargeDefinition(NamespaceID.parse(VanillaIDs.RECHARGE_NONE), 0, 0));
		engine.registerRechargeDef(new RechargeDefinition(NamespaceID.parse(VanillaIDs.RECHARGE_SHORT), 0, 225));
		engine.registerRechargeDef(new RechargeDefinition(NamespaceID.parse(VanillaIDs.RECHARGE_LONG), 600, 900));
		engine.registerRechargeDef(new RechargeDefinition(NamespaceID.parse(VanillaIDs.RECHARGE_VERY_LONG), 1050, 1500));

		// 2. Load real MVZ2 XML metadata
		MetaLoader.loadAll(engine, readText);

		// 3. Register Prologue & Complete Halloween Chapter 1 Behaviours + shared pickup/cart/projectile behaviours
		engine.registerBehaviour(new DispenserBehaviour());
		engine.registerBehaviour(new FurnaceBehaviour());
		engine.registerBehaviour(new ObsidianBehaviour());
		engine.registerBehaviour(new MineTNTBehaviour());
		engine.registerBehaviour(new SmallDispenserBehaviour());
		engine.registerBehaviour(new MoonlightSensorBehaviour());
		engine.registerBehaviour(new GlowstoneBehaviour());
		engine.registerBehaviour(new PunchtonBehaviour());
		engine.registerBehaviour(new TNTBehaviour());
		engine.registerBehaviour(new SoulFurnaceBehaviour());
		engine.registerBehaviour(new SilvenserBehaviour());
		engine.registerBehaviour(new MagichestBehaviour());
		engine.registerBehaviour(new EnemyCoreBehaviour());
		engine.registerBehaviour(new SkeletonBehaviour());
		engine.registerBehaviour(new GhostBehaviour());
		engine.registerBehaviour(new MummyBehaviour());
		engine.registerBehaviour(new NecromancerBehaviour());
		engine.registerBehaviour(new FrankensteinBehaviour());
		engine.registerBehaviour(new ProjectileCommonBehaviour());
		engine.registerBehaviour(new PickupMotionBehaviour());
		engine.registerBehaviour(new PickupMotionBehaviour("mvz2:pickup_common"));
		engine.registerBehaviour(new PickupMotionBehaviour(VanillaIDs.STARSHARD));
		engine.registerBehaviour(new PickupMotionBehaviour(VanillaIDs.EMERALD));
		engine.registerBehaviour(new PickupMotionBehaviour(VanillaIDs.RUBY));
		engine.registerBehaviour(new PickupMotionBehaviour(VanillaIDs.SAPPHIRE));
		engine.registerBehaviour(new PickupMotionBehaviour(VanillaIDs.DIAMOND));
		engine.registerBehaviour(new PickupMotionBehaviour(VanillaIDs.GUNPOWDER));
		engine.registerBehaviour(new PickupMotionBehaviour(VanillaIDs.FURIOUS_GUNPOWDER));
		engine.registerBehaviour(new CartCommonBehaviour());
		engine.registerBehaviour(new MinerBehaviour());

		// Register canonical Frankenstein boss metadata
		registeredBossMeta.set(VanillaIDs.FRANKENSTEIN, {
			id: VanillaIDs.FRANKENSTEIN,
			hpTheme: "frankenstein",
			bgmTrack: VanillaIDs.BGM_HALLOWEEN_BOSS,
			bgmPhase2Track: VanillaIDs.BGM_HALLOWEEN_BOSS
		});

		// 4. Build StageRegistry from real stages.xml (with complete 7-chapter fallback specs & Boss hooks)
		var registry = new StageRegistry();
		try {
			var stagesXml = readText("metas/stages.xml");
			if (stagesXml != null && stagesXml.length > 0) {
				registry.loadFromXml(stagesXml);
			}
		} catch (_:Dynamic) {}

		// 5. Bootstrap ALL 8 Wave 3 chapter & upgrade modules + bind all behaviours to EntityDefinitions
		registerAll(engine, registry);

		// 6. Attach Stage Runner with StageRegistry delegation
		var runner = new PrologueStageRunner();
		runner.stageRegistry = registry;
		engine.onStageUpdate = runner.update;
		return runner;
	}

	public static function startPrologue(engine:LevelEngine, runner:PrologueStageRunner):Void {
		startStage(engine, runner, VanillaIDs.AREA_DAY, VanillaIDs.STAGE_PROLOGUE, VanillaIDs.PROLOGUE_STARTERS);
	}

	public static function startStage(engine:LevelEngine, runner:PrologueStageRunner, areaId:String, stageId:String, loadout:Array<String>):Void {
		if (stageId == VanillaIDs.STAGE_HALLOWEEN_6) loadout = [VanillaIDs.GLOWSTONE, VanillaIDs.OBSIDIAN, VanillaIDs.PUNCHTON];
		engine.initStage(areaId, stageId, loadout);
		runner.reset(engine);
	}

	/** Launches ANY of the 118 MVZ2 stages across all 7 Chapters, Arcade Minigames, Boss Revenges, I-Zombie, & Endless! */
	public static function startRegisteredStage(
		engine:LevelEngine,
		runner:PrologueStageRunner,
		stageId:String,
		?loadout:Array<String>,
		?save:SaveManager
	):Void {
		if (runner.stageRegistry == null) runner.stageRegistry = new StageRegistry();
		ChapterBootstrap.registerAllBossHooks(runner.stageRegistry);
		runner.stageRegistry.setupStage(engine, stageId, save, loadout, runner);
	}
}
