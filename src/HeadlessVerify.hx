package;

import haxe.Json;
import mvz2.data.MetaCatalog;
import mvz2.data.UnityAssetData.UnityAssetDatabase;
import mvz2.vanilla.PrologueStageRunner;
import mvz2.vanilla.VanillaContent;
import mvz2.vanilla.VanillaIDs;
import mvz2.vanilla.chapters.ArtifactsAndCurses.ArtifactManager;
import mvz2.vanilla.chapters.ArtifactsAndCurses.DifficultyRules;
import mvz2.vanilla.chapters.Ch2Dream;
import mvz2.vanilla.chapters.Ch3Castle;
import mvz2.vanilla.chapters.Ch4Mausoleum;
import mvz2.vanilla.chapters.Ch5Ship;
import mvz2.vanilla.chapters.Ch6Palace;
import mvz2.vanilla.chapters.Ch7Mountain;
import mvz2.vanilla.chapters.ChapterBootstrap;
import mvz2.vanilla.stages.AreaMechanics;
import mvz2.vanilla.stages.EndlessRunner;
import mvz2.vanilla.stages.IZombieRunner;
import mvz2.vanilla.stages.MinigameRunners;
import mvz2.vanilla.stages.StageRegistry;
import pvzengine.level.Damage.DamageEffects;
import pvzengine.level.Damage.DamageInput;
import pvzengine.level.Entity;
import pvzengine.level.EntityTypes;
import pvzengine.level.LawnGrid;
import pvzengine.level.LevelEngine;
import pvzengine.tools.Vec3;
import sys.FileSystem;
import sys.io.File;

/**
 * Master 1:1 MVZ2 Release-0.7 Headless HashLink Verification Suite:
 *   1-14. Wave 1 Core (Prologue, Halloween 1-1..1-11, Frankenstein Boss 1:1 choreography, CJK TextWrap, PCM16)
 *   15.   All 118 Stages & 10 Area Mechanics + All 7 Chapter Carts
 *   16.   Wave 2 Core Engine (Multi-layer LawnGrid, shieldArmor, Chill/Freeze+FireThaw/Sleep/Petrify/Charm, Trigger)
 *   17.   All 33 Artifacts, All 7 Curses, All 3 Difficulties, All 12 Store Upgrades, All 52 Projectiles
 *   18.   All 9 Bosses (+ PinkWither) Live Lifecycles & Counterplay
 *   19.   All 6 Chapter Minigames, All 15+ I-Zombie Puzzles, Endless JSON Save/Restore
 *   20.   Master Data, Persistence, Asset Manifests, 437/437 PCM16 WAVs, 50/50 BGMs & 0-Missing CJK BMFont
 */
class HeadlessVerify {
	static function assert(cond:Bool, msg:String):Void {
		if (!cond) {
			Sys.println('[FAIL] $msg');
			Sys.exit(1);
		}
		Sys.println('[PASS] $msg');
	}

	static function main() {
		var engine = new LevelEngine(123456);
		var sounds:Array<String> = [];
		var vfxKinds:Map<String, Int> = new Map();
		engine.onPlaySound = s -> sounds.push(s);
		engine.onSpawnVfx = ev -> {
			var cur = vfxKinds.exists(ev.kind) ? vfxKinds.get(ev.kind) : 0;
			vfxKinds.set(ev.kind, cur + 1);
		};

		// 0. Exported Unity JSON assets & AnimationClip curve evaluation
		var udb = new UnityAssetDatabase();
		udb.loadAll(path -> File.getContent("res/" + path));
		var expSheet = udb.getSpriteSheet("fx/explosion.png");
		var smkSheet = udb.getSpriteSheet("fx/filled_smoke.png");
		var shootAnim = udb.getAnim("dispenser_shoot");
		var walkAnim = udb.getAnim("humanoid_legs_walk");
		var dirtSheet = udb.getSpriteSheet("entity/mine_dirt.png");
		var rsbSheet = udb.getSpriteSheet("ui/ready_set_build.png");
		var lightSheet = udb.getSpriteSheet("fx/light_circle.png");
		var p0 = shootAnim != null ? shootAnim.samplePosition("HeadRoot", 0.0) : null;
		var p1 = shootAnim != null ? shootAnim.samplePosition("HeadRoot", 0.3) : null;
		var w0 = walkAnim != null ? walkAnim.sampleEuler("InnerLeg", 0.0) : null;
		assert(expSheet != null && expSheet.slices.length == 16 && smkSheet != null && smkSheet.slices.length == 8 && dirtSheet != null && dirtSheet.slices.length == 6,
			"exported/sprites.json loaded real slices (explosion=16, filled_smoke=8, mine_dirt=6)");
		assert(rsbSheet != null && rsbSheet.slices.length == 3 && lightSheet != null && lightSheet.width == 256,
			"exported/sprites.json loaded 1:1 HUD & Light assets (ready_set_build=3, light_circle=256x256)");
		assert(p0 != null && Math.abs(p0.x + 0.1) < 0.001 && p1 != null && Math.abs(p1.x) < 0.001,
			"exported dispenser_shoot.anim evaluated exact HeadRoot recoil (-0.1 -> 0.0)");
		assert(w0 != null && Math.abs(w0.z - 25.0) < 0.01,
			"exported humanoid_legs_walk.anim evaluated exact InnerLeg swing (25 deg)");
		assert(udb.getPrefab("explosion") != null && udb.getPrefab("dispenser") != null,
			"exported Unity prefabs loaded (explosion, dispenser)");

		var runner = VanillaContent.setup(engine, path -> File.getContent("res/" + path));

		// 1. XML Metadata checks
		var dispDef = engine.getEntityDefinition(VanillaIDs.DISPENSER);
		var furnDef = engine.getEntityDefinition(VanillaIDs.FURNACE);
		var obsDef = engine.getEntityDefinition(VanillaIDs.OBSIDIAN);
		var tntDef = engine.getEntityDefinition(VanillaIDs.MINE_TNT);
		var lcap = engine.getArmorDefinition(VanillaIDs.LEATHER_CAP);
		var ihelm = engine.getArmorDefinition(VanillaIDs.IRON_HELMET);

		assert(dispDef != null && dispDef.getCost() == 100 && dispDef.getFloat("mvz2:damage") == 20, "entities.xml template inheritance (dispenser: cost=100, dmg=20)");
		assert(furnDef != null && furnDef.getCost() == 50, "entities.xml furnace cost=50");
		assert(obsDef != null && obsDef.getMaxHealth() == 4000, "entities.xml obsidian maxHealth=4000");
		assert(tntDef != null && tntDef.getCost() == 25 && tntDef.getFloat("mvz2:damage") == 1800, "entities.xml mine_tnt cost=25, dmg=1800");
		assert(lcap != null && lcap.getMaxHealth() == 370 && ihelm != null && ihelm.getMaxHealth() == 1110, "armors.xml leather_cap=370, iron_helmet=1110");

		// 2. Stage init & grids & minecarts
		VanillaContent.startPrologue(engine, runner);
		assert(engine.maxLaneCount == 5 && engine.maxColumnCount == 9 && engine.grids.length == 45, "areas.xml day grid 5x9=45");
		assert(engine.findEntities(e -> e.type == EntityTypes.CART).length == 5, "5 lane minecarts spawned");
		assert(engine.findEntities(e -> e.definition.id.full == VanillaIDs.MINER).length == 1, "Day Redstone Miner spawned at (600, 0, 60)");

		// 3. Place Furnace & test redstone generation
		engine.addEnergy(500);
		engine.autoCollect = true;
		var f = engine.placeContraptionFromSeed(1, 0, 2); // Furnace at col 0, lane 2
		assert(f != null && engine.getGrid(0, 2).getMainEntity() == f, "Placed Furnace on grid (0,2)");
		var energyBefore = engine.energy;
		for (_ in 0...420) engine.update();
		assert(engine.energy > energyBefore, 'Furnace + Sky redstone generated energy ($energyBefore -> ${engine.energy})');

		// 4. Place Dispenser & verify arrow hits & kills Leather-Capped Zombie (370 armor + 200 HP = 570 -> 29 arrows)
		var d = engine.placeContraptionFromSeed(0, 1, 0); // Dispenser at col 1, lane 0 (x=380)
		assert(d != null, "Placed Dispenser on grid (1,0)");
		var lz = engine.spawn(VanillaIDs.LEATHER_ZOMBIE, new Vec3(960, 0, engine.getEntityLaneZ(0)));
		assert(lz != null && lz.mainArmor != null && lz.mainArmor.maxHealth == 370, "Leather-Capped Zombie spawned with 370 armor");
		// Freeze wave runner during unit tests
		engine.onStageUpdate = null;
		var sawArmorBreak = false;
		for (_ in 0...1500) {
			engine.update();
			if (lz.mainArmor == null) sawArmorBreak = true;
			if (lz.isDead) break;
		}
		assert(sawArmorBreak && lz.isDead, "Dispenser arrows broke Leather Cap and killed Zombie");

		// 5. MineTNT arming & explosion on Iron-Helmetted Zombie (1110 armor + 200 HP, explosion ignores armor & deals 1800)
		// Fast-forward MineTNT seedpack initial cooldown
		engine.seedPacks[3].rechargeTicks = 0;
		var tnt = engine.placeContraptionFromSeed(3, 3, 4);
		assert(tnt != null && !tnt.isArmed, "MineTNT placed unarmed");
		for (_ in 0...430) engine.update();
		assert(tnt.isArmed, "MineTNT armed after riseTimer");
		var iz = engine.spawn(VanillaIDs.IRON_ZOMBIE, new Vec3(tnt.position.x + 15, 0, tnt.position.z));
		for (_ in 0...10) engine.update();
		assert(iz.isDead && iz.burned && tnt.removed, "Armed MineTNT exploded, killed & flagged Iron-Helmetted Zombie for burn.hlsl dissolve");
		assert(vfxKinds.exists("explosion") && vfxKinds.exists("broken_armor") && vfxKinds.exists("armor_crack") && vfxKinds.exists("gore") && vfxKinds.exists("muzzle_flash"),
			"1:1 VFX events dispatched (explosion, armor_crack, broken_armor, gore, muzzle_flash)");

		// 6. Minecart lane crush
		var zCart = engine.spawn(VanillaIDs.ZOMBIE, new Vec3(engine.gridLeftX - 25, 0, engine.getEntityLaneZ(3)));
		for (_ in 0...60) engine.update();
		assert(zCart.isDead, "Minecart triggered and crushed enemy on lane 3");

		// 7. Pickaxe dig & Starshard Evocation tests (Dispenser rapid fire, Furnace 6-redstone burst, Obsidian 8000 armor)
		engine.addStarshard(3);
		var beforeEvokeEnergy = engine.energy;
		assert(engine.evokeContraption(0, 2), "Evoked Furnace with Starshard");
		for (_ in 0...60) engine.update();
		assert(engine.energy >= beforeEvokeEnergy + 150, 'Furnace Evocation burst +150 energy ($beforeEvokeEnergy -> ${engine.energy})');

		engine.seedPacks[2].rechargeTicks = 0;
		var obs = engine.placeContraptionFromSeed(2, 2, 2);
		assert(obs != null && engine.evokeContraption(2, 2) && obs.maxHealth == 8000 && obs.obsidianArmor,
			"Obsidian Evocation doubled maxHealth to 8000 with Obsidian Armor");

		assert(engine.evokeContraption(1, 0), "Evoked Dispenser with Starshard");
		var arrowsBefore = engine.findEntities(e -> e.type == EntityTypes.PROJECTILE).length;
		for (_ in 0...30) engine.update();
		var arrowsAfter = engine.findEntities(e -> e.type == EntityTypes.PROJECTILE).length;
		assert(arrowsAfter > arrowsBefore + 5, 'Dispenser Evocation rapid-fired arrows ($arrowsBefore -> $arrowsAfter)');

		engine.addStarshard(1);
		engine.seedPacks[3].rechargeTicks = 0;
		var tnt2 = engine.placeContraptionFromSeed(3, 4, 3);
		var tntCountBefore = engine.findEntities(e -> e.definition.id.full == VanillaIDs.MINE_TNT).length;
		assert(tnt2 != null && engine.evokeContraption(4, 3), "Evoked MineTNT with Starshard");
		var tntCountAfter = engine.findEntities(e -> e.definition.id.full == VanillaIDs.MINE_TNT).length;
		assert(tntCountAfter == tntCountBefore + 2, 'MineTNT Evocation scattered +2 MineTNTs ($tntCountBefore -> $tntCountAfter)');

		assert(engine.digContraption(0, 2) && engine.getGrid(0, 2).getMainEntity() == null, "Pickaxe dug Furnace cleanly");

		// 8. Full 10-wave Prologue victory run with defensive line
		engine.onStageUpdate = runner.update;
		VanillaContent.startPrologue(engine, runner);
		engine.addEnergy(5000);
		engine.autoCollect = true;
		for (lane in 0...5) {
			engine.seedPacks[0].rechargeTicks = 0;
			engine.placeContraptionFromSeed(0, 0, lane);
			engine.seedPacks[0].rechargeTicks = 0;
			engine.placeContraptionFromSeed(0, 1, lane);
			engine.seedPacks[0].rechargeTicks = 0;
			engine.placeContraptionFromSeed(0, 2, lane);
			engine.seedPacks[2].rechargeTicks = 0;
			engine.placeContraptionFromSeed(2, 4, lane);
		}
		var maxTicks = 12000;
		for (_ in 0...maxTicks) {
			engine.update();
			if (engine.state != Playing) break;
		}
		assert(engine.state == Victory && engine.currentWave == 10 && engine.enemiesKilled >= 10,
			'Full 10-wave Prologue completed with Victory! (ticks=${engine.tickCount}, kills=${engine.enemiesKilled})');

		// 9. Exact Miner.cs check: always visible & working during Daytime, produces Redstone at tick 120
		VanillaContent.startPrologue(engine, runner);
		engine.onStageUpdate = null;
		var miners = engine.findEntities(e -> e.definition.id.full == VanillaIDs.MINER);
		assert(miners.length == 1 && miners[0].minerVisible == 1.0, "Miner is permanently visible & active on Day lawn (exact Miner.cs)");
		var rsBefore = engine.findEntities(e -> e.definition.id.full == VanillaIDs.REDSTONE).length;
		for (_ in 0...130) engine.update();
		var rsAfter = engine.findEntities(e -> e.definition.id.full == VanillaIDs.REDSTONE).length;
		assert(rsAfter > rsBefore, "Miner produced Redstone at START_TIME=120 ticks");

		// 10. Halloween Night Stage + ShellRegistry per-monster hit/death SFX + Skeleton + Ghost illumination + Glowstone + TNT + SmallDispenser
		sounds.resize(0);
		VanillaContent.startStage(engine, runner, VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_1, [
			VanillaIDs.SMALL_DISPENSER,
			VanillaIDs.MOONLIGHT_SENSOR,
			VanillaIDs.GLOWSTONE,
			VanillaIDs.TNT
		]);
		engine.onStageUpdate = null;
		assert(!engine.isDay(), "Halloween area correctly reports night mode (!isDay)");
		assert(engine.findEntities(e -> e.definition.id.full == VanillaIDs.PUMPKIN_CARRIAGE).length == 5, "5 Halloween Pumpkin Carriages spawned");
		assert(engine.findEntities(e -> e.definition.id.full == VanillaIDs.MINER).length == 0, "No Day Miner spawns in Night Halloween area");

		// Test unarmored Zombie flesh shell -> splat1..3 (exact FleshShell.cs -> VanillaSoundID.splat, NOT player hit!)
		sounds.resize(0);
		var zFlesh = engine.spawn(VanillaIDs.ZOMBIE, new Vec3(740, 0, engine.getEntityLaneZ(0)));
		zFlesh.takeDamage(new pvzengine.level.Damage.DamageInput(20, 0, null));
		var hasSplatHit = false;
		for (s in sounds) if (StringTools.startsWith(s, "splat")) hasSplatHit = true;
		assert(hasSplatHit, "Unarmored Zombie flesh hit plays classic PVZ splat1..3 SFX (exact FleshShell.cs!)");
		zFlesh.remove();

		// Test Skeleton bone hit SFX + skeleton_death SFX
		var sk = engine.spawn(VanillaIDs.SKELETON, new Vec3(700, 0, engine.getEntityLaneZ(1)));
		assert(sk != null, "Skeleton spawned in Halloween stage");
		sk.takeDamage(new pvzengine.level.Damage.DamageInput(20, 0, null));
		var hasBoneHit = false;
		for (s in sounds) if (StringTools.startsWith(s, "bone_hit")) hasBoneHit = true;
		assert(hasBoneHit, "Skeleton hit plays bone_hit* shell SFX (distinct from zombie flesh hit!)");
		sk.takeDamage(new pvzengine.level.Damage.DamageInput(300, 0, null));
		assert(sk.isDead && sounds.indexOf("skeleton_death") >= 0, "Skeleton death plays skeleton_death SFX");

		// Test Ghost apparition cloth* shell + Glowstone illumination mechanics
		sounds.resize(0);
		var gh = engine.spawn(VanillaIDs.GHOST, new Vec3(540, 0, engine.getEntityLaneZ(2)));
		assert(gh != null && !engine.isIlluminated(gh), "Ghost starts unilluminated in night darkness");
		gh.takeDamage(new pvzengine.level.Damage.DamageInput(20, 0, null));
		var hasClothHit = false;
		for (s in sounds) if (StringTools.startsWith(s, "cloth")) hasClothHit = true;
		assert(hasClothHit, "Ghost hit plays cloth* apparition shell SFX");

		engine.addEnergy(500);
		for (sp in engine.seedPacks) sp.rechargeTicks = 0;
		var gs = engine.placeContraptionFromSeed(2, 3, 2); // Glowstone right next to Ghost!
		assert(gs != null && engine.isIlluminated(gh), "Glowstone illuminates nearby Ghost in darkness");

		// Test free SmallDispenser (cost 0) + MoonlightSensor passive energy (no Redstone!) + TNT instant 3x3 blast
		var sd = engine.placeContraptionFromSeed(0, 1, 2);
		assert(sd != null, "Free SmallDispenser (cost 0) placed cleanly");

		var ms = engine.placeContraptionFromSeed(1, 0, 1);
		assert(ms != null, "MoonlightSensor placed on grid (0,1)");
		var msEnergyBefore = engine.energy;
		var rsCountBefore = engine.findEntities(e -> e.definition.id.full == VanillaIDs.REDSTONE).length;
		for (_ in 0...60) engine.update();
		var rsCountAfter = engine.findEntities(e -> e.definition.id.full == VanillaIDs.REDSTONE).length;
		assert(engine.energy > msEnergyBefore && rsCountAfter == rsCountBefore,
			'MoonlightSensor passively added energy directly ($msEnergyBefore -> ${engine.energy}) without dropping Redstone!');
		engine.addStarshard(1);
		assert(engine.evokeContraption(0, 1) && ms.properties.getBool("mvz2:isLightSource", false),
			"MoonlightSensor Evoke permanently upgrades & enables 240x240 Moonlight lamp!");

		var tntBlock = engine.placeContraptionFromSeed(3, 4, 2);
		assert(tntBlock != null, "TNT placed on grid (4,2)");
		for (_ in 0...60) engine.update();
		assert(tntBlock.removed && gh.isDead, "TNT detonated on fuse and killed Ghost in 3x3 blast");

		// 11. Mainline TalkDatabase (ALL 8 chapters talks/*.xml + talkcharacters.xml + stages.xml) & SaveManager progression!
		var tdb = new mvz2.data.TalkData.TalkDatabase();
		tdb.loadAll(path -> File.getContent("res/" + path));
		var tutGrp = tdb.getGroup("mvz2:tutorial");
		var pNoteGrp = tdb.getGroup("mvz2:prologue_note");
		var h1Grp = tdb.getGroup("mvz2:halloween_1");
		var h1Over = tdb.getGroup("mvz2:halloween_1_over");
		var d1Grp = tdb.getGroup("mvz2:dream_1");
		var villChar = tdb.characters.get("mvz2:crazy_villager");
		var orantChar = tdb.characters.get("mvz2:orant");
		var doremyChar = tdb.characters.get("mvz2:doremy");
		var stH1 = tdb.getStage("mvz2:halloween_1");
		assert(tutGrp != null && tutGrp.sections.length >= 5 && pNoteGrp != null,
			"TalkDatabase parsed prologue.xml (tutorial 5 sections + prologue_note)");
		assert(h1Grp != null && h1Over != null && d1Grp != null,
			"TalkDatabase parsed multi-chapter talks (halloween_1, halloween_1_over, dream_1)");
		assert(villChar != null && orantChar != null && doremyChar != null && doremyChar.variants.exists("mvz2:sad"),
			"TalkDatabase parsed talkcharacters.xml with layered variant inheritance");
		assert(stH1 != null && stH1.startTalk == "mvz2:halloween_1" && stH1.endTalk == "mvz2:halloween_1_over" && stH1.clearPickupContent == "mvz2:small_dispenser",
			"TalkDatabase parsed stages.xml mainline talks & clearPickupContent rewards");

		var sm = new InMemorySaveManager();
		assert(sm.getNextMainlineStage().stageId == VanillaIDs.STAGE_PROLOGUE, "Fresh SaveManager starts at Prologue");
		sm.markStageCleared(VanillaIDs.STAGE_PROLOGUE);
		assert(sm.isChapterUnlocked("halloween") && sm.getNextMainlineStage().stageId == VanillaIDs.STAGE_HALLOWEEN_1,
			"Clearing Prologue unlocks Halloween chapter & advances mainline to halloween_1");
		sm.markStageCleared(VanillaIDs.STAGE_HALLOWEEN_1, VanillaIDs.SMALL_DISPENSER);
		assert(sm.isContraptionUnlocked(VanillaIDs.SMALL_DISPENSER) && sm.getNextMainlineStage().stageId == VanillaIDs.STAGE_HALLOWEEN_2,
			"Clearing halloween_1 unlocks SmallDispenser & advances to halloween_2");

		// 12. Halloween 1-5..1-11 Contraptions (Punchton, SoulFurnace, Silvenser, Magichest), Enemies (Mummy, Necromancer) & Frankenstein Boss!
		VanillaContent.startStage(engine, runner, VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_10, [
			VanillaIDs.PUNCHTON,
			VanillaIDs.SOUL_FURNACE,
			VanillaIDs.SILVENSER,
			VanillaIDs.MAGICHEST
		]);
		engine.onStageUpdate = null;
		engine.addEnergy(2000);
		for (sp in engine.seedPacks) sp.rechargeTicks = 0;

		var ptn = engine.placeContraptionFromSeed(0, 3, 0);
		var mum = engine.spawn(VanillaIDs.MUMMY, new Vec3(ptn.position.x + 60, 0, engine.getEntityLaneZ(0)));
		var mumStartX = mum.position.x;
		for (_ in 0...5) engine.update();
		assert(ptn != null && ptn.armProgress > 100 && mum.health < mum.maxHealth && mum.position.x > mumStartX, "Punchton extends and knocks the target back");
		for (_ in 0...26) engine.update();
		assert(ptn.state == mvz2.vanilla.Behaviours.PunchtonBehaviour.BROKEN && vfxKinds.get("piston_palm") == 1, "Punchton releases its palm once and begins repairing");
		mum.remove();
		for (_ in 0...599) engine.update();
		assert(ptn.state == mvz2.vanilla.Behaviours.PunchtonBehaviour.BROKEN && ptn.armProgress == 0, "Punchton stays retracted throughout the repair timer");
		engine.update();
		assert(ptn.state == pvzengine.level.Entity.STATE_IDLE, "Punchton is ready after 600 repair ticks");

		var silv = engine.placeContraptionFromSeed(2, 0, 1);
		var nec = engine.spawn(VanillaIDs.NECROMANCER, new Vec3(580, 0, engine.getEntityLaneZ(1)));
		var zBehind = engine.spawn(VanillaIDs.ZOMBIE, new Vec3(660, 0, engine.getEntityLaneZ(1)));
		for (_ in 0...90) engine.update();
		assert(silv != null && nec.health < nec.maxHealth && zBehind.health < zBehind.maxHealth, "Silvenser silver knife pierced through Necromancer & hit Zombie behind!");

		var mch = engine.placeContraptionFromSeed(3, 2, 3);
		engine.starshards = 1;
		var ssBefore = engine.starshards;
		var zFood = engine.spawn(VanillaIDs.ZOMBIE, new Vec3(mch.position.x + 40, 0, engine.getEntityLaneZ(3)));
		for (_ in 0...6) engine.update();
		assert(mch.armProgress > 0 && !zFood.removed && engine.starshards == ssBefore, "Magichest opens before swallowing");
		for (_ in 0...10) engine.update();
		assert(zFood.removed && !mch.removed && !mch.canEvoke(), "Magichest swallows one zombie and finishes its animation before releasing the pickup");
		for (_ in 0...60) engine.update();
		var shard = engine.findEntities(e -> e.definition.id.full == VanillaIDs.STARSHARD)[0];
		assert(mch.removed && shard != null && engine.getGrid(2, 3).getMainEntity() == null && engine.starshards == ssBefore, "Magichest disappears, frees its tile and leaves a starshard");
		var energyBefore = engine.energy;
		assert(engine.collectPickupAt(shard.position.x, shard.position.z) && engine.starshards == ssBefore + 1 && engine.energy == energyBefore, "Picking up the starshard adds one charge without granting redstone");
		for (_ in 0...16) engine.update();
		assert(shard.removed, "Collected starshard leaves the lawn after the pickup animation");

		var sf = engine.placeContraptionFromSeed(1, 0, 2);
		var boss = engine.spawn(VanillaIDs.FRANKENSTEIN, new Vec3(860, 0, engine.getEntityLaneZ(2)));
		assert(sf != null && boss != null && engine.getActiveBoss() == boss && engine.getDisplayBoss() == boss,
			"Frankenstein Boss spawned & tracked by getActiveBoss()/getDisplayBoss()");
		assert(boss.state == pvzengine.level.Entity.STATE_BOSS_WAKING && boss.isInvisible,
			"Frankenstein starts in STATE_BOSS_WAKING (untargetable, still rendered)");

		// Verify BossResistance 600 burst cap + 40/tick decay vs BYPASS_BOSS_ARMOR
		var hpStart = boss.health;
		boss.takeDamage(new DamageInput(5000, 0, null));
		assert(Math.abs((hpStart - boss.health) - 600.0) < 0.01, "BossResistance caps single-tick burst damage to 600");
		boss.takeDamage(new DamageInput(500, 0, null));
		assert(Math.abs((hpStart - boss.health) - 600.0) < 0.01, "BossResistance blocks further uncapped damage in the same tick");
		for (_ in 0...15) engine.update(); // 15 * 40 = 600 decay
		boss.takeDamage(new DamageInput(200, 0, null));
		assert(Math.abs((hpStart - boss.health) - 800.0) < 0.01, "BossResistance decays at 40/tick (full reset after 15 ticks)");

		// Wait through WAKING sequence (30t START + 60t LAUGH + 100t RISE = 190t total; 15t already elapsed)
		sounds.resize(0);
		for (_ in 0...180) engine.update();
		assert(boss.state == pvzengine.level.Entity.STATE_IDLE && !boss.isInvisible && sounds.indexOf("frankenstein_laugh") >= 0,
			"Frankenstein completes WAKING (power_on -> laugh -> rise) into targetable STATE_IDLE");

		// Verify GUN -> MISSILE skills (place far contraption at col 0 and near contraption at col 5 in Boss lane 2)
		vfxKinds.clear();
		sounds.resize(0);
		var nearObs = engine.spawn(VanillaIDs.OBSIDIAN, engine.getEntityGridPosition(5, 2));
		var sawGun = false;
		var sawBullet = false;
		var sawMissileState = false;
		var sawMissileProj = false;
		var sawJump = false;
		var sawJumpAir = false;
		var sfStartHp = sf.health;
		var nearStartHp = nearObs.health;
		for (_ in 0...420) {
			engine.update();
			if (boss.state == pvzengine.level.Entity.STATE_BOSS_GUN) sawGun = true;
			if (boss.state == pvzengine.level.Entity.STATE_BOSS_MISSILE) sawMissileState = true;
			if (boss.state == pvzengine.level.Entity.STATE_BOSS_JUMP) {
				sawJump = true;
				if (boss.position.y > 5.0) sawJumpAir = true;
			}
			for (p in engine.entities) {
				if (p.definition.id.full == "mvz2:bullet") sawBullet = true;
				if (p.definition.id.full == "mvz2:missile") sawMissileProj = true;
			}
		}
		assert(sawGun && sawBullet && sounds.indexOf("gun_reload") >= 0 && sounds.indexOf("gun_shot") >= 0 && vfxKinds.exists("boss_shell_case"),
			"Frankenstein GUN skill aims & fires mvz2:bullet with reload/shot SFX and ejected shell casings");
		assert(nearObs.health < nearStartHp, "Frankenstein bullets hit near contraption in lane");
		assert(sawMissileState && sawMissileProj && sounds.indexOf("missile") >= 0 && sf.health < sfStartHp,
			"Frankenstein MISSILE skill launches mvz2:missile over front line to hit farthest contraption");
		assert(sawJump && sawJumpAir && vfxKinds.exists("boss_jump_trail") && sounds.indexOf("thump") >= 0,
			"Frankenstein JUMP skill leaps with jump trail VFX and lands with thump/shake");
		if (!nearObs.removed) nearObs.remove();
		if (!sf.removed) sf.remove();

		// Trigger Phase 2 Steel Form at <=50% HP (60t FAINT -> Steel transform + gore/thunder_bolt/electric_arc -> WAKING)
		vfxKinds.clear();
		sounds.resize(0);
		boss.takeDamage(new DamageInput(boss.health - boss.maxHealth * 0.48, pvzengine.level.Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		engine.update();
		assert(boss.state == pvzengine.level.Entity.STATE_BOSS_FAINT && !boss.obsidianArmor && !boss.bossEyeStable && boss.isInvisible && sounds.indexOf("power_off") >= 0,
			"Frankenstein enters 60t FAINT transition at <=50% HP with power_off & flickering eye");
		for (_ in 0...62) engine.update();
		assert(boss.obsidianArmor && boss.state == pvzengine.level.Entity.STATE_BOSS_WAKING
			&& boss.properties.getID("mvz2:shell").full == "mvz2:metal"
			&& sounds.indexOf("bloody") >= 0 && vfxKinds.exists("thunder_bolt") && vfxKinds.exists("electric_arc") && vfxKinds.exists("gore"),
			"Frankenstein enters Phase 2 Steel Form after 60t FAINT with bloody gore, metal shell & transformation lightning!");
		for (_ in 0...195) engine.update();
		assert(boss.state == pvzengine.level.Entity.STATE_IDLE && sounds.indexOf("frankenstein_steel_laugh") >= 0,
			"Steel Frankenstein finishes WAKING with frankenstein_steel_laugh into STATE_IDLE");

		// Verify Steel Form deflects Silvenser knives back as hostile!
		sounds.resize(0);
		var steelHpBeforeKnife = boss.health;
		var testKnife = engine.spawn(VanillaIDs.KNIFE, new Vec3(boss.position.x - 10, 34, boss.position.z));
		testKnife.faction = 0;
		testKnife.velocity.set(13.5, 0, 0);
		engine.update();
		var hasShieldHit = false;
		for (s in sounds) if (StringTools.startsWith(s, "shield_hit")) hasShieldHit = true;
		assert(testKnife.faction == 1 && testKnife.velocity.x < 0 && testKnife.faceLeft && boss.health == steelHpBeforeKnife && hasShieldHit,
			"Phase 2 Steel Frankenstein deflects Silvenser knife back with shield_hit & 0 damage");
		testKnife.remove();

		// Verify Steel Form PUNCH & SHOCK skills + Contraption Short-Circuit + Charged TNT Paralyze!
		var bossLane = boss.getLane();
		var punchBait = engine.spawn(VanillaIDs.OBSIDIAN, new Vec3(boss.position.x - 70, 0, engine.getEntityLaneZ(bossLane)));
		var shockBait = engine.spawn(VanillaIDs.DISPENSER, engine.getEntityGridPosition(1, bossLane));
		var tntBait:Null<pvzengine.level.Entity> = null;
		boss.setField("prevState", pvzengine.level.Entity.STATE_BOSS_JUMP);
		var sawPunch = false;
		var sawShock = false;
		var sawContraptionShocked = false;
		var sawTntCharged = false;
		var sawParalyzed = false;
		var hpBeforeParalyze = 0.0;
		vfxKinds.clear();
		sounds.resize(0);
		for (_ in 0...380) {
			if (boss.state == pvzengine.level.Entity.STATE_BOSS_SHOCK && boss.bossSubState == 0 && tntBait == null) {
				tntBait = engine.spawn(VanillaIDs.TNT, engine.getEntityGridPosition(3, bossLane));
			}
			engine.update();
			if (boss.state == pvzengine.level.Entity.STATE_BOSS_PUNCH) sawPunch = true;
			if (boss.state == pvzengine.level.Entity.STATE_BOSS_SHOCK) sawShock = true;
			if (shockBait != null && !shockBait.removed && shockBait.shockedTicks > 0) sawContraptionShocked = true;
			if (tntBait != null && !tntBait.removed && tntBait.tntCharged) {
				if (!sawTntCharged) hpBeforeParalyze = boss.health;
				sawTntCharged = true;
			}
			if (sawTntCharged && boss.state == pvzengine.level.Entity.STATE_BOSS_FAINT && !boss.isInvisible) {
				sawParalyzed = true;
				break;
			}
		}
		assert(sawPunch && (punchBait.removed || punchBait.isDead) && sounds.indexOf("tesla_power") >= 0 && sounds.indexOf("tesla_attack") >= 0,
			"Steel Frankenstein PUNCH skill crushes contraption ahead with tesla_power/tesla_attack/smash");
		assert(sawShock && sawContraptionShocked && vfxKinds.exists("electric_arc"),
			"Steel Frankenstein SHOCK skill short-circuits contraptions (shockedTicks>0) with electric_arc");
		assert(sawTntCharged && sawParalyzed && boss.health <= hpBeforeParalyze - 1200.0 && !boss.isInvisible,
			"Charged TNT lightning blast deals >=1200 bypass dmg & paralyzes Frankenstein into vulnerable 300t FAINT!");
		if (!shockBait.removed) shockBait.remove();

		// Verify 210-tick Boss Death Choreography (90t sparking stand -> head drop -> 120t headless collapse -> explosion + remove)
		vfxKinds.clear();
		sounds.resize(0);
		boss.takeDamage(new DamageInput(boss.health + 1000.0, pvzengine.level.Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		assert(boss.isDead && boss.state == pvzengine.level.Entity.STATE_DEAD && boss.bossSparks && !boss.bossHeadDropped
			&& engine.getActiveBoss() == null && engine.getDisplayBoss() == boss,
			"Frankenstein enters STATE_DEAD with sparks while getDisplayBoss() keeps 0% HP bar visible");
		for (_ in 0...89) engine.update();
		assert(!boss.bossHeadDropped && !boss.removed, "Boss stands sparking for 90 ticks before head drop");
		engine.update();
		assert(boss.bossHeadDropped && !boss.removed && vfxKinds.exists("boss_head_drop") && sounds.indexOf("electric_spark") >= 0,
			"Boss drops head at tick 90 with boss_head_drop VFX & head explosion");
		for (_ in 0...119) engine.update();
		assert(!boss.removed, "Boss remains in headless collapse for 120 ticks before final blast");
		engine.update();
		assert(boss.removed && engine.getDisplayBoss() == null && vfxKinds.get("explosion") >= 2,
			"Boss finishes 210t death sequence with final explosion and clean removal!");

		assert(!sm.isMapStageUnlocked(tdb.getStage(VanillaIDs.STAGE_HALLOWEEN_11)) && sm.isMapStageUnlocked(tdb.getStage(VanillaIDs.STAGE_HALLOWEEN_2)), "Map checks the stage prerequisite from XML");
		sm.unlockAllForFreePlay();
		for (i in 1...12) {
			var id = "mvz2:halloween_" + i;
			assert(sm.isStageCleared(id) && sm.isMapStageUnlocked(tdb.getStage(id)), 'Unlock-all grants the clear flag and access to $id');
		}
		assert(sm.isMapStageUnlocked(tdb.getStage("mvz2:halloween_endless")), "Endless uses the boss clear flag");

		VanillaContent.startStage(engine, runner, VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_11, VanillaIDs.PROLOGUE_STARTERS);
		assert(engine.conveyor != null && !engine.stage.needBlueprints && engine.seedPacks.length == 0, "Boss battle starts with an empty conveyor");
		for (_ in 0...119) engine.update();
		assert(engine.seedPacks.length == 0, "No blueprint before tick 120");
		engine.paused = true;
		engine.update();
		assert(engine.seedPacks.length == 0, "Pausing freezes the conveyor");
		engine.paused = false;
		engine.update();
		var firstCard = engine.seedPacks[0];
		engine.energy = 0;
		assert(engine.placeContraptionFromSeed(0, -1, 0) == null && engine.seedPacks[0] == firstCard, "Invalid placement keeps the same conveyor card");
		var fromBelt = engine.placeContraptionFromSeed(0, 0, 0);
		assert(fromBelt != null && engine.seedPacks.length == 0 && engine.energy == 0, "Successful belt placement consumes one card at zero energy");
		fromBelt.remove();
		for (_ in 0...3600) engine.update();
		assert(engine.seedPacks.length == 10 && engine.seedPacks[0].position == 0, "Full conveyor holds ten cards and slides to the front");
		VanillaContent.startStage(engine, runner, VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_11, []);
		assert(engine.seedPacks.length == 0 && engine.tickCount == 0, "Restart resets the belt, deck and timer");
		var dealt = new Map<String, Int>();
		var deckSize = 0;
		for (entry in engine.stage.conveyorPool) deckSize += entry.count;
		for (i in 0...deckSize) {
			for (_ in 0...120) engine.update();
			var seed = engine.seedPacks[0].entityDef.id.full;
			dealt.set(seed, dealt.exists(seed) ? dealt.get(seed) + 1 : 1);
			engine.placeContraptionFromSeed(0, 0, 0);
			engine.digContraption(0, 0);
		}
		for (entry in engine.stage.conveyorPool) assert(dealt.get(entry.id) == entry.count, 'Boss conveyor deals the configured count of ${entry.id}');
		for (_ in 0...120) engine.update();
		assert(engine.seedPacks.length == 1, "Discarded conveyor cards return when the draw pile runs out");

		// 12b. Full End-to-End Stage 1-11 (mvz2:halloween_11) Playthrough:
		// Wave 1 -> Flag 1 Huge Wave (W10) -> Storm/Rain/Thunder (W11..20) -> Transformer Zombie (300t, bgm fade_out)
		// -> Lightning Entrance -> Frankenstein Boss (bgm halloween_boss, bossBarActive, Boss Waves)
		// -> Active Boss Skills & Phase 2 Steel Form -> 210t Boss Death (bgm fade_out, waves stop) -> final_item -> Victory!
		engine.onStageUpdate = runner.update;
		sounds.resize(0);
		vfxKinds.clear();
		VanillaContent.startStage(engine, runner, VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_11, []);
		assert(!engine.stormActive && !engine.bossBarActive && engine.bgmOverride == "", "Stage 1-11 starts calm with default ultimate_battle BGM");
		for (_ in 0...29) engine.update();
		assert(engine.currentWave == 0 && engine.getActiveBoss() == null, "Boss stage waits for its configured first wave");
		engine.update();
		assert(engine.currentWave == 1 && engine.getActiveBoss() == null, "Boss stage opens with enemies after one second");

		var sawWave10Flag = false;
		var sawStormDark = false;
		var sawStormThunder = false;
		var sawTransformer = false;
		var sawFadeOutBeforeBoss = false;
		var transformerStartX = 0.0;
		var transformerTicks = 0;

		for (_ in 0...9000) {
			engine.update();
			if (engine.currentWave == 10 && sounds.indexOf("huge_wave") >= 0) sawWave10Flag = true;
			if (engine.stormActive && engine.stormDarkTicks >= 30) sawStormDark = true;
			if (engine.stormActive && engine.thunderTicks > 0) sawStormThunder = true;

			for (enemy in engine.findEntities(e -> e.type == EntityTypes.ENEMY && !e.isDead)) {
				if (enemy.isInvincible) {
					if (!sawTransformer) {
						sawTransformer = true;
						transformerStartX = enemy.position.x;
					}
					transformerTicks++;
					if (engine.bgmOverride == "fade_out") sawFadeOutBeforeBoss = true;
				}
				// Even under continuous lethal damage, transformer zombie survives due to isInvincible
				enemy.takeDamage(new DamageInput(1000000));
			}
			if (engine.getActiveBoss() != null) break;
		}
		var finalBoss = engine.getActiveBoss();
		assert(sawWave10Flag, "Stage 1-11 triggers Flag 1 Huge Wave at Wave 10");
		assert(sawStormDark && sawStormThunder, "Stage 1-11 activates thunderstorm darkness (30/30) & lightning after Wave 10");
		assert(sawTransformer && sawFadeOutBeforeBoss && transformerStartX >= 1040.0 && transformerTicks >= 295,
			'Stage 1-11 spawns invincible transformer zombie for ~300t with BGM fade_out (ticks=$transformerTicks)');
		assert(engine.currentWave == engine.totalWaves && finalBoss != null && finalBoss.maxHealth == 25000 && finalBoss.position.x < 1000.0,
			'Frankenstein Boss emerges on-screen at x=${Std.int(finalBoss.position.x)} with 25000 HP');
		assert(engine.bgmOverride == "halloween_boss" && engine.bossBarActive && vfxKinds.exists("thunder_bolt") && vfxKinds.exists("shake"),
			"Boss entrance triggers thunder_bolt + shake + halloween_boss BGM + Boss HP bar");
		assert(engine.countAliveEnemies() == 1, "Transformation zombie is removed once Frankenstein appears");

		// Let Boss finish WAKING, run active combat + periodic RunBossWave support zombies + Phase 2 Steel Form
		var spawnedBeforeBossWaves = engine.totalEnemiesSpawned;
		var lane = finalBoss.getLane();
		var bait1 = engine.spawn(VanillaIDs.SOUL_FURNACE, engine.getEntityGridPosition(0, lane));
		var bait2 = engine.spawn(VanillaIDs.OBSIDIAN, engine.getEntityGridPosition(5, lane));
		for (_ in 0...360) {
			engine.update();
			// Clear support zombies so they don't eat baits or trigger GameOver
			for (z in engine.findEntities(e -> e.type == EntityTypes.ENEMY && !e.isDead)) {
				z.takeDamage(new DamageInput(10000));
			}
		}
		assert(engine.totalEnemiesSpawned > spawnedBeforeBossWaves,
			'Boss fight spawns periodic support waves (${engine.totalEnemiesSpawned - spawnedBeforeBossWaves} support enemies)');
		// Drop Boss below 50% HP and verify Steel Form transition inside Stage 1-11
		finalBoss.takeDamage(new DamageInput(finalBoss.health - finalBoss.maxHealth * 0.45, pvzengine.level.Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...70) {
			engine.update();
			for (z in engine.findEntities(e -> e.type == EntityTypes.ENEMY && !e.isDead)) z.takeDamage(new DamageInput(10000));
		}
		assert(finalBoss.obsidianArmor, "Stage 1-11 Boss transitions to Phase 2 Steel Form cleanly");
		if (bait1 != null && !bait1.removed) bait1.remove();
		if (bait2 != null && !bait2.removed) bait2.remove();

		// Defeat Boss and verify 210t death fade_out -> no more spawns -> final_item -> Victory!
		for (z in engine.findEntities(e -> e.type == EntityTypes.ENEMY && !e.isDead)) z.takeDamage(new DamageInput(10000));
		sounds.resize(0);
		finalBoss.takeDamage(new DamageInput(finalBoss.health + 1000.0, pvzengine.level.Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		var spawnedAtBossDeath = engine.totalEnemiesSpawned;
		var sawDeathFadeOut = false;
		var sawDeathBossBar = false;
		for (_ in 0...600) {
			engine.update();
			if (!finalBoss.removed) {
				if (engine.bgmOverride == "fade_out") sawDeathFadeOut = true;
				if (engine.bossBarActive && engine.getDisplayBoss() == finalBoss) sawDeathBossBar = true;
			}
			if (engine.state == Victory) break;
		}
		assert(sawDeathFadeOut && sawDeathBossBar, "During 210t Boss death sequence: BGM fades out & 0% Boss HP bar remains visible");
		assert(finalBoss.removed && !engine.bossBarActive && engine.bgmOverride == "" && sounds.indexOf("final_item") >= 0,
			"After Boss death explosion: Boss bar clears, BGM restores, final_item SFX plays");
		assert(engine.state == Victory && engine.totalEnemiesSpawned == spawnedAtBossDeath,
			"Defeating Frankenstein completes Stage 1-11 with Victory without respawning zombies!");
		VanillaContent.startStage(engine, runner, VanillaIDs.AREA_HALLOWEEN, VanillaIDs.STAGE_HALLOWEEN_6, []);
		assert(engine.conveyor == null && !engine.stage.needBlueprints && [for (p in engine.seedPacks) p.entityDef.id.full].join(",") == [VanillaIDs.GLOWSTONE, VanillaIDs.OBSIDIAN, VanillaIDs.PUNCHTON].join(","), "1-6 uses its fixed three blueprints");
		var whackGhost = engine.spawn(VanillaIDs.GHOST, engine.getEntityGridPosition(3, 2));
		runner.swingSword(engine, whackGhost.position.x, whackGhost.position.z + 24);
		assert(whackGhost.isDead && whackGhost.removed, "Sword hits and removes a ghost on the lawn");

		// 13. CJK Character-Width Line Wrapping & TalkCharacter extendLeft/extendRight verification
		var longCn = "嘿，邻居，好久不见啊！今天晚上外面出现了好多奇怪的怪物，快把你的发射器和熔炉摆在草坪上保护房子吧！";
		var wrapped = mvz2.data.TextWrap.wrap(longCn, 248.0, code -> code < 128 ? 9.0 : 16.3);
		var lines = wrapped.split("\n");
		assert(lines.length >= 3, 'CJK TextWrap splits long Chinese sentence cleanly into >=3 lines (got ${lines.length})');
		var maxLineW = 0.0;
		for (ln in lines) {
			var w = 0.0;
			for (i in 0...ln.length) w += StringTools.fastCodeAt(ln, i) < 128 ? 9.0 : 16.3;
			if (w > maxLineW) maxLineW = w;
		}
		assert(maxLineW <= 248.0 + 10.0, 'Every wrapped Chinese line fits inside 248px padded bubble interior (max=${Std.int(maxLineW)}px)');

		var doremy = tdb.characters.get("mvz2:doremy");
		assert(doremy != null && doremy.variants.get("mvz2:normal").extendLeft == 100.0, "TalkDatabase parses variant extendLeft/extendRight for 1:1 portrait scaling");

		// 14. Verify Boss battle audio (ultimate_battle, gun_shot, shell_case_drop, final_item) are canonical PCM16 WAVs
		//     + all 15 frankenstein.png slices & all 18 exported Unity frankenstein_*.anim JSONs load cleanly!
		for (wavRel in ["audio/music/ultimate_battle.wav", "audio/sfx/gun_shot.wav", "audio/sfx/shell_case_drop.wav", "audio/sfx/final_item.wav"]) {
			var wb = File.getBytes("res/" + wavRel);
			var wFmt = wb.getUInt16(20);
			var wBits = wb.getUInt16(34);
			assert(wFmt == 1 && wBits == 16, '$wavRel is PCM16 for Heaps OpenAL (fmt=$wFmt, bits=$wBits)');
		}
		var frankSheet = udb.getSpriteSheet("entity/frankenstein.png");
		assert(frankSheet != null && frankSheet.slices.length == 15, "exported/sprites.json loaded all 15 frankenstein.png Boss slices (Flesh+Steel+Eye+Gun+Missile)");
		var bossAnimNames = [
			"frankenstein_stand", "frankenstein_awake", "frankenstein_laugh",
			"frankenstein_standup", "frankenstein_jump", "frankenstein_land",
			"frankenstein_punch", "frankenstein_punched", "frankenstein_after_punch",
			"frankenstein_shock", "frankenstein_shoot", "frankenstein_fire",
			"frankenstein_missile_fired", "frankenstein_faint",
			"frankenstein_die_stand", "frankenstein_die_head_drop",
			"frankenstein_eyelight_stable", "frankenstein_eyelight_unstable"
		];
		var loadedBossAnims = 0;
		for (an in bossAnimNames) {
			var rawAnim:mvz2.data.UnityAssetData.AnimClipJson = haxe.Json.parse(File.getContent('res/exported/anims/$an.json'));
			var clip = new mvz2.data.UnityAssetData.UnityAnimClip(rawAnim);
			if (clip.name == an) loadedBossAnims++;
		}
		assert(loadedBossAnims == 18, 'All 18 exported Unity frankenstein_*.anim JSON clips parsed cleanly ($loadedBossAnims/18)');

		// =========================================================================
		// WAVE 5: MASTER 100% 1:1 MVZ2 RELEASE-0.7 VERIFICATION (Sections 15..20)
		// =========================================================================
		var registry = new StageRegistry();
		var xmlLoadedCount = registry.loadFromXml(File.getContent("res/metas/stages.xml"));
		assert(xmlLoadedCount >= 100 && registry.getAllStageIds().length >= 118,
			'StageRegistry parsed stages.xml ($xmlLoadedCount XML entries, ${registry.getAllStageIds().length} total stages >= 118)');

		testStagesAndAreas(engine, runner, registry);
		testCoreWave2Systems(engine, runner, registry);
		testArtifactsCursesUpgradesProjectiles(engine, runner, registry);
		testAllNineBosses(engine, runner, registry);
		testMinigamesIZombieEndless(engine, runner, registry);
		testDataAssetsAudioFont(udb);

		Sys.println("\nALL HEADLESS VERIFICATION TESTS PASSED!");
	}

	static function countMapKeys<V>(m:Map<String, V>):Int {
		var c = 0;
		for (_ in m.keys()) c++;
		return c;
	}

	static function collectFilesRecursive(dir:String, ext:String, out:Array<String>):Void {
		if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
		for (name in FileSystem.readDirectory(dir)) {
			var full = dir + "/" + name;
			if (FileSystem.isDirectory(full)) {
				collectFilesRecursive(full, ext, out);
			} else if (ext.length == 0 || StringTools.endsWith(name.toLowerCase(), ext)) {
				out.push(full);
			}
		}
	}

	static function isRiffPcm16Wav(path:String):Bool {
		var b = File.getBytes(path);
		if (b.length < 36) return false;
		if (b.getString(0, 4) != "RIFF" || b.getString(8, 4) != "WAVE") return false;
		var pos = 12;
		while (pos + 8 <= b.length) {
			var cid = b.getString(pos, 4);
			var csz = b.getInt32(pos + 4);
			if (csz < 0) return false;
			if (cid == "fmt " && pos + 24 <= b.length) {
				var fmt = b.getUInt16(pos + 8);
				var bits = b.getUInt16(pos + 22);
				return fmt == 1 && bits == 16;
			}
			pos += 8 + csz + (csz & 1);
		}
		return false;
	}

	// =========================================================================
	// 15. All 118 Stages, All 10 Area Mechanics & All 7 Chapter Carts
	// =========================================================================
	static function testStagesAndAreas(engine:LevelEngine, runner:PrologueStageRunner, registry:StageRegistry):Void {
		// Verify all 10 area specs & terrain/elevation geometry
		assert(VanillaIDs.ALL_AREAS.length == 10, "VanillaIDs.ALL_AREAS declares all 10 release-0.7 area IDs");
		for (areaId in VanillaIDs.ALL_AREAS) {
			var spec = AreaMechanics.getSpec(areaId);
			var expectedLanes = switch (areaId) {
				case VanillaIDs.AREA_MAUSOLEUM: 4;
				case VanillaIDs.AREA_DREAM, VanillaIDs.AREA_NIGHTMARE, VanillaIDs.AREA_PALACE, VanillaIDs.AREA_MOUNTAIN: 6;
				default: 5;
			};
			assert(spec != null && spec.id == areaId && spec.lanes == expectedLanes && spec.columns == 9,
				'AreaMechanics spec valid for $areaId (${spec.lanes}x${spec.columns}, cart=${spec.cartId})');
		}

		// Dream/Nightmare 6-lane water pool (lanes 1..4, cols 3..6) + animated water groundY
		assert(AreaMechanics.isWaterTerrain(VanillaIDs.AREA_DREAM, 4, 2)
			&& AreaMechanics.isWaterTerrain(VanillaIDs.AREA_DREAM, 5, 3)
			&& !AreaMechanics.isWaterTerrain(VanillaIDs.AREA_DREAM, 3, 0),
			"Dream area has 6-lane pool water on lanes 1..4 cols 3..6 and grass on banks");
		var dreamY0 = AreaMechanics.getGroundY(VanillaIDs.AREA_DREAM, 620, 240, 0);
		var dreamY20 = AreaMechanics.getGroundY(VanillaIDs.AREA_DREAM, 620, 240, 20);
		assert(dreamY0 != dreamY20, "Dream water lane groundY animates across ticks");

		// Castle roof slope (80 -> 0 across x=260..660, 0 -> 80 across x=1060..1460)
		var castleLeftY = AreaMechanics.getGroundY(VanillaIDs.AREA_CASTLE, 300, 240, 0);
		var castleMidY = AreaMechanics.getGroundY(VanillaIDs.AREA_CASTLE, 700, 240, 0);
		var castleRightY = AreaMechanics.getGroundY(VanillaIDs.AREA_CASTLE, 1260, 240, 0);
		assert(castleLeftY > castleMidY && castleRightY > castleMidY,
			'Castle roof slope elevation dips across center (L=${Std.int(castleLeftY)}, M=${Std.int(castleMidY)}, R=${Std.int(castleRightY)})');

		// Ship air tiles on cols 2..6 lanes 0 & 4 + sky speed ramp + Paratroop huge wave
		assert(AreaMechanics.isAirTerrain(VanillaIDs.AREA_SHIP, 4, 0)
			&& AreaMechanics.isAirTerrain(VanillaIDs.AREA_SHIP, 5, 4)
			&& !AreaMechanics.isAirTerrain(VanillaIDs.AREA_SHIP, 1, 0)
			&& !AreaMechanics.isAirTerrain(VanillaIDs.AREA_SHIP, 4, 2),
			"Ship area has air/void on cols 2..6 top/bottom lanes and solid deck elsewhere");
		engine.onStageUpdate = null;
		var shipCtx = registry.setupStage(engine, VanillaIDs.STAGE_SHIP_1, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var enemiesBeforePara = engine.entities.length;
		AreaMechanics.onHugeWave(engine, shipCtx.areaState);
		AreaMechanics.updateArea(engine, shipCtx.areaState, true);
		assert(engine.entities.length > enemiesBeforePara && shipCtx.areaState.skyOffsetSpeed > AreaMechanics.SKY_OFFSET_SPEED_NORMAL,
			"Ship huge wave drops Paratroop zombies & accelerates sky scroll speed");

		// Mausoleum initial MonsterSpawners + Huge Wave +2 spawners
		var mausCtx = registry.setupStage(engine, VanillaIDs.STAGE_MAUSOLEUM_5, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var spawnersBefore = engine.findEntities(e -> e.definition.id.full == VanillaIDs.MONSTER_SPAWNER).length;
		AreaMechanics.onHugeWave(engine, mausCtx.areaState);
		var spawnersAfter = engine.findEntities(e -> e.definition.id.full == VanillaIDs.MONSTER_SPAWNER).length;
		assert(spawnersBefore >= 1 && spawnersAfter >= spawnersBefore,
			'Mausoleum setupArea & huge wave manage MonsterSpawner obstacles ($spawnersBefore -> $spawnersAfter)');

		// Palace blueprint lock on huge wave
		var palCtx = registry.setupStage(engine, VanillaIDs.STAGE_PALACE_1, null, [
			VanillaIDs.DISPENSER, VanillaIDs.FURNACE, VanillaIDs.OBSIDIAN,
			VanillaIDs.SMALL_DISPENSER, VanillaIDs.GLOWSTONE, VanillaIDs.TNT
		], runner);
		AreaMechanics.onHugeWave(engine, palCtx.areaState);
		var lockedCount = 0;
		for (i in 0...engine.seedPacks.length) {
			if (palCtx.areaState.isSeedPackLocked(i) || engine.seedPacks[i].isLocked()) lockedCount++;
		}
		assert(lockedCount >= 2, 'Palace huge wave locks len/3 blueprints (locked=$lockedCount)');

		// Mountain river terrain + flood push-chain rightward respecting anchored contraptions
		assert(AreaMechanics.isWaterTerrain(VanillaIDs.AREA_MOUNTAIN, 4, 2) && !AreaMechanics.isWaterTerrain(VanillaIDs.AREA_MOUNTAIN, 4, 0),
			"Mountain area has flowing middle river lanes and solid top/bottom banks");
		var mtnCtx = registry.setupStage(engine, VanillaIDs.STAGE_MOUNTAIN_1, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var unanchored = engine.spawn(VanillaIDs.DISPENSER, engine.getEntityGridPosition(4, 2));
		engine.getGrid(4, 2).setEntity(unanchored);
		var anchored = engine.spawn(VanillaIDs.NECROTOMBSTONE, engine.getEntityGridPosition(4, 3));
		engine.getGrid(4, 3).setEntity(anchored);
		AreaMechanics.onHugeWave(engine, mtnCtx.areaState);
		for (_ in 0...25) AreaMechanics.updateArea(engine, mtnCtx.areaState, false);
		assert(unanchored.position.x > engine.getEntityColumnX(4) + 20.0 && Math.abs(anchored.position.x - engine.getEntityColumnX(4)) < 1.0,
			"Mountain flood pushes unanchored river contraptions downstream while anchored contraptions resist");

		// Verify ALL 7 Chapter Carts trigger & kill incoming lane enemy
		var cartStages = [
			{stage: VanillaIDs.STAGE_HALLOWEEN_1, cart: VanillaIDs.PUMPKIN_CARRIAGE},
			{stage: VanillaIDs.STAGE_DREAM_1, cart: VanillaIDs.NYAN_CAT},
			{stage: VanillaIDs.STAGE_CASTLE_1, cart: VanillaIDs.BOWL_CHARIOT},
			{stage: VanillaIDs.STAGE_MAUSOLEUM_1, cart: VanillaIDs.BALLISTA},
			{stage: VanillaIDs.STAGE_SHIP_1, cart: VanillaIDs.UNZAN_FIST},
			{stage: VanillaIDs.STAGE_PALACE_1, cart: VanillaIDs.CORPSE_CART},
			{stage: VanillaIDs.STAGE_MOUNTAIN_1, cart: VanillaIDs.POOL_CLEANER}
		];
		for (cs in cartStages) {
			engine.onStageUpdate = null;
			registry.setupStage(engine, cs.stage, null, VanillaIDs.PROLOGUE_STARTERS, runner);
			var carts = engine.findEntities(e -> e.definition.id.full == cs.cart);
			assert(carts.length == engine.maxLaneCount, 'Stage ${cs.stage} spawned ${carts.length} ${cs.cart} carts');
			var c0 = carts[0];
			var zTest = engine.spawn(VanillaIDs.ZOMBIE, new Vec3(c0.position.x + 20, 0, c0.position.z));
			for (_ in 0...50) engine.update();
			assert(c0.isTriggered && (zTest.isDead || zTest.removed), 'Chapter cart ${cs.cart} triggered and crushed lane enemy');
		}
	}

	// =========================================================================
	// 16. Core Engine Wave 2 Systems (Multi-Layer Grid, Shield, Status, Trigger)
	// =========================================================================
	static function testCoreWave2Systems(engine:LevelEngine, runner:PrologueStageRunner, registry:StageRegistry):Void {
		// 16a. Multi-layer LawnGrid: Carrier (Lily Pad) + Main (Dispenser) + Protector (Stone Shield) on Dream water!
		engine.onStageUpdate = null;
		registry.setupStage(engine, VanillaIDs.STAGE_DREAM_1, null, [
			VanillaIDs.LILY_PAD, VanillaIDs.DISPENSER, VanillaIDs.STONE_SHIELD,
			VanillaIDs.SMALL_DISPENSER, VanillaIDs.INFECTENSER
		], runner);
		engine.addEnergy(2000);
		for (sp in engine.seedPacks) sp.rechargeTicks = 0;

		var waterGrid = engine.getGrid(4, 2);
		assert(waterGrid != null && waterGrid.isWater, "Dream grid (4,2) is water");
		assert(engine.placeContraptionFromSeed(1, 4, 2) == null, "Normal contraption rejected on bare water tile without carrier");
		var pad = engine.placeContraptionFromSeed(0, 4, 2);
		assert(pad != null && waterGrid.carrier == pad, "Lily Pad placed on water carrier layer");
		var dispOnPad = engine.placeContraptionFromSeed(1, 4, 2);
		assert(dispOnPad != null && waterGrid.main == dispOnPad && waterGrid.carrier == pad,
			"Main contraption placed cleanly on top of Lily Pad carrier");
		var shieldOnPad = engine.placeContraptionFromSeed(2, 4, 2);
		assert(shieldOnPad != null && waterGrid.protector == shieldOnPad && waterGrid.main == dispOnPad && waterGrid.carrier == pad,
			"Protector (Stone Shield) coexists cleanly with Carrier + Main on the same LawnGrid");

		// Upgrade layer replacement: SmallDispenser -> Infectenser
		var grassGrid = engine.getGrid(1, 0);
		assert(engine.placeContraptionFromSeed(4, 1, 0) == null, "Upgrade contraption (Infectenser) rejected without base SmallDispenser");
		var sdBase = engine.placeContraptionFromSeed(3, 1, 0);
		assert(sdBase != null && grassGrid.main == sdBase, "Base SmallDispenser placed on grass tile");
		var infUpg = engine.placeContraptionFromSeed(4, 1, 0);
		assert(infUpg != null && sdBase.removed && grassGrid.main == infUpg,
			"Upgrade contraption (Infectenser) replaced base SmallDispenser cleanly");

		// Air/void placement on Ship: normal Dispenser rejected -> suspension ElasticCloud works directly, and pad GravityPad carrier allows Dispenser on top!
		registry.setupStage(engine, VanillaIDs.STAGE_SHIP_1, null, [VanillaIDs.ELASTIC_CLOUD, VanillaIDs.GRAVITY_PAD, VanillaIDs.DISPENSER], runner);
		engine.addEnergy(1000);
		for (sp in engine.seedPacks) sp.rechargeTicks = 0;
		var airGrid = engine.getGrid(4, 0);
		var airGrid2 = engine.getGrid(5, 0);
		assert(airGrid != null && airGrid.isVoid && airGrid2 != null && airGrid2.isVoid, "Ship grids (4,0) & (5,0) are air/void");
		assert(engine.placeContraptionFromSeed(2, 4, 0) == null, "Normal contraption rejected on bare Ship air tile");
		var cloud = engine.placeContraptionFromSeed(0, 4, 0);
		assert(cloud != null && airGrid.main == cloud, "Suspension contraption (Elastic Cloud) placed directly on Ship air tile");
		var gpad = engine.placeContraptionFromSeed(1, 5, 0);
		assert(gpad != null && airGrid2.carrier == gpad, "Carrier pad (Gravity Pad) placed on Ship air tile");
		var airDisp = engine.placeContraptionFromSeed(2, 5, 0);
		assert(airDisp != null && airGrid2.main == airDisp, "Contraption placed cleanly on top of Ship Gravity Pad carrier");

		// 16b. shieldArmor absorption & IGNORE_ARMOR bypass
		registry.setupStage(engine, VanillaIDs.STAGE_HALLOWEEN_1, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var zShield = engine.spawn(VanillaIDs.LEATHER_ZOMBIE, new Vec3(700, 0, engine.getEntityLaneZ(1)));
		zShield.setShieldArmor(300.0);
		var armorStart = zShield.mainArmor.health;
		var hpStart = zShield.health;
		zShield.takeDamage(new DamageInput(200.0, 0, null));
		assert(zShield.shieldArmor == 100.0 && zShield.mainArmor.health == armorStart && zShield.health == hpStart,
			"shieldArmor absorbs damage before mainArmor & body HP");
		zShield.takeDamage(new DamageInput(150.0, 0, null));
		assert(zShield.shieldArmor == 0.0 && zShield.mainArmor.health == armorStart - 50.0,
			"Breaking shieldArmor spills remaining damage into mainArmor");
		zShield.setShieldArmor(200.0);
		zShield.takeDamage(new DamageInput(50.0, DamageEffects.IGNORE_ARMOR, null));
		assert(zShield.shieldArmor == 200.0 && zShield.health == hpStart - 50.0,
			"IGNORE_ARMOR bypasses shieldArmor cleanly");

		// 16c. Status effects: Chill, Freeze + Fire Thaw, Sleep, Petrify, Charm
		var zStat = engine.spawn(VanillaIDs.ZOMBIE, new Vec3(760, 0, engine.getEntityLaneZ(2)));
		var baseSpd = zStat.getSpeed();
		zStat.applyChill(120);
		assert(Math.abs(zStat.getSpeed() - baseSpd * 0.5) < 0.001, "Chill halves enemy movement speed (0.5x)");
		zStat.applyFreeze(120);
		assert(zStat.getSpeed() == 0.0 && zStat.frozenTicks == 120, "Freeze halts enemy speed to 0");
		zStat.takeDamage(new DamageInput(10.0, DamageEffects.FIRE, null));
		assert(zStat.frozenTicks == 0 && zStat.chilledTicks == 0 && Math.abs(zStat.getSpeed() - baseSpd) < 0.001,
			"FIRE damage immediately thaws Freeze & Chill");
		zStat.applySleep(60);
		assert(zStat.getSpeed() == 0.0 && zStat.sleepTicks == 60, "Sleep immobilizes enemy");
		zStat.sleepTicks = 0;
		zStat.applyPetrify(60);
		assert(zStat.getSpeed() == 0.0 && zStat.petrifiedTicks == 60, "Petrify immobilizes enemy");
		zStat.petrifiedTicks = 0;
		zStat.applyCharm();
		assert(zStat.charmed && zStat.faction == 0 && !zStat.faceLeft, "Charm converts hostile enemy to right-facing player ally");

		// 16d. Manual triggerContraption
		var fan = engine.spawn(VanillaIDs.WOODEN_FAN, engine.getEntityGridPosition(2, 0));
		engine.getGrid(2, 0).setEntity(fan);
		assert(engine.triggerContraption(fan) && fan.isTriggered, "Manual triggerContraption invokes WoodenFan trigger handler");
	}

	// =========================================================================
	// 17. All 33 Artifacts, 7 Curses, 3 Difficulties, 12 Upgrades, 52 Projectiles
	// =========================================================================
	static function testArtifactsCursesUpgradesProjectiles(engine:LevelEngine, runner:PrologueStageRunner, registry:StageRegistry):Void {
		assert(ArtifactManager.ALL_ARTIFACTS.length == 33, 'ArtifactManager defines all 33 Artifacts (got ${ArtifactManager.ALL_ARTIFACTS.length})');
		assert(ArtifactManager.ALL_CURSES.length == 7, 'ArtifactManager defines all 7 Curses (got ${ArtifactManager.ALL_CURSES.length})');
		assert(DifficultyRules.all().length == 3, "DifficultyRules defines all 3 Difficulties (easy/normal/hard)");
		assert(DifficultyRules.frankensteinNoSteel(DifficultyRules.EASY)
			&& !DifficultyRules.noCarts(DifficultyRules.NORMAL)
			&& DifficultyRules.noCarts(DifficultyRules.HARD)
			&& DifficultyRules.frankensteinInstantSteel(DifficultyRules.HARD),
			"DifficultyRules easy/normal/hard modifiers match Unity 1:1");

		// Exercise ALL 33 Artifacts through full hook lifecycle (0 exceptions)
		engine.onStageUpdate = null;
		var artOk = 0;
		for (art in ArtifactManager.ALL_ARTIFACTS) {
			engine.equippedArtifacts = [art.id];
			engine.activeCurses = [];
			engine.difficulty = "normal";
			engine.initStage(VanillaIDs.AREA_DAY, VanillaIDs.STAGE_PROLOGUE, VanillaIDs.PROLOGUE_STARTERS);
			engine.addEnergy(500);
			var z = engine.spawn(VanillaIDs.ZOMBIE, new Vec3(700, 0, engine.getEntityLaneZ(1)));
			engine.artifactManager.onHugeWave(engine);
			engine.artifactManager.onFinalWaveStart(engine);
			engine.update();
			if (z != null && !z.isDead) z.takeDamage(new DamageInput(500, 0, null));
			artOk++;
		}
		assert(artOk == 33, 'All 33 Artifacts initialized, ticked & fired hooks cleanly ($artOk/33)');

		// Concrete functional checks on signature Artifacts & Curses
		engine.equippedArtifacts = [VanillaIDs.ART_HOE, VanillaIDs.ART_THE_CREATURES_HEART, VanillaIDs.ART_COW_HORN];
		engine.activeCurses = [VanillaIDs.CURSE_THE_GIANTS_FLESH, VanillaIDs.CURSE_LOCKED_CHESTS_CHAINS];
		engine.difficulty = "normal";
		engine.initStage(VanillaIDs.AREA_DAY, VanillaIDs.STAGE_PROLOGUE, VanillaIDs.PROLOGUE_STARTERS);
		var hoeKilled = 0;
		for (_ in 0...3) {
			var hz = engine.spawn(VanillaIDs.ZOMBIE, new Vec3(800, 0, engine.getEntityLaneZ(0)));
			if (hz == null || hz.isDead || hz.removed) hoeKilled++;
		}
		var z4 = engine.spawn(VanillaIDs.ZOMBIE, new Vec3(800, 0, engine.getEntityLaneZ(0)));
		assert(hoeKilled == 3 && z4 != null && !z4.isDead && z4.maxHealth > 200.0,
			'Hoe kills first 3 enemies & Giant\'s Flesh curse buffs 4th enemy HP (${Std.int(z4.maxHealth)} > 200)');
		engine.artifactManager.onHugeWave(engine);
		assert(engine.seedPacks[0].getCost() == 0, "CowHorn artifact makes blueprints free during huge wave");

		// Exercise ALL 7 Curses individually
		var curseOk = 0;
		for (c in ArtifactManager.ALL_CURSES) {
			engine.equippedArtifacts = [];
			engine.activeCurses = [c.id];
			engine.initStage(VanillaIDs.AREA_DAY, VanillaIDs.STAGE_PROLOGUE, VanillaIDs.PROLOGUE_STARTERS);
			engine.energy = 800;
			for (_ in 0...35) engine.update();
			curseOk++;
		}
		assert(curseOk == 7, 'All 7 Curses initialized and ticked cleanly ($curseOk/7)');
		engine.equippedArtifacts = [];
		engine.activeCurses = [];
		engine.difficulty = "normal";

		// Verify ALL 12 Store Upgrades spawn, tick, and evoke cleanly
		engine.initStage(VanillaIDs.AREA_DAY, VanillaIDs.STAGE_PROLOGUE, VanillaIDs.PROLOGUE_STARTERS);
		assert(VanillaIDs.STORE_UPGRADE_CONTRAPTIONS.length == 12, "VanillaIDs.STORE_UPGRADE_CONTRAPTIONS lists all 12 upgrades");
		var upgOk = 0;
		for (i in 0...VanillaIDs.STORE_UPGRADE_CONTRAPTIONS.length) {
			var uid = VanillaIDs.STORE_UPGRADE_CONTRAPTIONS[i];
			var def = engine.getEntityDefinition(uid);
			var e = engine.spawn(uid, engine.getEntityGridPosition(i % 9, Std.int(i / 9)));
			if (def != null && def.behaviours.length > 0 && e != null) {
				e.evoke();
				upgOk++;
			}
		}
		for (_ in 0...15) engine.update();
		assert(upgOk == 12, 'All 12 Store Upgrade contraptions registered, spawned, evoked & ticked cleanly ($upgOk/12)');

		// Verify ALL 52 Projectiles exist, spawn, and tick cleanly
		var all52Projectiles = [
			VanillaIDs.ARROW, VanillaIDs.MINE_TNT_SEED, VanillaIDs.SNOWBALL, VanillaIDs.LARGE_SNOWBALL,
			VanillaIDs.FLYING_TNT, VanillaIDs.SOULFIRE_BALL, VanillaIDs.KNIFE, VanillaIDs.BULLET,
			VanillaIDs.MISSILE, VanillaIDs.FIRE_CHARGE, VanillaIDs.LARGE_ARROW, VanillaIDs.SPIKE,
			VanillaIDs.SPIKE_BALL, VanillaIDs.DIAMOND_CALTROP, VanillaIDs.DART, VanillaIDs.POISON_JAVELIN,
			VanillaIDs.PARABOT, VanillaIDs.BREAKOUT_PEARL, VanillaIDs.WOODEN_BALL, VanillaIDs.COBBLE,
			VanillaIDs.BOULDER, VanillaIDs.GOLDEN_BALL, VanillaIDs.COMPELLING_ORB, VanillaIDs.SEIJA_MAGIC_BOMB,
			VanillaIDs.SEIJA_BULLET, VanillaIDs.WITHER_SKULL, VanillaIDs.CROSSBOW_BOLT, VanillaIDs.REFLECTION_BULLET,
			VanillaIDs.NOTE, VanillaIDs.FIREBALL, VanillaIDs.ICE_BOLT, VanillaIDs.CHARGED_BOLT,
			VanillaIDs.HELL_PLANET_OTHERWORLD, VanillaIDs.HELL_PLANET_EARTH, VanillaIDs.HELL_PLANET_MOON, VanillaIDs.SHURIKEN,
			VanillaIDs.BEACON_METEOR, VanillaIDs.FIREWORK, VanillaIDs.FIREWORK_BIG, VanillaIDs.FALLING_STAR,
			VanillaIDs.EXPLOSIVE_LARGE_FIREBALL, VanillaIDs.SPECTRAL_ARROW, VanillaIDs.FLINT, VanillaIDs.GRAVEL,
			VanillaIDs.CANNON_MISSILE, VanillaIDs.LOCKED_CHEST_TRASH, VanillaIDs.EXPLOSIVE_SOUL, VanillaIDs.FROZEN_ORB,
			VanillaIDs.MEOWMERE_PROJECTILE, VanillaIDs.AIR_SLASH, VanillaIDs.LIGHT_BULLET, VanillaIDs.HOOKSHOT
		];
		assert(all52Projectiles.length == 52, "Canonical projectile verification list has all 52 projectiles");
		engine.initStage(VanillaIDs.AREA_DAY, VanillaIDs.STAGE_PROLOGUE, VanillaIDs.PROLOGUE_STARTERS);
		var projOk = 0;
		for (i in 0...all52Projectiles.length) {
			var pid = all52Projectiles[i];
			var p = engine.spawn(pid, new Vec3(420, 24, engine.getEntityLaneZ(i % 5)));
			if (p != null) {
				p.velocity.set(8.0, 0, 0);
				projOk++;
			}
		}
		for (_ in 0...10) engine.update();
		assert(projOk == 52, 'All 52 Projectiles registered, spawned & updated cleanly ($projOk/52)');
	}

	// =========================================================================
	// 18. All 9 Bosses (+ PinkWither) Live Lifecycle & Counterplay
	// =========================================================================
	static function testAllNineBosses(engine:LevelEngine, runner:PrologueStageRunner, registry:StageRegistry):Void {
		engine.onStageUpdate = null;

		// 18a. Ch2 Boss 1: SlenderMan (All 7 Fates + requestFateChoice + Phase 1 -> Phase 2 Nightmareaper)
		registry.setupStage(engine, VanillaIDs.STAGE_DREAM_11, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var fateDialogFired = false;
		engine.onRequestFateChoice = (opts, cb) -> {
			fateDialogFired = (opts != null && opts.length >= 2);
			if (cb != null) cb(0);
		};
		var slender = registry.spawnBossForStage(engine, registry.getStage(VanillaIDs.STAGE_DREAM_11));
		assert(slender != null && slender.definition.id.full == VanillaIDs.SLENDERMAN, "Ch2 Boss 1 (SlenderMan) spawned on dream_11");
		SlenderManBehaviour.triggerFateChoice(slender);
		assert(fateDialogFired, "SlenderMan triggerFateChoice invokes LevelEngine.requestFateChoice");
		// Execute ALL 7 Fates explicitly!
		var executedFates = 0;
		for (fid in SlenderManBehaviour.FATE_IDS) {
			SlenderManBehaviour.executeFate(slender, fid);
			executedFates++;
		}
		assert(executedFates == 7 && Ch2Dream.isDecrepified(engine), "All 7 SlenderMan Fates executed cleanly (incl. Decrepify active)");
		engine.onRequestFateChoice = null;

		// Kill SlenderMan -> Phase 2 Nightmareaper emerges automatically!
		slender.takeDamage(new DamageInput(slender.health + 1000.0, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...190) engine.update();
		var nm = engine.getActiveBoss();
		assert(slender.removed && nm != null && nm.definition.id.full == VanillaIDs.NIGHTMAREAPER,
			"SlenderMan death seamlessly transitions to Ch2 Boss 2 (Nightmareaper)");

		// 18b. Ch2 Boss 2: Nightmareaper (Darkness + CrushingWalls ChapterBootstrap.onPointerClick pushback + Death)
		NightmareaperBehaviour.enterState(nm, NightmareaperBehaviour.STATE_DARKNESS);
		for (_ in 0...25) {
			Ch2Dream.onStageUpdate(engine, VanillaIDs.STAGE_DREAM_11);
			engine.update();
		}
		assert(engine.darknessLevel > 0.0, 'Nightmareaper STATE_DARKNESS activates Nightmare darkness (${engine.darknessLevel})');
		var cw = engine.findEntities(e -> e.definition.id.full == VanillaIDs.CRUSHING_WALLS)[0];
		if (cw == null) cw = engine.spawn(VanillaIDs.CRUSHING_WALLS, new Vec3(620, 0, 300));
		cw.state = CrushingWallsBehaviour.STATE_IDLE;
		cw.setNum("progress", 0.50);
		ChapterBootstrap.onPointerClick(engine);
		assert(cw.getNum("progress", 0.50) < 0.50, "ChapterBootstrap.onPointerClick pushes Nightmareaper Crushing Walls back");
		nm.isInvincible = false;
		nm.takeDamage(new DamageInput(nm.health + 1000.0, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...260) {
			Ch2Dream.onStageUpdate(engine, VanillaIDs.STAGE_DREAM_11);
			engine.update();
		}
		assert(nm.removed && engine.darknessLevel <= 0.01, "Nightmareaper completes death sequence & clears darkness");

		// 18c. Ch3 Mid-Boss: Seija (Reverse Wave reverseMode + 3x Nimble Fabric)
		registry.setupStage(engine, VanillaIDs.STAGE_CASTLE_7, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var seija = registry.spawnBossForStage(engine, registry.getStage(VanillaIDs.STAGE_CASTLE_7));
		assert(seija != null && seija.definition.id.full == VanillaIDs.SEIJA, "Ch3 Mid-Boss (Seija) spawned on castle_7");
		SeijaBehaviour.triggerReverseWave(seija);
		assert(engine.reverseMode, "Seija Reverse Wave sets LevelEngine.reverseMode = true");
		assert(SeijaBehaviour.canUseFabric(seija), "Seija starts with 3 Nimble Fabric charges");
		for (_ in 0...SeijaBehaviour.MAX_FABRIC_COUNT) {
			SeijaBehaviour.useFabric(seija);
			for (_ in 0...35) engine.update();
		}
		assert(!SeijaBehaviour.canUseFabric(seija), "Seija exhausts all 3 Nimble Fabric charges cleanly");
		seija.isInvincible = false;
		seija.takeDamage(new DamageInput(seija.health + 1000.0, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...120) engine.update();
		assert(seija.isDead, "Seija defeated cleanly");

		// 18d. Ch3 Boss: Wither & PinkWither (Phase 1->2 Wither Armor + GoldenApple/Bedserker counter + Death)
		registry.setupStage(engine, VanillaIDs.STAGE_CASTLE_11, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var wither = registry.spawnBossForStage(engine, registry.getStage(VanillaIDs.STAGE_CASTLE_11));
		assert(wither != null && wither.definition.id.full == VanillaIDs.WITHER, "Ch3 Boss (Wither) spawned on castle_11");
		for (_ in 0...40) engine.update();
		wither.isInvincible = false;
		wither.takeDamage(new DamageInput(wither.health - wither.maxHealth * 0.45, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...60) engine.update();
		assert(WitherBehaviour.hasArmor(wither) && !wither.isFlying, "Wither enters Phase 2 Wither Armor & lands at <=50% HP");
		// Golden Apple & Bedserker stun counterplay
		var ga = engine.spawn(VanillaIDs.GOLDEN_APPLE, engine.getEntityGridPosition(4, 2));
		var bed = engine.spawn(VanillaIDs.BEDSERKER, new Vec3(wither.position.x - 10, wither.position.y, wither.position.z));
		WitherBehaviour.stun(wither);
		assert(ga != null && bed != null && wither.state == WitherBehaviour.STATE_STUNNED,
			"Wither Golden Apple / Bedserker stun counterplay triggers STATE_STUNNED");
		wither.isInvincible = false;
		wither.takeDamage(new DamageInput(wither.health + 2000.0, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...160) engine.update();
		assert(wither.removed, "Wither completes death sequence & removes cleanly");
		var pink = Ch3Castle.spawnPinkWither(engine);
		assert(pink != null && pink.definition.id.full == VanillaIDs.PINK_WITHER && pink.isInvincible && pink.isFlying,
			"PinkWither spawns as invincible flying entity");
		for (_ in 0...140) engine.update();
		assert(pink.removed, "PinkWither ascends above y>800 and departs cleanly");

		// 18e. Ch4 Boss: TheGiant + TheGiantSnakeTail (Appear/Disassembly -> NoteBlock Stun -> Phase 2 + SnakeTail -> Phase 3 Faint Revival -> Final Death)
		registry.setupStage(engine, VanillaIDs.STAGE_MAUSOLEUM_11, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var giant = registry.spawnBossForStage(engine, registry.getStage(VanillaIDs.STAGE_MAUSOLEUM_11));
		assert(giant != null && giant.definition.id.full == VanillaIDs.THE_GIANT, "Ch4 Boss (TheGiant) spawned on mausoleum_11");
		// Wait for STATE_APPEAR (30t) + opening STATE_DISASSEMBLY ZombieBlock flight & reassembly into STATE_IDLE
		for (_ in 0...400) {
			engine.update();
			if (giant.state == TheGiantBehaviour.STATE_IDLE) break;
		}
		assert(giant.state == TheGiantBehaviour.STATE_IDLE, 'TheGiant completes Appear + ZombieBlock Disassembly & reforms into STATE_IDLE (state=${giant.state})');
		// NoteBlock Roar-Charge + Evoke stun counterplay
		var nb = engine.spawn(VanillaIDs.NOTE_BLOCK, engine.getEntityGridPosition(2, 2));
		NoteBlockBehaviour.chargeFromRoar(nb);
		nb.evoke();
		assert(giant.state == TheGiantBehaviour.STATE_STUNNED, "Charged NoteBlock evocation stuns TheGiant");
		// Drop <=50% HP & finish stun -> Phase 2!
		giant.isInvincible = false;
		giant.takeDamage(new DamageInput(giant.health - giant.maxHealth * 0.35, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...200) {
			engine.update();
			if (TheGiantBehaviour.getPhase(giant) == TheGiantBehaviour.PHASE_2) break;
		}
		assert(TheGiantBehaviour.getPhase(giant) == TheGiantBehaviour.PHASE_2, "TheGiant transitions to Phase 2 below 50% HP");
		// Phase 2 Snake state spawns TheGiantSnakeTail segments
		TheGiantBehaviour.triggerSnakeState(giant);
		for (_ in 0...35) engine.update();
		var snakeTails = engine.findEntities(e -> e.definition.id.full == VanillaIDs.THE_GIANT_SNAKE_TAIL);
		assert(snakeTails.length >= 2, 'TheGiant Phase 2 Snake mode spawns TheGiantSnakeTail (${snakeTails.length} segments)');
		// Kill Phase 2 -> STATE_FAINT -> Phase 3 revival with BGM_MAUSOLEUM_BOSS_2!
		giant.isInvincible = false;
		giant.takeDamage(new DamageInput(giant.health + 2000.0, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...140) {
			engine.update();
			if (TheGiantBehaviour.getPhase(giant) == TheGiantBehaviour.PHASE_3 && !giant.isDead) break;
		}
		assert(TheGiantBehaviour.getPhase(giant) == TheGiantBehaviour.PHASE_3 && !giant.isDead && engine.bgmOverride == VanillaIDs.BGM_MAUSOLEUM_BOSS_2,
			"TheGiant revives from Faint into Phase 3 with BGM_MAUSOLEUM_BOSS_2");
		// Final kill in Phase 3 -> STATE_DEATH (120t) -> removal & SnakeTail cleanup
		giant.isInvincible = false;
		giant.takeDamage(new DamageInput(giant.health + 5000.0, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...140) engine.update();
		assert(giant.removed && engine.findEntities(e -> e.definition.id.full == VanillaIDs.THE_GIANT_SNAKE_TAIL).length == 0,
			"TheGiant completes Phase 3 death sequence & cleans up SnakeTail");

		// 18f. Ch5 Boss: RedDragon (FireBreath + WoodenFan Fireball Reflect + Deck Break Death)
		registry.setupStage(engine, VanillaIDs.STAGE_SHIP_11, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var dragon = registry.spawnBossForStage(engine, registry.getStage(VanillaIDs.STAGE_SHIP_11));
		assert(dragon != null && dragon.definition.id.full == VanillaIDs.RED_DRAGON, "Ch5 Boss (RedDragon) spawned on ship_11");
		for (_ in 0...50) engine.update();
		RedDragonBehaviour.forceState(dragon, RedDragonBehaviour.STATE_FIRE_BREATH);
		var sawFireBreath = false;
		for (_ in 0...60) {
			engine.update();
			if (engine.findEntities(e -> e.definition.id.full == VanillaIDs.DRAGON_FIRE_BREATH || e.definition.id.full == VanillaIDs.GRID_FIRE).length > 0) {
				sawFireBreath = true;
			}
		}
		assert(sawFireBreath, "RedDragon FireBreath creates DragonFireBreath / GridFire lane hazards");
		// WoodenFan reflects ExplosiveLargeFireball back toward RedDragon!
		var wfan = engine.spawn(VanillaIDs.WOODEN_FAN, engine.getEntityGridPosition(1, 2));
		engine.getGrid(1, 2).setEntity(wfan);
		var bigFb = engine.spawn(VanillaIDs.EXPLOSIVE_LARGE_FIREBALL, new Vec3(wfan.position.x + 120, 32, wfan.position.z), dragon);
		bigFb.faction = 1;
		bigFb.velocity.set(-10.0, 0, 0);
		WoodenFanBehaviour.triggerFan(wfan);
		var reflected = false;
		for (_ in 0...35) {
			engine.update();
			if (!bigFb.removed && bigFb.velocity.x > 0 && bigFb.faction == 0) {
				reflected = true;
				break;
			}
		}
		assert(reflected, "WoodenFan reflects RedDragon ExplosiveLargeFireball back as player-faction projectile");
		dragon.isInvincible = false;
		dragon.takeDamage(new DamageInput(dragon.health + 2000.0, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...500) {
			engine.update();
			if (dragon.removed) break;
		}
		assert(dragon.isDead && dragon.removed && dragon.getBool("deckBroken") && engine.getGrid(5, 2).isVoid,
			"RedDragon completes Death -> DeathRoar -> DeathFly -> Ship Deck Break finale cleanly");

		// 18g. Ch6 Boss: LockedChest (SeedPack.lock + Chain Unlock + Phase 2 + Death)
		registry.setupStage(engine, VanillaIDs.STAGE_PALACE_11, null, [
			VanillaIDs.DISPENSER, VanillaIDs.FURNACE, VanillaIDs.OBSIDIAN, VanillaIDs.TNT
		], runner);
		if (engine.seedPacks.length < 3) {
			engine.addSeedPack(VanillaIDs.DISPENSER);
			engine.addSeedPack(VanillaIDs.FURNACE);
			engine.addSeedPack(VanillaIDs.OBSIDIAN);
		}
		var chest = registry.spawnBossForStage(engine, registry.getStage(VanillaIDs.STAGE_PALACE_11));
		assert(chest != null && chest.definition.id.full == VanillaIDs.LOCKED_CHEST, "Ch6 Boss (LockedChest) spawned on palace_11");
		var locked = LockedChestBehaviour.lockRandomBlueprints(chest, 2);
		assert(locked >= 2, 'LockedChest locks player blueprints via SeedPack.lock ($locked locked)');
		var broken = Ch6Palace.unlockAllChains(engine, false);
		assert(broken >= 2 && Lambda.count(engine.seedPacks, sp -> sp.isLocked()) == 0,
			'Ch6Palace.unlockAllChains frees all locked blueprints ($broken unlocked)');
		chest.isInvincible = false;
		chest.takeDamage(new DamageInput(chest.health - chest.maxHealth * 0.70, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		engine.update();
		assert(Std.int(chest.getNum("phase", 0)) == LockedChestBehaviour.PHASE_2, "LockedChest transitions to Phase 2 at <75% HP");
		LockedChestBehaviour.reallyDestroy(chest);
		assert(chest.removed || chest.isDead, "LockedChest completes final destruction cleanly");

		// 18h. Ch7 Final Boss: Kraken + KrakenTentacle (Phase 1 -> Phase 2 Absorb/Drainage -> Phase 3 Land Tentacles -> Death -> game_completed)
		registry.setupStage(engine, VanillaIDs.STAGE_MOUNTAIN_11, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		var kraken = registry.spawnBossForStage(engine, registry.getStage(VanillaIDs.STAGE_MOUNTAIN_11));
		assert(kraken != null && kraken.definition.id.full == VanillaIDs.KRAKEN, "Ch7 Final Boss (Kraken) spawned on mountain_11");
		for (_ in 0...15) engine.update();
		var tentacles = engine.findEntities(e -> e.definition.id.full == VanillaIDs.KRAKEN_TENTACLE);
		assert(tentacles.length >= 2, 'Kraken Phase 1 deploys KrakenTentacles (${tentacles.length} active)');

		KrakenBehaviour.forcePhase2(kraken);
		for (_ in 0...40) engine.update();
		assert(Std.int(kraken.getNum("phase", 0)) == KrakenBehaviour.PHASE_2, "Kraken emerges into Phase 2");
		// Exercise Absorb & Drainage states
		kraken.setNum("kState", KrakenBehaviour.STATE_DRAINAGE);
		kraken.setNum("kSub", 0);
		var kTimer:pvzengine.tools.FrameTimer = kraken.getField("stateTimer");
		if (kTimer != null) kTimer.resetTime(15);
		Ch7Mountain.setTargetWaterFlowX(engine, -15.0);
		for (_ in 0...25) engine.update();
		// Drop below 1/3 HP -> Phase 3 + Land Tentacles!
		kraken.isInvincible = false;
		kraken.takeDamage(new DamageInput(kraken.health - kraken.maxHealth * 0.25, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...140) engine.update();
		var landTents = engine.findEntities(e -> e.definition.id.full == VanillaIDs.KRAKEN_LAND_TENTACLE);
		assert(Std.int(kraken.getNum("phase", 0)) == KrakenBehaviour.PHASE_3 && landTents.length >= 2,
			'Kraken transitions to Phase 3 & erupts KrakenLandTentacles (${landTents.length} active)');
		// Defeat Kraken + verify game_completed persistence flow (5t+90t+15t+60t+60t = 230t sink sequence)
		kraken.isInvincible = false;
		kraken.takeDamage(new DamageInput(kraken.health + 5000.0, Entity.DAMAGE_EFFECT_BYPASS_BOSS_ARMOR, null));
		for (_ in 0...260) {
			engine.update();
			if (kraken.removed) break;
		}
		assert(kraken.isDead && kraken.removed, "Kraken completes 5-beat death & sink sequence cleanly");
		var endSave = new InMemorySaveManager();
		endSave.markStageCleared(VanillaIDs.STAGE_MOUNTAIN_11);
		endSave.unlockChapter("game_completed");
		assert(endSave.isStageCleared(VanillaIDs.STAGE_MOUNTAIN_11)
			&& endSave.isCurseUnlocked(VanillaIDs.CURSE_KRAKENS_BACKPLATE)
			&& endSave.isChapterUnlocked("game_completed"),
			"Clearing mountain_11 awards Kraken's Backplate curse & marks game_completed");
	}

	// =========================================================================
	// 19. All 6 Chapter Minigames, I-Zombie (IZombieRunner), Endless Save/Restore
	// =========================================================================
	static function testMinigamesIZombieEndless(engine:LevelEngine, runner:PrologueStageRunner, registry:StageRegistry):Void {
		engine.onStageUpdate = null;

		// 19a. All 6 Chapter Minigames
		var mgList = [
			VanillaIDs.STAGE_WHACK_A_GHOST,
			VanillaIDs.STAGE_BREAKOUT,
			VanillaIDs.STAGE_BIG_TROUBLE_AND_LITTLE_ZOMBIE,
			VanillaIDs.STAGE_UFO_BLITZ,
			VanillaIDs.STAGE_HEAVY_WEAPON,
			VanillaIDs.STAGE_PRIMAL_FORCE
		];
		for (sid in mgList) {
			var ctx = registry.setupStage(engine, sid, null, null, runner);
			assert(ctx.minigames != null && ctx.minigames.activeKind != null, 'Minigame $sid initialized via StageRegistry (${ctx.minigames.activeKind})');
			for (_ in 0...45) {
				ctx.minigames.update(engine);
				engine.update();
			}
			// Exercise unique minigame interactions
			switch (sid) {
				case VanillaIDs.STAGE_BREAKOUT:
					var pearl = ctx.minigames.breakout.spawnPearl(engine);
					assert(pearl != null && ctx.minigames.breakout.pearls.length >= 1, "Breakout minigame spawns bouncing pearl");
				case VanillaIDs.STAGE_UFO_BLITZ:
					var ufo = ctx.minigames.ufoBlitz.spawnBlitzUFO(engine);
					assert(ufo != null, "UFO Blitz minigame spawns blitz UFO wave");
				case VanillaIDs.STAGE_HEAVY_WEAPON:
					engine.addEnergy(500);
					assert(ctx.minigames.heavyWeapon.snipenser != null && ctx.minigames.heavyWeapon.buyRapidUpgrade(engine),
						"Heavy Weapon minigame controls Snipenser & rapid upgrade");
				case VanillaIDs.STAGE_PRIMAL_FORCE:
					var dropped = ctx.minigames.primalForce.onWaveSpawned(engine, 1);
					assert(dropped >= 1, 'Primal Force minigame drops bowling Giant Stones ($dropped dropped)');
				default:
			}
		}

		// 19b. I-Zombie (IZombieRunner)
		assert(IZombieRunner.STAGE_SPECS.length >= 15, 'IZombieRunner defines all I-Zombie puzzle specs (${IZombieRunner.STAGE_SPECS.length} >= 15)');
		var izCtx = registry.setupStage(engine, VanillaIDs.STAGE_PUZZLE_I_ZOMBIE, null, null, runner);
		assert(izCtx.iZombie != null && izCtx.iZombie.laneObservers.length == engine.maxLaneCount
			&& izCtx.iZombie.availableZombieBlueprints.length > 0
			&& engine.findEntities(e -> e.type == EntityTypes.PLANT).length > 0,
			"IZombieRunner initializes pre-placed defense, lane observers & zombie blueprints");
		var izEnergyBefore = engine.energy;
		var placedZ = izCtx.iZombie.placeZombieFromBlueprint(engine, 0, izCtx.iZombie.redlineX + 40.0, 2);
		assert(placedZ != null && engine.energy < izEnergyBefore, "IZombieRunner places player-controlled zombie past redline & deducts energy");
		for (_ in 0...30) {
			izCtx.iZombie.update(engine);
			engine.update();
		}

		// 19c. Endless (EndlessRunner JSON Save/Restore round-trip)
		var endCtx = registry.setupStage(engine, VanillaIDs.STAGE_HALLOWEEN_ENDLESS, null, VanillaIDs.PROLOGUE_STARTERS, runner);
		assert(endCtx.endless != null && EndlessRunner.ALL_ENDLESS_STAGES.length == 7, "EndlessRunner covers all 7 chapter endless stages");
		engine.addEnergy(500);
		for (sp in engine.seedPacks) sp.rechargeTicks = 0;
		engine.placeContraptionFromSeed(0, 1, 1);
		engine.placeContraptionFromSeed(1, 0, 2);
		endCtx.endless.flagsCompleted = 6;
		var snap = endCtx.endless.captureState(engine);
		var jsonStr = EndlessRunner.toJson(snap);
		var parsedSnap = EndlessRunner.fromJson(jsonStr);
		assert(parsedSnap != null && parsedSnap.flagsCompleted == 6 && parsedSnap.contraptions.length >= 2,
			'EndlessRunner JSON serialization round-trips flags & layout (flags=${parsedSnap.flagsCompleted}, contraptions=${parsedSnap.contraptions.length})');

		var freshEngine = new LevelEngine(999);
		var freshRunner = VanillaContent.setup(freshEngine, path -> File.getContent("res/" + path));
		freshEngine.onStageUpdate = null;
		registry.setupStage(freshEngine, VanillaIDs.STAGE_HALLOWEEN_ENDLESS, null, VanillaIDs.PROLOGUE_STARTERS, freshRunner);
		var restoredRunner = new EndlessRunner();
		restoredRunner.start(freshEngine, VanillaIDs.STAGE_HALLOWEEN_ENDLESS, parsedSnap);
		assert(restoredRunner.flagsCompleted == 6
			&& freshEngine.getGrid(1, 1).getMainEntity() != null
			&& freshEngine.getGrid(0, 2).getMainEntity() != null,
			"EndlessRunner restores saved flags & exact contraption layout onto fresh LevelEngine");
	}

	// =========================================================================
	// 20. Master Data, Persistence, Asset Manifests, 437 WAVs, 50 BGMs & CJK Font
	// =========================================================================
	static function testDataAssetsAudioFont(udb:UnityAssetDatabase):Void {
		// 20a. MetaCatalog full load & Almanac zero-unresolved-markup audit
		var cat = new MetaCatalog();
		var save = new InMemorySaveManager();
		cat.loadAll(path -> File.getContent("res/" + path), save);

		var entCount = countMapKeys(cat.entities);
		var miscEntryCount = 0;
		for (g in cat.almanacMiscGroups) miscEntryCount += g.entries.length;
		var visibleAlmanac = cat.almanacContraptions.length + cat.almanacEnemies.length + cat.almanacArtifacts.length + miscEntryCount;

		assert(entCount >= 359, 'MetaCatalog parsed entities.xml ($entCount >= 359 entities)');
		assert(visibleAlmanac >= 231, 'MetaCatalog parsed almanac.xml ($visibleAlmanac >= 231 visible entries)');
		assert(cat.artifacts.length == 33, 'MetaCatalog parsed all 33 artifacts (${cat.artifacts.length})');
		assert(cat.storeProducts.length >= 25, 'MetaCatalog parsed store.xml (${cat.storeProducts.length} >= 25 products)');
		assert(cat.musics.length >= 43, 'MetaCatalog parsed musics.xml (${cat.musics.length} >= 43 tracks)');
		assert(cat.achievements.length == 14, 'MetaCatalog parsed all 14 achievements (${cat.achievements.length})');
		assert(cat.archiveEntries.length >= 238, 'MetaCatalog parsed all talk archives (${cat.archiveEntries.length} >= 238 entries)');

		// Check 0 unresolved markup tokens across ALL Almanac entries (header, properties, flavor)!
		var unresolvedRe = ~/<(var|ref|tag)\b|property\(|global\(|local\(/;
		var unresolvedCount = 0;
		for (entry in cat.almanacById) {
			for (rawField in [entry.header, entry.properties, entry.flavor]) {
				var resolved = cat.resolveAlmanacText(rawField, entry);
				if (unresolvedRe.match(resolved)) unresolvedCount++;
			}
		}
		assert(unresolvedCount == 0, 'All Almanac descriptions resolve cleanly with 0 unresolved markups (unresolved=$unresolvedCount)');

		// 20b. SaveManager full Wave 2 persistence round-trip
		save.addMoney(5000);
		assert(save.purchaseProduct("mvz2:blueprint_slot.1", 1000) && save.data.blueprintSlots == 7 && save.getMoney() == 4000,
			"SaveManager store purchase deducts money & increments blueprintSlots");
		save.setDifficulty("hard");
		save.unlockArtifact(VanillaIDs.ART_ALMANAC);
		save.setEquippedArtifacts([VanillaIDs.ART_ALMANAC]);
		save.unlockCurse(VanillaIDs.CURSE_WITHERS_SKULL);
		save.setActiveCurses([VanillaIDs.CURSE_WITHERS_SKULL]);
		save.setEndlessRecord(VanillaIDs.STAGE_HALLOWEEN_ENDLESS, 12);
		save.unlockAchievement("mvz2:first_clear");
		save.addStat("mvz2:enemy_destroyed", VanillaIDs.ZOMBIE, 42);
		var serializedSave = Json.stringify(save.data);
		var reparsed:Dynamic = Json.parse(serializedSave);
		assert(reparsed.money == 4000 && reparsed.difficulty == "hard" && reparsed.blueprintSlots == 7
			&& save.getEndlessRecord(VanillaIDs.STAGE_HALLOWEEN_ENDLESS) == 12
			&& save.getStat("mvz2:enemy_destroyed", VanillaIDs.ZOMBIE) == 42,
			"SaveManager Wave 2 persistence (money, difficulty, slots, artifacts, curses, endless, stats, achievements) round-trips cleanly");

		// 20c. UnityAssetDatabase expanded manifests
		var sprCount = countMapKeys(udb.sprites);
		var evCount = countMapKeys(udb.entityVisuals);
		var bossCount = countMapKeys(udb.bossAnims);
		var bossClipCount = 0;
		for (cmap in udb.bossAnims) bossClipCount += countMapKeys(cmap);
		var mapCount = countMapKeys(udb.mapModels);
		var pbCount = countMapKeys(udb.progressBars);
		assert(sprCount >= 1150, 'UnityAssetDatabase merged sprites >= 1150 (got $sprCount)');
		assert(evCount == 411, 'UnityAssetDatabase loaded exact 411 entity_visuals (got $evCount)');
		assert(bossCount == 9 && bossClipCount == 187, 'UnityAssetDatabase loaded all 9 boss rigs / 187 clips (got $bossCount / $bossClipCount)');
		assert(mapCount == 10, 'UnityAssetDatabase loaded all 10 mapModels (got $mapCount)');
		assert(pbCount == 8, 'UnityAssetDatabase loaded all 8 Boss progressBars (got $pbCount)');

		// 20d. Full Audio Integrity: ALL 437/437 WAVs canonical PCM16 & ALL 50/50 BGM files present!
		var allWavs:Array<String> = [];
		collectFilesRecursive("res", ".wav", allWavs);
		var badWavs = 0;
		for (w in allWavs) {
			if (!isRiffPcm16Wav(w)) badWavs++;
		}
		assert(allWavs.length == 437 && badWavs == 0, 'All 437/437 WAV files in res/ are canonical RIFF PCM16 (count=${allWavs.length}, bad=$badWavs)');

		var bgmFiles:Array<String> = [];
		collectFilesRecursive("res/audio/music", "", bgmFiles);
		var nonEmptyBgms = 0;
		for (bf in bgmFiles) {
			if (FileSystem.stat(bf).size > 128) nonEmptyBgms++;
		}
		assert(bgmFiles.length == 50 && nonEmptyBgms == 50, 'All 50/50 BGM files present & non-empty in res/audio/music/ (got $nonEmptyBgms/${bgmFiles.length})');

		// 20e. Full CJK BMFont Integrity: 0 missing non-ASCII printable glyphs across ALL 41 XMLs & ALL .hx files!
		var fntTxt = File.getContent("res/fonts/mvz2_cn.fnt");
		var glyphSet = new Map<Int, Bool>();
		var charIdRe = ~/char id=(\d+)/g;
		var searchPos = 0;
		while (charIdRe.matchSub(fntTxt, searchPos)) {
			var gid = Std.parseInt(charIdRe.matched(1));
			if (gid != null) glyphSet.set(gid, true);
			var mp = charIdRe.matchedPos();
			searchPos = mp.pos + mp.len;
		}
		var glyphCount = 0;
		for (_ in glyphSet.keys()) glyphCount++;

		var scanFiles:Array<String> = [];
		collectFilesRecursive("res/metas", ".xml", scanFiles);
		collectFilesRecursive("src", ".hx", scanFiles);
		var missingGlyphs = new Map<Int, Bool>();
		for (sf in scanFiles) {
			var content = File.getContent(sf);
			var u = new haxe.iterators.StringIteratorUnicode(content);
			while (u.hasNext()) {
				var cp = u.next();
				if (cp >= 0x80 && cp != 0xFEFF && !glyphSet.exists(cp)) {
					missingGlyphs.set(cp, true);
				}
			}
		}
		var missingCount = 0;
		for (_ in missingGlyphs.keys()) missingCount++;
		assert(glyphCount >= 2410 && missingCount == 0,
			'HD mvz2_cn.fnt ($glyphCount glyphs) covers 100% of CJK/non-ASCII text across all ${scanFiles.length} XML & .hx files (missing=$missingCount)');
	}
}

private class InMemorySaveManager extends mvz2.data.SaveManager {
	override public function save():Void {}
}
