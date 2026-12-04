package pvzengine.level;

import mvz2.vanilla.chapters.ArtifactsAndCurses.ArtifactManager;
import mvz2.vanilla.stages.AreaMechanics;
import pvzengine.base.CallbackSystem;
import pvzengine.base.NamespaceID;
import pvzengine.level.Armor;
import pvzengine.level.Damage;
import pvzengine.level.SeedPack;
import pvzengine.level.StageDefinition;
import pvzengine.tools.Rng;
import pvzengine.tools.Vec3;

enum LevelState {
	Playing;
	Victory;
	GameOver;
}

typedef VfxEvent = {
	kind:String, // "explosion", "hit", "plant", "dig", "redstone", "broken_armor", "gore", "fragment", "muzzle_flash"
	x:Float,
	y:Float,
	z:Float,
	color:Int,
	radius:Float,
	?extra:String
};

/**
 * Haxe port of PVZEngine.Level.LevelEngine.
 * Runs deterministic 30 TPS simulation for grids, entities, collisions, energy, seed packs,
 * artifacts/curses, area mechanics, triggers, and stage waves.
 */
class LevelEngine {
	public static inline final TPS:Int = 30;

	public final callbacks:CallbackSystem = new CallbackSystem();
	public final shells:ShellRegistry = new ShellRegistry();
	public final rng:Rng;

	// Registries
	public final entityDefs:Map<String, EntityDefinition> = new Map();
	public final behaviourDefs:Map<String, EntityBehaviour> = new Map();
	public final armorDefs:Map<String, ArmorDefinition> = new Map();
	public final rechargeDefs:Map<String, RechargeDefinition> = new Map();
	public final areaDefs:Map<String, AreaDefinition> = new Map();
	public final stageDefs:Map<String, StageDefinition> = new Map();
	public final spawnDefs:Map<String, SpawnEntryDefinition> = new Map();
	public final triggerHandlers:Map<String, Entity->Bool> = new Map();

	// Active Area & Stage geometry (exact PVZEngineUnity LevelEngine_Grids math)
	public var area:AreaDefinition;
	public var stage:StageDefinition;
	public var areaId:String = "";
	public var gridWidth:Float = 80;
	public var gridHeight:Float = 80;
	public var gridLeftX:Float = 260;
	public var gridBottomZ:Float = 80;
	public var maxLaneCount:Int = 5;
	public var maxColumnCount:Int = 9;
	public var entityLaneZOffset:Float = 16;

	// Runtime state
	public final grids:Array<LawnGrid> = [];
	public final entities:Array<Entity> = [];
	public final seedPacks:Array<SeedPack> = [];
	public var conveyor(default, null):Null<Conveyor>;
	public var energy:Int = 50;
	public var maxEnergy:Int = 9990;
	public var starshards:Int = 1;
	public var maxStarshards:Int = 3;
	public var tickCount:Int = 0;
	public var thunderTicks:Int = 0;
	public var stormActive:Bool = false;
	public var stormDarkTicks:Int = 0;
	public var bossBarActive:Bool = false;
	public var bgmOverride:String = "";
	public var currentWave:Int = 0;
	public var totalWaves:Int = 10;
	public var state:LevelState = Playing;
	public var paused:Bool = false;
	public var autoCollect:Bool = false;
	public var enemiesKilled:Int = 0;
	public var totalEnemiesSpawned:Int = 0;
	public var hordeMusicActive:Bool = false;

	// Wave 2 core foundation state (Ch1-7 chapters, difficulty, artifacts/curses, triggers, bosses)
	public var difficulty:String = "normal";
	public var equippedArtifacts:Array<String> = [];
	public var activeCurses:Array<String> = [];
	public var artifactManager:ArtifactManager = new ArtifactManager();
	public var money:Int = 0;
	public var endlessFlags:Int = 0;
	public var isTriggerMode:Bool = false;
	public var reverseMode:Bool = false;
	public var darknessLevel:Float = 0.0;
	public var activeBossId:String = "";
	public var bossHpTheme:String = "";

	// Hooks for presentation layer (Heaps renderer / audio / HUD / UI)
	public var onPlaySound:Null<String->Void> = null;
	public var onSpawnVfx:Null<VfxEvent->Void> = null;
	public var onBanner:Null<String->Int->Void> = null;
	public var onStageUpdate:Null<LevelEngine->Void> = null;
	public var onSpawnEffect:Null<String->Float->Float->Dynamic->Void> = null;
	public var onRequestFateChoice:Null<Array<String>->(Int->Void)->Void> = null;
	public var onUnlockAchievement:Null<String->Void> = null;
	public var onRecordStat:Null<String->String->Int->Void> = null;
	public var onBossHpChanged:Null<String->Float->Float->Void> = null;

	var nextEntityId:Int = 1;

	public function new(seed:Int = 202607) {
		this.rng = new Rng(seed);
	}

	public function registerBehaviour(b:EntityBehaviour):Void {
		behaviourDefs.set(b.id.full, b);
	}

	public function registerEntityDef(d:EntityDefinition):Void {
		entityDefs.set(d.id.full, d);
	}

	public function registerArmorDef(a:ArmorDefinition):Void {
		armorDefs.set(a.id.full, a);
	}

	public function registerRechargeDef(r:RechargeDefinition):Void {
		rechargeDefs.set(r.id.full, r);
	}

	public function registerTriggerHandler(entityId:String, handler:Entity->Bool):Void {
		var key = entityId.indexOf(":") >= 0 ? entityId : 'mvz2:$entityId';
		triggerHandlers.set(key, handler);
	}

	public function bindBehavioursToDefinitions():Void {
		for (def in entityDefs) {
			def.behaviours.resize(0);
			// Add behaviours listed in entities.xml + matching self-ID behaviour
			for (bid in def.behaviourIds) {
				var b = behaviourDefs.get(bid.full);
				if (b != null && def.behaviours.indexOf(b) < 0) {
					def.behaviours.push(b);
				}
			}
			var selfB = behaviourDefs.get(def.id.full);
			if (selfB != null && def.behaviours.indexOf(selfB) < 0) {
				def.behaviours.push(selfB);
			}
		}
	}

	public inline function getEntityDefinition(id:String):Null<EntityDefinition> return entityDefs.get(id);
	public inline function getArmorDefinition(id:String):Null<ArmorDefinition> return armorDefs.get(id);
	public inline function getRechargeDefinition(id:String):Null<RechargeDefinition> return rechargeDefs.get(id);

	public function initStage(areaId:String, stageId:String, starterContraptions:Array<String>):Void {
		var a = areaDefs.get(areaId);
		var s = stageDefs.get(stageId);
		if (a == null) throw 'Unknown area: $areaId';
		if (s == null) throw 'Unknown stage: $stageId';

		area = a;
		stage = s;
		this.areaId = a.id.full;
		gridWidth = a.gridWidth;
		gridHeight = a.gridHeight;
		gridLeftX = a.leftX;
		gridBottomZ = a.bottomZ;
		maxLaneCount = a.lanes;
		maxColumnCount = a.columns;

		// Reset runtime state
		grids.resize(0);
		entities.resize(0);
		seedPacks.resize(0);
		conveyor = s.conveyorPool.length > 0 ? new Conveyor(this, new Rng(rng.nextInt(1, 0x7FFFFFFF))) : null;
		tickCount = 0;
		thunderTicks = 0;
		stormActive = false;
		stormDarkTicks = 0;
		bossBarActive = false;
		activeBossId = "";
		bossHpTheme = "";
		bgmOverride = "";
		isTriggerMode = false;
		reverseMode = false;
		darknessLevel = 0.0;
		currentWave = 0;
		totalWaves = s.getTotalWaves();
		energy = s.startEnergy;
		starshards = 1;
		state = Playing;
		paused = false;
		enemiesKilled = 0;
		totalEnemiesSpawned = 0;
		hordeMusicActive = false;
		nextEntityId = 1;

		// Build grids (lane 0 = top, lane max-1 = bottom — matches PVZEngineUnity)
		for (lane in 0...maxLaneCount) {
			for (col in 0...maxColumnCount) {
				var idx = lane * maxColumnCount + col;
				var terrain = idx < a.gridTerrains.length ? a.gridTerrains[idx] : new NamespaceID("mvz2", "grass");
				var grid = new LawnGrid(this, col, lane, terrain);
				grid.elevation = AreaMechanics.getGroundY(this.areaId, getEntityColumnX(col), getEntityLaneZ(lane), 0);
				grids.push(grid);
			}
		}

		// Build SeedPacks
		if (conveyor == null) for (id in starterContraptions) addSeedPack(id);

		// Spawn area carts on every lane at x = leftX - 42
		var cartId = a.cartId != null && entityDefs.exists(a.cartId.full) ? a.cartId.full : "mvz2:minecart";
		for (lane in 0...maxLaneCount) {
			var z = getEntityLaneZ(lane);
			spawn(cartId, new Vec3(gridLeftX - 42, 0, z));
		}

		// Exact Day.cs: spawn the Redstone Miner machine at (600, 0, 60) for daytime areas!
		if (a.tags.indexOf("mvz2:day") >= 0 && entityDefs.exists("mvz2:miner")) {
			spawn("mvz2:miner", new Vec3(600, 0, 60));
		}

		// Apply equipped artifacts / curses / difficulty modifiers cleanly
		artifactManager.setLoadout(equippedArtifacts, activeCurses, difficulty);
		if (equippedArtifacts.length > 0 || activeCurses.length > 0 || (difficulty != "normal" && difficulty != "mvz2:normal")) {
			artifactManager.onLevelStart(this);
		}
	}

	// ---- Exact PVZEngineUnity Grid & Elevation Coordinate Math ----

	public function getGroundY(x:Float, z:Float):Float {
		if (areaId == null || areaId.length == 0) return 0.0;
		return AreaMechanics.getGroundY(areaId, x, z, tickCount);
	}

	public function addSeedPack(id:String):Null<SeedPack> {
		var def = getEntityDefinition(id);
		if (def == null) return null;
		var recharge = def.getRechargeId();
		var rule = recharge == null ? null : getRechargeDefinition(recharge.full);
		if (rule == null) rule = getRechargeDefinition("mvz2:short");
		var pack = new SeedPack(this, seedPacks.length, def, rule);
		seedPacks.push(pack);
		return pack;
	}

	public inline function getGridRightX():Float return gridLeftX + maxColumnCount * gridWidth;
	public inline function getGridTopZ():Float return gridBottomZ + maxLaneCount * gridHeight;

	public inline function getLaneZ(lane:Int):Float {
		return getGridTopZ() - (lane + 1) * gridHeight;
	}

	public inline function getEntityLaneZ(lane:Int):Float {
		return getLaneZ(lane) + entityLaneZOffset;
	}

	public inline function getLaneCenterZ(lane:Int):Float {
		return getLaneZ(lane) + gridHeight * 0.5;
	}

	public inline function getColumnX(col:Int):Float {
		return gridLeftX + col * gridWidth;
	}

	public inline function getEntityColumnX(col:Int):Float {
		return getColumnX(col) + gridWidth * 0.5;
	}

	public inline function getEntityGridPosition(col:Int, lane:Int):Vec3 {
		return new Vec3(getEntityColumnX(col), 0, getEntityLaneZ(lane));
	}

	public inline function getLane(z:Float):Int {
		return Math.floor((getGridTopZ() - z) / gridHeight);
	}

	public inline function getColumn(x:Float):Int {
		return Math.floor((x - gridLeftX) / gridWidth);
	}

	public function getGrid(col:Int, lane:Int):Null<LawnGrid> {
		if (col < 0 || col >= maxColumnCount || lane < 0 || lane >= maxLaneCount) return null;
		return grids[lane * maxColumnCount + col];
	}

	// ---- Entity Management & Combat Helpers ----

	public function spawn(entityId:String, pos:Vec3, ?spawner:Entity):Null<Entity> {
		var def = entityDefs.get(entityId);
		if (def == null) return null;
		var e = new Entity(nextEntityId++, this, def, pos, rng.nextInt(1, 0x7FFFFFFF));
		e.spawner = spawner;
		entities.push(e);
		e.init();
		if (e.type == EntityTypes.ENEMY) {
			totalEnemiesSpawned++;
			artifactManager.onEnemySpawned(this, e);
		} else if (e.type == EntityTypes.BOSS) {
			activeBossId = e.definition.id.full;
			artifactManager.onEnemySpawned(this, e);
			notifyBossHpChanged(e);
		}
		return e;
	}

	/** Unified damage dispatch respecting Artifact/Curse damage multipliers & Entity.takeDamage */
	public function damageEntity(target:Entity, amount:Float, effects:Int = 0, ?source:Entity):DamageOutput {
		if (target == null || target.removed || target.isDead || amount <= 0) return new DamageOutput();
		var finalAmt = amount;
		if (EntityTypes.isEnemyType(target.type) && target.faction == 1 && artifactManager != null) {
			finalAmt *= artifactManager.getEnemyDamageTakenMultiplier(target, effects);
		}
		return target.takeDamage(new DamageInput(finalAmt, effects, source));
	}

	public function placeContraptionFromSeed(seedIndex:Int, col:Int, lane:Int):Null<Entity> {
		if (state != Playing) return null;
		if (seedIndex < 0 || seedIndex >= seedPacks.length) return null;
		var pack = seedPacks[seedIndex];
		var grid = getGrid(col, lane);
		if (grid == null || !pack.canUse() || !grid.canPlace(pack.entityDef)) {
			playSound("buzzer");
			return null;
		}

		// Handle upgrade contraption replacing base contraption on the grid
		var upgradeFrom = pack.entityDef.properties.getID("mvz2:upgradeFrom");
		if (upgradeFrom != null) {
			var baseEnt = grid.getMainEntity();
			if (baseEnt == null || baseEnt.definition.id.full != upgradeFrom.full) {
				var carEnt = grid.getEntity(LawnGrid.LAYER_CARRIER);
				if (carEnt != null && carEnt.definition.id.full == upgradeFrom.full) baseEnt = carEnt;
			}
			if (baseEnt != null) {
				baseEnt.remove();
			}
		}

		var pos = getEntityGridPosition(col, lane);
		pos.y = getGroundY(pos.x, pos.z);
		var e = spawn(pack.entityDef.id.full, pos);
		if (e != null) {
			if (pack.poolIndex >= 0) {
				e.conveyorPoolIndex = pack.poolIndex;
				seedPacks.splice(seedIndex, 1);
				for (i in seedIndex...seedPacks.length) seedPacks[i].index = i;
			} else {
				energy -= pack.getCost();
				pack.startCooldown();
			}
			grid.setEntity(e);
			artifactManager.onContraptionPlaced(this, e);
			recordStat("mvz2:contraption_placed", e.definition.id.full, 1);
			var placeSound = e.properties.getID("mvz2:placeSound");
			if (placeSound != null && placeSound.path == "grass") {
				playSound("grass1");
			} else if (placeSound != null && placeSound.path == "wood") {
				playSound("wood1");
			} else {
				playSound("stone1");
			}
			spawnVfx("plant", pos.x, pos.y + 10, pos.z, 0xC8E6A0, 26);
		}
		return e;
	}

	public function digContraption(col:Int, lane:Int):Bool {
		if (state != Playing) return false;
		var grid = getGrid(col, lane);
		if (grid == null) return false;
		var ent = grid.getMainEntity();
		if (ent == null) ent = grid.getEntity(LawnGrid.LAYER_PROTECTOR);
		if (ent == null) ent = grid.getEntity(LawnGrid.LAYER_CARRIER);
		if (ent == null || ent.type != EntityTypes.PLANT) return false;
		var pos = ent.position.clone();
		var idStr = ent.definition.id.full;
		ent.remove();
		playSound("pickaxe");
		spawnVfx("dig", pos.x, pos.y + 18, pos.z, 0xA89078, 28, idStr);
		return true;
	}

	/** Triggers a triggerable contraption (TNT, Thunder Drum, Black Hole Bomb, Wooden Fan, Force Pad, Nuke, Ejector, Transfenser, etc.) */
	public function triggerContraption(e:Entity):Bool {
		if (state != Playing || e == null || e.removed || e.isDead || e.type != EntityTypes.PLANT) return false;
		if (!e.triggerReady && e.triggerCooldown > 0) {
			playSound("buzzer");
			return false;
		}
		var handler = e.onTriggerCallback != null ? e.onTriggerCallback : triggerHandlers.get(e.definition.id.full);
		if (handler != null) {
			var ok = handler(e);
			if (!ok) {
				playSound("buzzer");
				return false;
			}
			e.isTriggered = true;
			playSound("click");
			return true;
		}
		if (!e.triggerReady && !e.properties.getBool("mvz2:triggerActive", false)) {
			return false;
		}
		// Default trigger fallback: mark triggered flag for behaviours polling entity.isTriggered / customData
		e.isTriggered = true;
		e.setBool("triggerRequested", true);
		e.triggerReady = false;
		playSound("click");
		return true;
	}

	public function triggerContraptionAt(col:Int, lane:Int):Bool {
		var grid = getGrid(col, lane);
		if (grid == null) return false;
		var ent = grid.getMainEntity();
		if (ent == null) ent = grid.getEntity(LawnGrid.LAYER_CARRIER);
		if (ent == null) ent = grid.getEntity(LawnGrid.LAYER_PROTECTOR);
		if (ent == null) return false;
		return triggerContraption(ent);
	}

	public function addEnergy(amount:Int):Void {
		energy += amount;
		if (energy < 0) energy = 0;
		if (energy > maxEnergy) energy = maxEnergy;
	}

	public function addMoney(amount:Int):Void {
		money += amount;
		if (money < 0) money = 0;
	}

	public function addStarshard(amount:Int = 1):Void {
		starshards += amount;
		if (starshards < 0) starshards = 0;
		if (starshards > maxStarshards) starshards = maxStarshards;
	}

	public function evokeContraption(col:Int, lane:Int):Bool {
		if (state != Playing || starshards <= 0) {
			playSound("buzzer");
			return false;
		}
		var grid = getGrid(col, lane);
		if (grid == null) return false;
		var ent = grid.getMainEntity();
		if (ent == null || ent.type != EntityTypes.PLANT || !ent.canEvoke()) {
			playSound("buzzer");
			return false;
		}
		starshards--;
		ent.evoke();
		artifactManager.onContraptionEvoked(this, ent);
		recordStat("mvz2:contraption_evoked", ent.definition.id.full, 1);
		playSound("starshard_use");
		spawnVfx("evoke", ent.position.x, ent.position.y + 30, ent.position.z, 0xFFDD44, 48);
		return true;
	}

	public function collectPickupAt(worldX:Float, worldZ:Float, pickRadius:Float = 38.0):Bool {
		for (e in entities) {
			if (e.removed || e.type != EntityTypes.PICKUP || e.isCollected) continue;
			var visualZ = e.position.z + e.position.y;
			var dx = e.position.x - worldX;
			var dz = visualZ - worldZ;
			if (dx * dx + dz * dz <= pickRadius * pickRadius) {
				collectPickup(e);
				return true;
			}
		}
		return false;
	}

	public function collectPickup(pickup:Entity):Void {
		if (pickup.isCollected || pickup.removed) return;
		pickup.isCollected = true;
		pickup.collectProgress = 0.0;
		pickup.collectStartPos = pickup.position.clone();
		var idFull = pickup.definition.id.full;
		if (idFull == "mvz2:starshard") {
			addStarshard();
			playSound("starshard_use");
			return;
		}
		if (idFull == "mvz2:emerald" || idFull == "mvz2:ruby" || idFull == "mvz2:sapphire" || idFull == "mvz2:diamond") {
			var gemValue = switch (idFull) {
				case "mvz2:diamond": 500;
				case "mvz2:sapphire": 100;
				case "mvz2:ruby": 50;
				default: 10;
			};
			addMoney(gemValue);
			artifactManager.onGemCollected(this, pickup.definition.id.path, pickup.position.x, pickup.position.z);
			playSound("gem");
			spawnVfx("evoke", pickup.position.x, pickup.position.y + 12, pickup.position.z, 0x44FFAA, 20);
			return;
		}
		var val = pickup.properties.getInt("mvz2:energyValue", 25);
		addEnergy(val);
		playSound("points");
		spawnVfx("redstone", pickup.position.x, pickup.position.y + 12, pickup.position.z, 0xFF3333, 20);
	}

	public inline function isDay():Bool {
		return area != null && area.tags.indexOf("mvz2:day") >= 0;
	}

	/** 1:1 LightComponent.IsIlluminated: checks if any light source (Furnace/Glowstone/Carriage) illuminates this entity */
	public function isIlluminated(target:Entity):Bool {
		if (thunderTicks > 0) return true;
		if (isDay()) return true;
		for (e in entities) {
			if (e.removed || e.isDead) continue;
			if (!e.properties.getBool("mvz2:isLightSource", false)) continue;
			// Exact MVZ2 entities.xml lightRange is full box size (e.g. glowstone=256 -> half-extent 128)
			var lr = e.properties.getVec3("mvz2:lightRange", new Vec3(80, 80, 80));
			var dx = Math.abs(e.position.x - target.position.x);
			var dz = Math.abs(e.position.z - target.position.z);
			if (dx <= lr.x * 0.5 && dz <= lr.z * 0.5) return true;
		}
		return false;
	}

	public function findEntities(predicate:Entity->Bool):Array<Entity> {
		var out:Array<Entity> = [];
		for (e in entities) {
			if (!e.removed && predicate(e)) out.push(e);
		}
		return out;
	}

	public function countAliveEnemies():Int {
		var c = 0;
		for (e in entities) {
			if (!e.removed && !e.isDead && e.faction == 1 && EntityTypes.isEnemyType(e.type)) c++;
		}
		return c;
	}

	/** Returns the active Boss entity if present and alive (for Boss HP bar!) */
	public function getActiveBoss():Null<Entity> {
		for (e in entities) {
			if (!e.removed && !e.isDead && e.type == EntityTypes.BOSS) return e;
		}
		return null;
	}

	/** Returns the Boss entity while still present on lawn (including death animation, for Boss HP bar at 0%) */
	public function getDisplayBoss():Null<Entity> {
		for (e in entities) {
			if (!e.removed && e.type == EntityTypes.BOSS) return e;
		}
		return null;
	}

	/** Returns current Boss HP ratio [0..1], or 0 if no Boss is present/alive */
	public function getBossHpRatio():Float {
		var b = getActiveBoss();
		if (b == null || b.maxHealth <= 0) return 0.0;
		return Math.max(0.0, Math.min(1.0, b.health / b.maxHealth));
	}

	public function notifyBossHpChanged(?boss:Entity):Void {
		var b = boss != null ? boss : getDisplayBoss();
		if (b == null) {
			activeBossId = "";
			if (onBossHpChanged != null) onBossHpChanged("", 0.0, 0.0);
			return;
		}
		activeBossId = b.definition.id.full;
		if (onBossHpChanged != null) {
			onBossHpChanged(activeBossId, Math.max(0.0, b.health), b.maxHealth);
		}
	}

	public function screenShake(amp:Float, ticks:Int):Void {
		spawnVfx("shake", 0, 0, 0, 0, amp, Std.string(ticks));
	}

	public function playSound(soundKey:String):Void {
		if (onPlaySound != null) onPlaySound(soundKey);
	}

	public function spawnVfx(kind:String, x:Float, y:Float, z:Float, color:Int, radius:Float, ?extra:String):Void {
		if (onSpawnVfx != null) {
			onSpawnVfx({kind: kind, x: x, y: y, z: z, color: color, radius: radius, extra: extra});
		}
	}

	public function spawnEffect(effectId:String, x:Float, z:Float, ?data:Dynamic):Void {
		if (onSpawnEffect != null) {
			onSpawnEffect(effectId, x, z, data);
		} else {
			spawnVfx(effectId, x, getGroundY(x, z), z, 0xFFFFFF, 32.0, data != null ? Std.string(data) : null);
		}
	}

	public function requestFateChoice(options:Array<String>, onChosen:Int->Void):Void {
		if (onRequestFateChoice != null) {
			onRequestFateChoice(options, onChosen);
		} else if (onChosen != null) {
			onChosen(0);
		}
	}

	public function unlockAchievement(achievementId:String):Void {
		if (onUnlockAchievement != null && achievementId != null && achievementId.length > 0) {
			onUnlockAchievement(achievementId);
		}
	}

	public function recordStat(category:String, entryId:String, delta:Int = 1):Void {
		if (onRecordStat != null && category != null && entryId != null) {
			onRecordStat(category, entryId, delta);
		}
	}

	public function showBanner(text:String, durationTicks:Int = 90):Void {
		if (onBanner != null) onBanner(text, durationTicks);
	}

	// ---- Main 30 TPS Simulation Step ----

	public function update():Void {
		if (paused || state != Playing) return;
		tickCount++;
		if (thunderTicks > 0) thunderTicks--;

		// 1. Update SeedPacks & Artifacts/Curses tick
		for (sp in seedPacks) sp.update();
		if (conveyor != null) conveyor.update();
		if (artifactManager != null) artifactManager.onTick(this);

		// 2. Stage runner (wave spawning, area mechanics, minigames, bosses, victory check)
		if (onStageUpdate != null) onStageUpdate(this);

		// 3. Update Entities (snapshot so spawns during update are safe)
		var snapshot = entities.copy();
		for (e in snapshot) {
			if (!e.removed) e.update();
		}

		// 4. Collisions (broadphase by lane/XZ overlap)
		runCollisions();

		// 5. Check Game Over (hostile enemy crossed left defense line x <= gridLeftX - 95)
		for (e in entities) {
			if (!e.removed && !e.isDead && e.type == EntityTypes.ENEMY && e.faction == 1 && e.position.x <= gridLeftX - 95) {
				state = GameOver;
				playSound("scream");
				playSound("lose_music");
				showBanner("THE ZOMBIES ENTERED YOUR HOUSE!", 300);
				break;
			}
		}

		// 6. Sweep removed entities
		var i = entities.length - 1;
		while (i >= 0) {
			if (entities[i].removed) {
				entities.splice(i, 1);
			}
			i--;
		}
	}

	function runCollisions():Void {
		var count = entities.length;
		for (i in 0...count) {
			var a = entities[i];
			if (!a.canBeTargeted()) continue;
			// Only projectiles, enemies, bosses, carts, and armed mines actively dispatch collisions
			var activeA = (a.type == EntityTypes.PROJECTILE || EntityTypes.isEnemyType(a.type) || a.type == EntityTypes.CART || a.type == EntityTypes.PLANT);
			if (!activeA) continue;
			for (j in (i + 1)...count) {
				var b = entities[j];
				if (!b.canBeTargeted()) continue;
				if (a.type == EntityTypes.PICKUP || b.type == EntityTypes.PICKUP) continue;
				// Fast reject on Z distance before full overlap check
				if (Math.abs(a.position.z - b.position.z) > 42) continue;
				if (!a.overlapsXZ(b)) continue;

				for (beh in a.definition.behaviours) {
					if (a.removed || b.removed) break;
					beh.postCollision(a, b);
				}
				for (beh in b.definition.behaviours) {
					if (a.removed || b.removed) break;
					beh.postCollision(b, a);
				}
			}
		}
	}
}
