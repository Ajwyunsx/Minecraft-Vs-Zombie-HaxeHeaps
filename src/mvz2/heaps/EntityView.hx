package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Mask;
import h2d.Object;
import h2d.ScaleGrid;
import mvz2.vanilla.Behaviours.MagichestBehaviour;
import mvz2.vanilla.Behaviours.PunchtonBehaviour;
import mvz2.heaps.EntityViewRegistry.EntityRigInstance;
import mvz2.heaps.shaders.EntityShader;
import mvz2.heaps.shaders.EntityShadowShader;
import mvz2.vanilla.VanillaIDs;
import pvzengine.level.Entity;
import pvzengine.level.EntityTypes;
import pvzengine.tools.Vec3;

/**
 * Exact 1:1 Prefab-Rig Entity Renderer in Heaps h2d:
 *   - Zombie: exact humanoid.prefab bone hierarchy (InnerArm/InnerLeg/OuterLeg/Body/Head/Armor/OuterArm)
 *             driven by exported humanoid_legs_walk / humanoid_arm_idle / humanoid_arm_attack / humanoid_die .anim curves
 *   - MineTNT: exact mine_tnt.prefab rig (Body + PressurePlate clipped inside ground Mask + foreground 6-frame mine_dirt)
 *   - Dispenser: exact dispenser.prefab rig (Pillar stand + HeadRoot recoiling via dispenser_shoot.anim)
 *   - Furnace: exact furnace_work.anim loop (frames 1..3 ONLY — zero off-frame interruption!)
 *   - EntityShader (entity.hlsl + burn.hlsl + hsv.hlsl + grayscale.hlsl + lighting.hlsl) on every part
 */
class EntityView {
	public final entity:Entity;
	public final root:Object;
	public final shader:EntityShader;
	public final shadowShader:EntityShadowShader;
	public var lastSortOrder:Int = -999999;
	final assets:AssetBank;
	final lighting:LightingPass;
	final registry:EntityViewRegistry;

	// Wave 2 data-driven articulated rig (used for all Ch2-Ch7 entities, bosses, armors, carts, obstacles, pickups, projectiles)
	var rig:Null<EntityRigInstance> = null;
	var rigArmorId:String = "";
	var lastSyncTimeSec:Float = -1.0;
	var hadWave1Status:Bool = false;
	var baseShadowOffsetY:Float = 2.0;
	var shadowInWorldLayer:Bool = false;
	var shadowLocalX:Float = 0.0;

	// Dirty caches eliminating per-frame h2d.Graphics vertex rebuilds
	var lastBowBlendQ:Int = -1;
	var lastHpVis:Bool = false;
	var lastHpQ:Int = -1;
	var lastArmorQ:Int = -1;
	var lastShieldQ:Int = -1;
	var lastTrigRing:Bool = false;
	var lastHpElevQ:Int = 0;
	var lastHpObsidian:Bool = false;

	var shadowBm:Null<Bitmap> = null;
	var baseShadowScaleX:Float = 0.56;
	var baseShadowScaleY:Float = 0.56;
	var baseShadowAlpha:Float = 0.62;
	var bodyObj:Object;
	var mainBm:Null<Bitmap> = null;
	var extraBm:Null<Bitmap> = null;
	var hpBar:Graphics;

	// Dispenser HeadRoot
	var dispHeadRoot:Null<Object> = null;

	// MineTNT exact rig (ground Mask -> RiseRoot -> Body + Plate, foreground Dirt)
	var tntRiseObj:Null<Object> = null;
	var tntDirtBm:Null<Bitmap> = null;

	// Miner ground-clip rise/retract rig
	var minerRiseObj:Null<Object> = null;

	// Humanoid (Zombie / Skeleton / Ghost / Mummy / Necromancer / Frankenstein Boss) bone tree
	var isSkeletonRig:Bool = false;
	var isGhostRig:Bool = false;
	var isMummyRig:Bool = false;
	var isNecroRig:Bool = false;
	var isBossRig:Bool = false;
	var bossRoot:Null<Object> = null;
	var bossInnerArmBodyMirror:Null<Object> = null;
	var bossInnerArmCtrl:Null<Object> = null;
	var bossInnerUpperArm:Null<Object> = null;
	var bossInnerLowerArm:Null<Object> = null;
	var bossInnerUpperArmBm:Null<Bitmap> = null;
	var bossInnerLowerArmBm:Null<Bitmap> = null;
	var bossGunBm:Null<Bitmap> = null;
	var bossGunFireBm:Null<Bitmap> = null;
	var bossInnerUpperLeg:Null<Object> = null;
	var bossInnerLowerLeg:Null<Object> = null;
	var bossInnerUpperLegBm:Null<Bitmap> = null;
	var bossInnerLowerLegBm:Null<Bitmap> = null;
	var bossOuterUpperLeg:Null<Object> = null;
	var bossOuterLowerLeg:Null<Object> = null;
	var bossOuterUpperLegBm:Null<Bitmap> = null;
	var bossOuterLowerLegBm:Null<Bitmap> = null;
	var bossBodyObj:Null<Object> = null;
	var bossTorsoBm:Null<Bitmap> = null;
	var bossHeadObj:Null<Object> = null;
	var bossHeadBm:Null<Bitmap> = null;
	var bossEyeLightBm:Null<Bitmap> = null;
	var bossOuterArmCtrl:Null<Object> = null;
	var bossOuterUpperArm:Null<Object> = null;
	var bossOuterLowerArm:Null<Object> = null;
	var bossOuterUpperArmBm:Null<Bitmap> = null;
	var bossOuterLowerArmBm:Null<Bitmap> = null;
	var bossMissileBm:Null<Bitmap> = null;
	var bossPrevState:Int = -1;
	var bossLandUntilSec:Float = -1.0;
	var shockIconBm:Null<Bitmap> = null;
	var punchArm:Null<ScaleGrid> = null;
	var punchCoverBm:Null<Bitmap> = null;
	var punchHeadBm:Null<Bitmap> = null;
	var chestLidBm:Null<Bitmap> = null;
	var chestFlashBm:Null<Bitmap> = null;
	var zCenter:Null<Object> = null;
	var zBodyObj:Null<Object> = null;
	var zHeadObj:Null<Object> = null;
	var zHeadBm:Null<Bitmap> = null;
	var zTorsoBm:Null<Bitmap> = null;
	var zInnerArm:Null<Object> = null;
	var zOuterArm:Null<Object> = null;
	var zInnerLeg:Null<Object> = null;
	var zOuterLeg:Null<Object> = null;
	var zArmorBm:Null<Bitmap> = null;
	var zFlagBm:Null<Bitmap> = null;
	var zBowRoot:Null<Object> = null;
	var zBowGfx:Null<Graphics> = null;
	var zBowArrowBm:Null<Bitmap> = null;

	// Ghost floating apparition parts
	var ghostRoot:Null<Object> = null;
	var ghostTailBm:Null<Bitmap> = null;
	var ghostHeadBm:Null<Bitmap> = null;

	public function new(entity:Entity, assets:AssetBank, lighting:LightingPass, parent:Object, ?registry:EntityViewRegistry, ?shadowParent:Object) {
		this.entity = entity;
		this.assets = assets;
		this.lighting = lighting;
		this.registry = registry != null ? registry : new EntityViewRegistry(assets);
		this.root = new Object(parent);
		this.shader = new EntityShader(assets.burnNoiseTex, lighting.lightTexture, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		this.shadowShader = lighting.sharedShadowShader;
		this.shadowInWorldLayer = (shadowParent != null);

		// Respect XML lit_mask (0 or pickups stay emissive)
		var litMask = entity.properties.getInt("mvz2:lit_mask", 255);
		if (entity.type == EntityTypes.PICKUP || litMask == 0) {
			shader.lightEnabled = 0.0;
		}

		// 1:1 Shadow setup using entities.xml shadowScale & shadowAlpha + shared EntityShadowShader (batched in shadowLayer!)
		if (assets.fxShadow != null) {
			shadowBm = new Bitmap(assets.fxShadow, shadowParent != null ? shadowParent : root);
			shadowBm.blendMode = Multiply; // Exact entity_shadow.shader: Blend DstColor Zero
			shadowBm.addShader(shadowShader);
			var sVec = entity.properties.getVec3("mvz2:shadowScale", new Vec3(1, 1, 1));
			var baseMult = switch (entity.type) {
				case EntityTypes.PROJECTILE: 0.40;
				case EntityTypes.PICKUP: 0.45;
				case EntityTypes.CART: 0.80;
				case EntityTypes.PLANT: 0.78;
				case EntityTypes.BOSS: 1.50;
				default: 0.68;
			};
			baseShadowScaleX = baseMult * sVec.x;
			baseShadowScaleY = (entity.type == EntityTypes.BOSS ? 1.15 : baseMult) * sVec.z;
			// shadow.png itself is 50% gray (128/255), so strength=1.0 gives crisp 50% darkened ground shadow!
			baseShadowAlpha = entity.properties.getFloat("mvz2:shadowAlpha", 1.0);
			baseShadowOffsetY = entity.type == EntityTypes.PLANT ? 5.0 : 2.0;
			shadowBm.y = baseShadowOffsetY;
			shadowBm.scaleX = baseShadowScaleX;
			shadowBm.scaleY = baseShadowScaleY;
			shadowBm.alpha = Math.max(0.0, Math.min(1.0, baseShadowAlpha));
		}

		bodyObj = new Object(root);
		hpBar = new Graphics(root);
		hpBar.visible = false;

		buildVisuals();
	}

	inline function attachShader(bm:Bitmap):Bitmap {
		bm.addShader(shader);
		return bm;
	}

	function buildVisuals():Void {
		var id = entity.definition.id.full;

		if (id == VanillaIDs.DISPENSER || id == VanillaIDs.SILVENSER) {
			// Exact dispenser/silvenser.prefab: Pillar (ord=0) at (0, +15), HeadRoot/Head (ord=1) at (0, -10)
			var center = new Object(bodyObj);
			center.y = -30;
			var pillarTile = id == VanillaIDs.SILVENSER ? assets.silvenserPillar : assets.dispenserPillar;
			var headTile = id == VanillaIDs.SILVENSER ? assets.silvenserHead : assets.dispenserHead;
			var pillarBm = attachShader(new Bitmap(pillarTile, center));
			pillarBm.y = 15;
			dispHeadRoot = new Object(center);
			mainBm = attachShader(new Bitmap(headTile, dispHeadRoot));
			mainBm.y = -10;
		} else if (id == VanillaIDs.FURNACE) {
			var startFrame = assets.furnaceFrames.length > 1 ? assets.furnaceFrames[1] : assets.furnaceFrames[0];
			mainBm = attachShader(new Bitmap(startFrame, bodyObj));
		} else if (id == VanillaIDs.OBSIDIAN) {
			mainBm = attachShader(new Bitmap(assets.obsidianFrames[0], bodyObj));
		} else if (id == VanillaIDs.MINE_TNT) {
			// Exact mine_tnt.prefab: half-buried in the dirt when armed!
			// Mask clips cleanly at dirt line (y = -2), hiding bottom half of TNT underground.
			var mask = new Mask(84, 72, bodyObj);
			mask.x = -42;
			mask.y = -74;

			tntRiseObj = new Object(mask);
			tntRiseObj.x = 42;
			tntRiseObj.y = 72 - 5; // Armed: only upper half of TNT + pressure plate sticks out of dirt!

			mainBm = attachShader(new Bitmap(assets.mineTntBody, tntRiseObj));
			mainBm.setScale(0.76);

			extraBm = attachShader(new Bitmap(assets.pressurePlate, tntRiseObj));
			extraBm.y = -19;
			extraBm.setScale(0.76);

			if (assets.mineDirtFrames.length > 0) {
				tntDirtBm = attachShader(new Bitmap(assets.mineDirtFrames[0], bodyObj));
				tntDirtBm.y = 1;
				tntDirtBm.setScale(1.1);
			}
		} else if (id == VanillaIDs.SMALL_DISPENSER) {
			mainBm = attachShader(new Bitmap(assets.smallDispenser, bodyObj));
		} else if (id == VanillaIDs.MOONLIGHT_SENSOR) {
			var startFrame = assets.moonlightSensorFrames.length > 0 ? assets.moonlightSensorFrames[0] : assets.furnaceFrames[0];
			mainBm = attachShader(new Bitmap(startFrame, bodyObj));
		} else if (id == VanillaIDs.GLOWSTONE) {
			mainBm = attachShader(new Bitmap(assets.glowstone, bodyObj));
		} else if (id == VanillaIDs.TNT) {
			mainBm = attachShader(new Bitmap(assets.tnt, bodyObj));
		} else if (id == VanillaIDs.SOUL_FURNACE) {
			mainBm = attachShader(new Bitmap(assets.soulFurnace, bodyObj));
		} else if (id == VanillaIDs.PUNCHTON) {
			var center = new Object(bodyObj);
			center.y = -28.5;
			var parts = assets.buildPunchton(center);
			mainBm = attachShader(parts.body);
			punchArm = parts.rod;
			punchArm.addShader(shader);
			punchCoverBm = attachShader(parts.cover);
			punchHeadBm = attachShader(parts.hand);
		} else if (id == VanillaIDs.MAGICHEST) {
			var center = new Object(bodyObj);
			center.y = -41.5;
			var parts = assets.buildMagichest(center);
			mainBm = attachShader(parts.bottom);
			attachShader(parts.cover);
			chestLidBm = attachShader(parts.lid);
			chestFlashBm = new Bitmap(assets.magichestFlash, bodyObj);
			chestFlashBm.blendMode = Add;
			chestFlashBm.visible = false;
		} else if (id == VanillaIDs.FRANKENSTEIN) {
			buildFrankensteinBossRig();
		} else if (id == VanillaIDs.SKELETON) {
			buildHumanoidRig(false, true, false);
		} else if (id == VanillaIDs.GHOST) {
			buildHumanoidRig(false, true, true);
		} else if (id == VanillaIDs.MUMMY) {
			buildMummyOrNecroRig(false);
		} else if (id == VanillaIDs.NECROMANCER) {
			buildMummyOrNecroRig(true);
		} else if (id == VanillaIDs.ZOMBIE || id == VanillaIDs.LEATHER_ZOMBIE || id == VanillaIDs.IRON_ZOMBIE || id == VanillaIDs.FLAG_ZOMBIE) {
			buildHumanoidRig(id == VanillaIDs.FLAG_ZOMBIE, false, false);
		} else if (id == VanillaIDs.MINECART) {
			mainBm = attachShader(new Bitmap(assets.minecart, bodyObj));
			mainBm.setScale(1.0);
		} else if (id == VanillaIDs.PUMPKIN_CARRIAGE) {
			mainBm = attachShader(new Bitmap(assets.pumpkinCarriage, bodyObj));
			mainBm.setScale(1.0);
		} else if (id == VanillaIDs.REDSTONE) {
			mainBm = attachShader(new Bitmap(assets.redstone, bodyObj));
			mainBm.setScale(0.72);
		} else if (id == VanillaIDs.STARSHARD) {
			var areaKey = (entity.level.areaId != null && entity.level.areaId.length > 0)
				? entity.level.areaId
				: (entity.level.area != null ? entity.level.area.id.full : VanillaIDs.AREA_DAY);
			mainBm = attachShader(new Bitmap(assets.getStarshardTile(areaKey), bodyObj));
			mainBm.setScale(0.72);
		} else if (id == VanillaIDs.ARROW) {
			mainBm = attachShader(new Bitmap(assets.arrow, bodyObj));
			mainBm.setScale(1.1);
			if (entity.velocity.x < 0) mainBm.scaleX = -1.1;
		} else if (id == VanillaIDs.SNOWBALL) {
			mainBm = attachShader(new Bitmap(assets.snowball, bodyObj));
			mainBm.setScale(0.85);
		} else if (id == VanillaIDs.KNIFE) {
			mainBm = attachShader(new Bitmap(assets.knife, bodyObj));
			mainBm.setScale(1.15);
		} else if (id == VanillaIDs.SOULFIRE_BALL) {
			mainBm = attachShader(new Bitmap(assets.soulfireBall, bodyObj));
			mainBm.setScale(1.25);
		} else if (id == "mvz2:bullet" && assets.bullet != null) {
			mainBm = new Bitmap(assets.bullet, bodyObj);
			mainBm.blendMode = Add;
			mainBm.setScale(1.15);
		} else if (id == "mvz2:missile" && assets.missile != null) {
			mainBm = attachShader(new Bitmap(assets.missile, bodyObj));
			mainBm.setScale(1.0);
		} else if (id == VanillaIDs.LIGHTNING_ORB && assets.lightningOrbFrames.length > 0) {
			mainBm = attachShader(new Bitmap(assets.lightningOrbFrames[0], bodyObj));
			mainBm.setScale(0.95);
		} else if (id == VanillaIDs.MINER && assets.fxMinerFrames.length > 0) {
			// Exact 1:1 miner.prefab: always visible on the Day lawn (no mask hiding!), drills via miner_work.anim (20 FPS)
			mainBm = attachShader(new Bitmap(assets.fxMinerFrames[0], bodyObj));
			mainBm.y = -22;
			mainBm.setScale(1.55);
		} else if (registry.hasVisual(id)) {
			// Wave 2 data-driven 1:1 articulated rig for ALL Ch2-Ch7 contraptions, enemies, bosses, carts, obstacles, pickups, projectiles!
			var useShader = entity.type == EntityTypes.PICKUP ? null : shader;
			rig = registry.createRig(id, bodyObj, useShader);
			if (entity.mainArmor != null && !entity.mainArmor.isDestroyed()) {
				rigArmorId = entity.mainArmor.definition.id.full;
				registry.attachArmor(rig, rigArmorId, useShader);
			}
		} else if (entity.type == EntityTypes.ENEMY) {
			// Safe humanoid fallback if an unknown enemy ID has no visual entry
			buildHumanoidRig(false, false, false);
		}

		// Short-circuit warning icon overlay for shocked contraptions (Frankenstein Shock skill)
		if (entity.type == EntityTypes.PLANT && assets.fxShortCircuited != null) {
			shockIconBm = new Bitmap(assets.fxShortCircuited, root);
			shockIconBm.setPosition(0, -52);
			shockIconBm.setScale(0.56);
			shockIconBm.visible = false;
		}
	}

	/**
	 * Exact 1:1 bone hierarchy from Assets/GameContent/Assets/mvz2/models/bones/humanoid.prefab,
	 * skeleton.prefab, and halloween/ghost.prefab!
	 *   - Zombie: zombie.png parts + legs
	 *   - Skeleton: skeleton.png parts + legs + bow_texture on OuterArm
	 *   - Ghost: inherits bones/skeleton.prefab (skeleton Head + Torso + outstretched Arms),
	 *            disables Legs, adds Tail (ghost_tail.png at +2, +25) & Headwear (ghost_headwear.png at 0, -20)!
	 */
	function buildHumanoidRig(hasFlag:Bool, isSkeleton:Bool, isGhost:Bool):Void {
		isSkeletonRig = isSkeleton && !isGhost;
		isGhostRig = isGhost;
		var headTile = isSkeleton ? assets.skeletonHead : assets.zombieHead;
		var torsoTile = isSkeleton ? assets.skeletonTorso : assets.zombieTorso;
		var legTile = isSkeleton ? assets.skeletonLeg : assets.zombieLeg;
		var armTile = isSkeleton ? assets.skeletonArm : assets.zombieArm;

		zCenter = new Object(bodyObj);
		zCenter.y = isGhost ? -56 : -49;

		// Back layer (ord=0): InnerArm (tracks Body position + bob!)
		var innerArmAnchor = new Object(zCenter);
		innerArmAnchor.setPosition(0, 15);
		zInnerArm = new Object(innerArmAnchor);
		zInnerArm.setPosition(2, -31);
		attachShader(new Bitmap(armTile, zInnerArm));
		if (hasFlag) {
			zFlagBm = attachShader(new Bitmap(assets.flagTile, zInnerArm));
			zFlagBm.setPosition(-30, 3); // Exact Body/InnerArm/ShieldRoot (-0.3, -0.03)
		}

		if (isGhost) {
			// Exact ghost.prefab: Legs disabled; Tail (ghost_tail.png) at (+0.02, -0.25) -> (+2, +25)
			ghostTailBm = attachShader(new Bitmap(assets.ghostTail, zCenter));
			ghostTailBm.setPosition(2, 25);
		} else {
			// Legs (ord=10, 20)
			zInnerLeg = new Object(zCenter);
			zInnerLeg.setPosition(-1, 12);
			attachShader(new Bitmap(legTile, zInnerLeg));

			zOuterLeg = new Object(zCenter);
			zOuterLeg.setPosition(2, 15);
			attachShader(new Bitmap(legTile, zOuterLeg));
		}

		// Torso + Head + Armor/Headwear + OuterArm (ord=30, 40, 45, 60)
		zBodyObj = new Object(zCenter);
		zBodyObj.setPosition(0, 15);
		zTorsoBm = attachShader(new Bitmap(torsoTile, zBodyObj));

		zHeadObj = new Object(zBodyObj);
		zHeadObj.setPosition(0, -35);
		zHeadBm = attachShader(new Bitmap(headTile, zHeadObj));

		if (isGhost) {
			// Exact ghost.prefab Headwear (ghost_headwear.png) at (0, +0.20) -> (0, -20), ord=45
			ghostHeadBm = attachShader(new Bitmap(assets.ghostHeadwear, zHeadObj));
			ghostHeadBm.setPosition(0, -20);
		} else if (entity.mainArmor != null) {
			var frames = entity.mainArmor.definition.id.full == VanillaIDs.IRON_HELMET
				? assets.ironHelmetFrames
				: assets.leatherCapFrames;
			zArmorBm = attachShader(new Bitmap(frames[0], zHeadObj));
			zArmorBm.setPosition(0, -16); // Exact Body/Head/Armor (0, +0.16)
		}

		zOuterArm = new Object(zBodyObj);
		zOuterArm.setPosition(6, -28);
		attachShader(new Bitmap(armTile, zOuterArm));

		if (isSkeleton && !isGhost) {
			// Exact 1:1 bow.prefab attached to OuterArm at (-0.32, 0) -> (-32, 0):
			// Curved wooden bow arc + dynamic stretching bowstring + nocked arrow!
			zBowRoot = new Object(zOuterArm);
			zBowRoot.setPosition(-32, 0);
			zBowGfx = new Graphics(zBowRoot);
			zBowArrowBm = attachShader(new Bitmap(assets.arrow, zBowRoot));
			zBowArrowBm.scaleX = -1.0;
			zBowArrowBm.scaleY = 1.0;
			zBowArrowBm.setPosition(-11, 0);
			drawSkeletonBow(0.0);
		}
	}

	function buildMummyOrNecroRig(isNecro:Bool):Void {
		isMummyRig = !isNecro;
		isNecroRig = isNecro;
		var frames = isNecro ? assets.necromancerFrames : assets.mummyFrames;
		if (frames.length < 5) {
			buildHumanoidRig(false, isNecro, false);
			return;
		}
		var headTile = frames[0];
		var armTile = isNecro ? frames[4] : frames[1];
		var legTile = isNecro ? frames[5] : frames[2];
		var torsoTile = isNecro ? frames[1] : frames[3];

		zCenter = new Object(bodyObj);
		zCenter.y = -49;

		var innerArmAnchor = new Object(zCenter);
		innerArmAnchor.setPosition(0, 15);
		zInnerArm = new Object(innerArmAnchor);
		zInnerArm.setPosition(2, -31);
		attachShader(new Bitmap(armTile, zInnerArm));

		zInnerLeg = new Object(zCenter);
		zInnerLeg.setPosition(-1, 12);
		attachShader(new Bitmap(legTile, zInnerLeg));

		zOuterLeg = new Object(zCenter);
		zOuterLeg.setPosition(2, 15);
		attachShader(new Bitmap(legTile, zOuterLeg));

		zBodyObj = new Object(zCenter);
		zBodyObj.setPosition(0, 15);
		zTorsoBm = attachShader(new Bitmap(torsoTile, zBodyObj));

		zHeadObj = new Object(zBodyObj);
		zHeadObj.setPosition(0, -35);
		zHeadBm = attachShader(new Bitmap(headTile, zHeadObj));

		zOuterArm = new Object(zBodyObj);
		zOuterArm.setPosition(6, -28);
		attachShader(new Bitmap(armTile, zOuterArm));
		if (isNecro && frames.length > 3) {
			var staff = attachShader(new Bitmap(frames[3], zOuterArm));
			staff.setPosition(-30, -18);
		}
	}

	/**
	 * Exact 1:1 Chapter 1 Boss: Frankenstein's Monster articulated rig from frankenstein.prefab!
	 * Preserves exact Unity SortingOrder (0..45) and 100-PPU bone hierarchy across Flesh (Phase 1) & Steel (Phase 2).
	 */
	function buildFrankensteinBossRig():Void {
		isBossRig = true;
		var f = assets.frankensteinFrames;
		if (f.length < 15) {
			buildHumanoidRig(false, false, false);
			return;
		}

		bossRoot = new Object(bodyObj);

		// Order 0..5: Inner Arm (behind legs & torso, mirrors Body position + rotation)
		bossInnerArmBodyMirror = new Object(bossRoot);
		bossInnerArmBodyMirror.setPosition(0, -82);
		bossInnerArmCtrl = new Object(bossInnerArmBodyMirror);
		bossInnerArmCtrl.setPosition(-12, -65);
		bossInnerUpperArm = new Object(bossInnerArmCtrl);
		bossInnerUpperArmBm = attachShader(new Bitmap(f[8], bossInnerUpperArm)); // ord 0
		bossGunBm = attachShader(new Bitmap(f[13], bossInnerUpperArm));          // ord 1
		bossGunBm.setPosition(-32, 0);
		var fireTile = assets.gunFire != null ? assets.gunFire : assets.fxFlash;
		if (fireTile != null) {
			bossGunFireBm = new Bitmap(fireTile, bossInnerUpperArm);             // ord 2
			bossGunFireBm.setPosition(-42, 0);
			bossGunFireBm.blendMode = Add;
			bossGunFireBm.visible = false;
		}
		bossInnerLowerArm = new Object(bossInnerUpperArm);
		bossInnerLowerArm.setPosition(-30, -8);
		bossInnerLowerArmBm = attachShader(new Bitmap(f[7], bossInnerLowerArm)); // ord 5

		// Order 10..15: Inner Leg (LowerLeg drawn before UpperLeg to preserve exact SortingOrder 10 < 15)
		bossInnerUpperLeg = new Object(bossRoot);
		bossInnerUpperLeg.setPosition(-3, -89);
		bossInnerLowerLeg = new Object(bossInnerUpperLeg);
		bossInnerLowerLeg.setPosition(0, 41);
		bossInnerLowerLegBm = attachShader(new Bitmap(f[9], bossInnerLowerLeg)); // ord 10
		bossInnerUpperLegBm = attachShader(new Bitmap(f[4], bossInnerUpperLeg)); // ord 15

		// Order 20..25: Outer Leg (LowerLeg ord 20 < UpperLeg ord 25)
		bossOuterUpperLeg = new Object(bossRoot);
		bossOuterUpperLeg.setPosition(4, -82);
		bossOuterLowerLeg = new Object(bossOuterUpperLeg);
		bossOuterLowerLeg.setPosition(0, 41);
		bossOuterLowerLegBm = attachShader(new Bitmap(f[9], bossOuterLowerLeg)); // ord 20
		bossOuterUpperLegBm = attachShader(new Bitmap(f[4], bossOuterUpperLeg)); // ord 25

		// Order 30..45: Body -> Head -> EyeLight, OuterArmController -> OuterUpperArm -> Missile + OuterLowerArm
		bossBodyObj = new Object(bossRoot);
		bossBodyObj.setPosition(0, -82);
		bossTorsoBm = attachShader(new Bitmap(f[2], bossBodyObj));               // ord 30

		bossHeadObj = new Object(bossBodyObj);
		bossHeadObj.setPosition(0, -72);
		bossHeadBm = attachShader(new Bitmap(f[0], bossHeadObj));                // ord 35
		bossEyeLightBm = new Bitmap(f[6], bossHeadObj);                          // ord 36 (unlit additive cyan glow)
		bossEyeLightBm.setPosition(-13, -20);
		bossEyeLightBm.blendMode = Add;

		bossOuterArmCtrl = new Object(bossBodyObj);
		bossOuterArmCtrl.setPosition(10, -62);
		bossOuterUpperArm = new Object(bossOuterArmCtrl);
		bossOuterUpperArmBm = attachShader(new Bitmap(f[8], bossOuterUpperArm)); // ord 40
		bossMissileBm = attachShader(new Bitmap(f[14], bossOuterUpperArm));      // ord 41
		bossMissileBm.setPosition(-32, 0);
		bossMissileBm.visible = false;
		bossOuterLowerArm = new Object(bossOuterUpperArm);
		bossOuterLowerArm.setPosition(-30, -8);
		bossOuterLowerArmBm = attachShader(new Bitmap(f[7], bossOuterLowerArm)); // ord 45
	}

	public function sync(cameraX:Float, viewHeight:Float, timeSec:Float):Void {
		var id = entity.definition.id.full;

		if (entity.type != EntityTypes.PICKUP) {
			lighting.applyToShader(shader, false);
		}

		shader.colorOffset.set(0, 0, 0, 0);
		shader.burnValue = 0.0;
		shader.grayscale = 0.0;
		shader.hsvOffset.set(0, 0, 0);

		if (entity.isCollected && entity.collectStartPos != null) {
			var t = Math.min(1.0, entity.collectProgress);
			var ease = 1.0 - (1.0 - t) * (1.0 - t);
			var sx = entity.collectStartPos.x - cameraX;
			var sy = viewHeight - (entity.collectStartPos.z + entity.collectStartPos.y);
			var targetX = id == VanillaIDs.STARSHARD ? 44.0 : 58.0;
			var targetY = id == VanillaIDs.STARSHARD ? 558.0 : 42.0;
			root.x = sx + (targetX - sx) * ease;
			root.y = sy + (targetY - sy) * ease - Math.sin(t * Math.PI) * 36;
			bodyObj.y = 0;
			if (shadowBm != null) shadowBm.visible = false;
			if (mainBm != null) mainBm.setScale(0.72 * (1.0 - t * 0.4));
			return;
		}

		var groundElev = entity.groundY;
		var visualY = (entity.ageTicks == 0 && entity.position.y == 0.0 && groundElev != 0.0) ? groundElev : entity.position.y;
		root.x = entity.position.x - cameraX;
		root.y = viewHeight - entity.position.z;
		bodyObj.y = -visualY;
		if (entity.scaleX != 1.0 || entity.scaleY != 1.0) {
			if (id != VanillaIDs.PUNCHTON && id != VanillaIDs.MAGICHEST) {
				bodyObj.scaleX = entity.scaleX;
				bodyObj.scaleY = entity.scaleY;
			}
		} else if (rig != null) {
			bodyObj.scaleX = 1.0;
			bodyObj.scaleY = 1.0;
		}

		// 1:1 Elevation-reactive & Lightmap-reactive Shadow (sits cleanly on sloped Castle roof & terrain groundY!)
		shadowLocalX = 0.0;
		if (shadowBm != null) {
			var showShadow = !(entity.isDead && entity.burned) && !entity.isCollected;
			shadowBm.visible = showShadow;
			if (showShadow) {
				var elev = Math.max(0.0, visualY - groundElev);
				var heightShrink = 1.0 / (1.0 + elev / 150.0);
				var deathFade = (entity.isDead && entity.type != EntityTypes.BOSS) ? Math.max(0.0, 1.0 - entity.deathTicks / 18.0) : 1.0;
				shadowBm.x = shadowInWorldLayer ? root.x : 0.0;
				shadowBm.y = (shadowInWorldLayer ? root.y : 0.0) + baseShadowOffsetY - groundElev;
				shadowBm.scaleX = baseShadowScaleX * Math.abs(entity.scaleX) * heightShrink;
				shadowBm.scaleY = baseShadowScaleY * Math.abs(entity.scaleY) * heightShrink;
				shadowBm.alpha = Math.max(0.0, Math.min(1.0, baseShadowAlpha * heightShrink * deathFade));
			}
		}

		// Brief hurt flash: enemies & Boss flash RED (exact MVZ2/Minecraft hurt tint!), contraptions flash soft white-red
		if (entity.hitFlashTicks > 0) {
			var strength = (entity.hitFlashTicks / 4.0) * 0.55;
			if (EntityTypes.isEnemyType(entity.type)) {
				shader.colorOffset.set(0.85, 0.0, 0.0, strength);
			} else {
				shader.colorOffset.set(0.95, 0.85, 0.85, strength * 0.65);
			}
		}

		// Golden Evocation aura pulse when Starshard ultimate is active
		if (entity.evoked) {
			var gp = 0.35 + 0.25 * Math.sin(timeSec * 22.0);
			shader.colorOffset.set(1.0, 0.85, 0.25, gp);
		}

		if ((id == VanillaIDs.DISPENSER || id == VanillaIDs.SILVENSER) && dispHeadRoot != null) {
			// Exact dispenser_shoot.anim curve (HeadRoot.x: -0.1 -> 0 over 0..0.3s)
			var recoilPx = 0.0;
			if (entity.shootAnimTicks > 0) {
				var clip = assets.unityDb.getAnim("dispenser_shoot");
				var elapsed = (15 - entity.shootAnimTicks) / 30.0;
				if (clip != null) {
					var p = clip.samplePosition("HeadRoot", elapsed);
					if (p != null) recoilPx = p.x * 100.0;
				} else {
					recoilPx = -Math.sin((entity.shootAnimTicks / 15.0) * Math.PI) * 10.0;
				}
			}
			dispHeadRoot.x = recoilPx;
		} else if (id == VanillaIDs.FURNACE && mainBm != null) {
			// FIXED: exact furnace_work.anim loops ONLY frames 1, 2, 3 (never frame 0 unlit)!
			if (assets.furnaceFrames.length >= 4) {
				var litIdx = 1 + (Std.int(timeSec * 8.0) % 3);
				mainBm.tile = assets.furnaceFrames[litIdx];
			}
			if (entity.glowAmount > 0.01) {
				shader.colorOffset.set(1.0, 0.90, 0.55, entity.glowAmount * 0.55);
			}
		} else if (id == VanillaIDs.OBSIDIAN && mainBm != null) {
			// obsidian_0..2 = normal Obsidian (intact / cracked / broken); obsidian_3..5 = Armored Obsidian (Starshard)!
			var dmgPct = 1.0 - (entity.health / Math.max(1.0, entity.maxHealth));
			var stage = Std.int(Math.min(2, Math.floor(dmgPct * 3.0)));
			var baseIdx = (entity.obsidianArmor && assets.obsidianFrames.length >= 6) ? 3 : 0;
			var idx = Std.int(Math.min(assets.obsidianFrames.length - 1, baseIdx + stage));
			mainBm.tile = assets.obsidianFrames[idx];
			if (entity.obsidianArmor) {
				// Subtle cyan enchanted sheen when Obsidian Armor Buff is active
				var sheen = 0.14 + 0.06 * Math.sin(timeSec * 4.0);
				shader.colorOffset.set(0.25, 0.85, 1.0, sheen);
			}
		} else if (id == VanillaIDs.MINE_TNT && tntRiseObj != null) {
			// Exact mine_tnt_hidden / mine_tnt_rise / mine_tnt_idle:
			// Armed (armProgress=1): center at y=67 (half-buried in dirt, upper half + plate visible!)
			// Buried (armProgress=0): +32px deeper underground (completely hidden below mask, only dirt mound visible!)
			var hiddenOffset = (1.0 - entity.armProgress) * 32.0;
			tntRiseObj.y = (72 - 5) + hiddenOffset;

			// Exact 6-frame mine_dirt_0..5 animation
			if (tntDirtBm != null && assets.mineDirtFrames.length > 0) {
				var maxIdx = assets.mineDirtFrames.length - 1;
				var dIdx = entity.isArmed
					? Std.int(Math.min(maxIdx, Math.floor(entity.armProgress * (maxIdx + 0.99))))
					: 0;
				tntDirtBm.tile = assets.mineDirtFrames[dIdx];
			}

			// Armed warning pulse on the pressure plate & TNT
			if (entity.isArmed && entity.armProgress >= 1.0) {
				var pulse = 0.5 + 0.5 * Math.sin(timeSec * 10.0);
				shader.colorOffset.set(1.0, 0.18, 0.08, pulse * 0.28);
			}
		} else if (id == VanillaIDs.SMALL_DISPENSER && mainBm != null) {
			// Small Dispenser stays stationary when firing (no horizontal recoil shift)
			mainBm.x = 0.0;
		} else if (id == VanillaIDs.MOONLIGHT_SENSOR && mainBm != null && assets.moonlightSensorFrames.length > 0) {
			var mIdx = Std.int(Math.min(assets.moonlightSensorFrames.length - 1, Math.floor(entity.armProgress * assets.moonlightSensorFrames.length)));
			mainBm.tile = assets.moonlightSensorFrames[mIdx];
			if (entity.glowAmount > 0.01) {
				shader.colorOffset.set(0.75, 0.85, 1.0, entity.glowAmount * 0.6);
			}
		} else if (id == VanillaIDs.GLOWSTONE && mainBm != null) {
			var shimmer = 0.10 + 0.08 * Math.sin(timeSec * 5.0 + entity.id);
			shader.colorOffset.set(1.0, 0.92, 0.55, shimmer);
		} else if (id == VanillaIDs.TNT && mainBm != null) {
			// Authentic Minecraft TNT fuse swell + rapid white/red flash right before explosion!
			// Charged TNT (Frankenstein Shock): crackling electric cyan-blue overload pulse!
			var p = Math.min(1.0, entity.armProgress);
			var swell = 1.0 + p * p * 0.16;
			mainBm.setScale(swell);
			if (entity.tntCharged) {
				var cPulse = 0.35 + 0.40 * Math.abs(Math.sin(timeSec * 24.0));
				shader.colorOffset.set(0.25, 0.88, 1.0, cPulse);
			} else {
				var flash = (Std.int(timeSec * (8.0 + p * 18.0)) % 2 == 0) ? (0.35 + p * 0.55) : 0.0;
				shader.colorOffset.set(1.0, 0.95 - p * 0.5, 0.90 - p * 0.6, flash);
			}
		} else if (id == VanillaIDs.SOUL_FURNACE && mainBm != null) {
			var cyanPulse = 0.12 + 0.10 * Math.sin(timeSec * 8.0 + entity.id);
			shader.colorOffset.set(0.0, 0.90, 1.0, cyanPulse);
		} else if (id == VanillaIDs.PUNCHTON) {
			syncPunchton();
		} else if (id == VanillaIDs.MAGICHEST) {
			syncMagichest();
		} else if (id == VanillaIDs.FRANKENSTEIN) {
			syncBossRig(timeSec);
		} else if (rig != null) {
			syncRegistryRig(timeSec);
		} else if (entity.type == EntityTypes.ENEMY) {
			syncZombieRig(timeSec);
		} else if ((id == VanillaIDs.REDSTONE || id == VanillaIDs.STARSHARD) && mainBm != null) {
			var bob = Math.sin(timeSec * 5.0 + entity.id) * 3.0;
			mainBm.y = -18 + bob;
			var alpha = (entity.timeout > 0 && entity.timeout < 90)
				? ((Std.int(timeSec * 12) % 2 == 0) ? 0.35 : 1.0)
				: 1.0;
			mainBm.color.set(1.15, 1.0, 1.0, alpha);
		} else if ((id == VanillaIDs.MINECART || id == VanillaIDs.PUMPKIN_CARRIAGE) && mainBm != null) {
			if (entity.isTriggered) {
				mainBm.y = Math.sin(timeSec * 36.0) * 1.5;
			}
		} else if (id == VanillaIDs.SNOWBALL && mainBm != null) {
			mainBm.rotation = timeSec * 12.0;
		} else if (id == VanillaIDs.SOULFIRE_BALL && mainBm != null) {
			mainBm.rotation = timeSec * 10.0;
			shader.colorOffset.set(0.0, 0.85, 1.0, 0.30);
		} else if ((id == "mvz2:bullet" || id == "mvz2:missile") && mainBm != null) {
			// Point bullet/missile cleanly along projected screen velocity (vx, -(vy + vz))
			var dsy = -(entity.velocity.y + entity.velocity.z);
			if (Math.abs(entity.velocity.x) + Math.abs(dsy) > 0.001) {
				mainBm.rotation = Math.atan2(dsy, entity.velocity.x);
			}
			if (id == "mvz2:missile") {
				var mp = 0.12 + 0.10 * Math.sin(timeSec * 22.0);
				shader.colorOffset.set(1.0, 0.50, 0.20, mp);
			}
		} else if (id == VanillaIDs.LIGHTNING_ORB && mainBm != null && assets.lightningOrbFrames.length > 0) {
			var lIdx = Std.int(timeSec * 16.0) % assets.lightningOrbFrames.length;
			mainBm.tile = assets.lightningOrbFrames[lIdx];
			shader.colorOffset.set(0.35, 0.85, 1.0, 0.35);
		} else if (id == VanillaIDs.MINER && mainBm != null && assets.fxMinerFrames.length > 0) {
			// Exact 1:1 Miner.cs + miner_work.anim (20 FPS when Open/Day) & miner_idle.anim (frame 0 when closed)
			if (entity.minerVisible > 0.5) {
				var fIdx = Std.int(timeSec * 20.0) % assets.fxMinerFrames.length;
				mainBm.tile = assets.fxMinerFrames[fIdx];
				mainBm.y = -22 + Math.sin(timeSec * 28.0) * 1.0;
			} else {
				mainBm.tile = assets.fxMinerFrames[0];
				mainBm.y = -22;
			}
		}

		// Short-circuited contraption overlay (Frankenstein Shock skill)
		if (shockIconBm != null) {
			var shocked = !entity.isDead && entity.shockedTicks > 0;
			shockIconBm.visible = shocked;
			if (shocked) {
				shockIconBm.y = -52.0 + Math.sin(timeSec * 10.0 + entity.id) * 3.0;
				bodyObj.x = Math.sin(timeSec * 48.0 + entity.id) * 1.6;
				if (entity.hitFlashTicks <= 0) {
					shader.colorOffset.set(0.35, 0.85, 1.0, 0.25 + 0.15 * Math.sin(timeSec * 22.0));
				}
			} else {
				bodyObj.x = 0.0;
			}
		}

		// Wave 2 Ch2-Ch7 status visual overlays & tints (chilled, frozen, asleep, petrified, charmed, shield, hurtFlash)
		var chilled = entity.chilledTicks > 0;
		var frozen = entity.frozenTicks > 0;
		var asleep = entity.sleepTicks > 0;
		var petrified = entity.petrifiedTicks > 0;
		var charmed = entity.charmed;
		var shieldRatio = entity.shieldArmorMax > 0.0 ? Math.max(0.0, Math.min(1.0, entity.shieldArmor / entity.shieldArmorMax)) : 0.0;
		var hurtFlash = entity.hitFlashTicks > 0 ? Math.min(1.0, entity.hitFlashTicks / 4.0) : 0.0;
		var anyStatus = chilled || frozen || asleep || petrified || charmed || shieldRatio > 0.01;
		if (rig != null) {
			registry.applyRigStatus(rig, chilled, frozen, asleep, petrified, charmed, shieldRatio, hurtFlash, timeSec);
		} else if (anyStatus) {
			registry.applyVisualStatus(bodyObj, chilled, frozen, asleep, petrified, charmed, shieldRatio, 0.0);
			hadWave1Status = true;
		} else if (hadWave1Status) {
			registry.applyVisualStatus(bodyObj, false, false, false, false, false, 0.0, 0.0);
			hadWave1Status = false;
		}

		drawHpBar();
	}

	function syncRegistryRig(timeSec:Float):Void {
		if (rig == null) return;
		var dt = lastSyncTimeSec >= 0.0 ? Math.max(0.0, Math.min(0.1, timeSec - lastSyncTimeSec)) : (1.0 / 60.0);
		lastSyncTimeSec = timeSec;

		// Optional explicit boss animation clip requested by Wave 3 boss logic via Entity.customData
		if (rig.bossKey != null) {
			var reqClip = entity.getStr("bossAnim", "");
			if (reqClip.length > 0) {
				var reqLoop = entity.getBool("bossAnimLoop", true);
				var reqSpeed = entity.getNum("bossAnimSpeed", 1.0);
				rig.playBossAnim(rig.bossKey, reqClip, reqLoop, reqSpeed > 0.01 ? reqSpeed : 1.0);
			}
		}

		// Sync dynamic armor attachment/destruction for armored enemies
		var wantArmor = (entity.mainArmor != null && !entity.mainArmor.isDestroyed()) ? entity.mainArmor.definition.id.full : "";
		if (wantArmor != rigArmorId) {
			rigArmorId = wantArmor;
			registry.attachArmor(rig, wantArmor, entity.type == EntityTypes.PICKUP ? null : shader);
		}

		var stateKind = if (entity.isDead || entity.state == Entity.STATE_DEAD) "dead"
			else if (entity.state == Entity.STATE_MELEE_ATTACK || entity.state == Entity.STATE_RANGED_ATTACK || entity.shootAnimTicks > 0) "attack"
			else if (entity.state == Entity.STATE_WALK || Math.abs(entity.velocity.x) > 0.05 || Math.abs(entity.velocity.z) > 0.05) "walk"
			else "idle";

		var isMoving = (stateKind == "walk") || entity.isTriggered;
		var isAttacking = (stateKind == "attack");
		var facingRight = !entity.faceLeft;

		// Velocity-aligned rotation for Ch2-Ch7 projectiles
		if (entity.type == EntityTypes.PROJECTILE) {
			var dsy = -(entity.velocity.y + entity.velocity.z);
			if (Math.abs(entity.velocity.x) + Math.abs(dsy) > 0.01) {
				rig.root.rotation = Math.atan2(dsy, entity.velocity.x);
			}
		} else {
			rig.root.rotation = 0.0;
		}

		// Burn dissolve or death fade for non-boss registry entities
		if (entity.isDead && entity.type != EntityTypes.BOSS) {
			if (entity.burned) {
				var burnT = Math.min(1.0, entity.deathTicks / 26.0);
				shader.burnValue = burnT;
				shader.colorOffset.set(-0.4, -0.4, -0.4, Math.min(1.0, burnT * 1.8));
			} else {
				bodyObj.alpha = Math.max(0.0, 1.0 - Math.max(0.0, (entity.deathTicks - 8) / 14.0));
			}
		} else if (entity.type == EntityTypes.PICKUP && entity.timeout > 0 && entity.timeout < 90) {
			bodyObj.alpha = (Std.int(timeSec * 12) % 2 == 0) ? 0.35 : 1.0;
		} else {
			bodyObj.alpha = 1.0;
		}

		rig.update(dt, timeSec, stateKind, isMoving, isAttacking, facingRight);
	}

	function syncPunchton():Void {
		var extension = entity.armProgress;
		bodyObj.scaleX = entity.getFacingX();
		punchArm.width = extension;
		punchArm.visible = extension >= 1.0;
		punchHeadBm.x = 16 + extension;
		var progress = PunchtonBehaviour.getRepairProgress(entity);
		punchHeadBm.setScale(progress);
		var tint = entity.state == PunchtonBehaviour.BROKEN ? 0.5 : 1.0;
		mainBm.color.set(tint, tint, tint, 1);
		punchArm.color.set(tint, tint, tint, 1);
		punchCoverBm.color.set(tint, tint, tint, 1);
	}

	function syncMagichest():Void {
		var facing = entity.getFacingX();
		bodyObj.scaleX = facing;
		var lidFrame = Std.int(Math.round(entity.armProgress * 5));
		chestLidBm.tile = assets.magichestFrames[2 + lidFrame];
		var source:Null<Vec3> = entity.getField("swallowFlashSource");
		chestFlashBm.visible = source != null && entity.state == MagichestBehaviour.SWALLOWING;
		if (chestFlashBm.visible) {
			var progress = MagichestBehaviour.getSwallowProgress(entity);
			var startX = (source.x - entity.position.x) * facing;
			var startY = entity.position.y + entity.position.z - source.y - source.z;
			chestFlashBm.x = startX + (7 - startX) * progress;
			chestFlashBm.y = startY + (-20 - startY) * progress;
			chestFlashBm.setScale(1.0 - 0.8 * progress);
			chestFlashBm.alpha = 1.0 - progress;
		}
	}

	static inline final DEG2RAD:Float = 0.017453292519943295;

	function applyBossClip(clipName:String, t:Float):Void {
		var clip = assets.unityDb.getAnim(clipName);

		// Default resting stand pose from frankenstein.prefab (Unity Y-up meters & CCW deg)
		var bodyX = 0.0;
		var bodyY = -82.0;
		var bodyRot = -10.0 * DEG2RAD;
		var headX = 0.0;
		var headY = -72.0;
		var headRot = 10.0 * DEG2RAD;
		var inUpArmX = 0.0;
		var inUpArmY = 0.0;
		var inUpArmRot = -80.0 * DEG2RAD;
		var inLowArmRot = 50.0 * DEG2RAD;
		var outUpArmX = 0.0;
		var outUpArmY = 0.0;
		var outUpArmRot = -100.0 * DEG2RAD;
		var outLowArmRot = 15.0 * DEG2RAD;
		var inUpLegX = -3.0;
		var inUpLegY = -89.0;
		var inUpLegRot = 25.0 * DEG2RAD;
		var inLowLegRot = -25.0 * DEG2RAD;
		var outUpLegX = 4.0;
		var outUpLegY = -82.0;
		var outUpLegRot = -10.0 * DEG2RAD;
		var outLowLegRot = 10.0 * DEG2RAD;

		if (clip != null) {
			var p = clip.samplePosition("Main/Body", t);
			if (p != null) { bodyX = p.x * 100.0; bodyY = -p.y * 100.0; }
			p = clip.samplePosition("Main/InnerUpperLeg", t);
			if (p != null) { inUpLegX = p.x * 100.0; inUpLegY = -p.y * 100.0; }
			p = clip.samplePosition("Main/OuterUpperLeg", t);
			if (p != null) { outUpLegX = p.x * 100.0; outUpLegY = -p.y * 100.0; }
			p = clip.samplePosition("Main/Body/Head", t);
			if (p != null) { headX = p.x * 100.0; headY = -p.y * 100.0; }
			p = clip.samplePosition("InnerUpperArm", t);
			if (p != null) { inUpArmX = p.x * 100.0; inUpArmY = -p.y * 100.0; }
			p = clip.samplePosition("OuterUpperArm", t);
			if (p != null) { outUpArmX = p.x * 100.0; outUpArmY = -p.y * 100.0; }

			var e = clip.sampleEuler("Main/Body", t);
			if (e != null) bodyRot = -e.z * DEG2RAD;
			e = clip.sampleEuler("Main/Body/Head", t);
			if (e != null) headRot = -e.z * DEG2RAD;
			e = clip.sampleEuler("InnerUpperArm", t);
			if (e != null) inUpArmRot = -e.z * DEG2RAD;
			e = clip.sampleEuler("InnerLowerArm", t);
			if (e != null) inLowArmRot = -e.z * DEG2RAD;
			e = clip.sampleEuler("OuterUpperArm", t);
			if (e != null) outUpArmRot = -e.z * DEG2RAD;
			e = clip.sampleEuler("OuterLowerArm", t);
			if (e != null) outLowArmRot = -e.z * DEG2RAD;
			e = clip.sampleEuler("Main/InnerUpperLeg", t);
			if (e != null) inUpLegRot = -e.z * DEG2RAD;
			e = clip.sampleEuler("InnerLowerLeg", t);
			if (e != null) inLowLegRot = -e.z * DEG2RAD;
			e = clip.sampleEuler("Main/OuterUpperLeg", t);
			if (e != null) outUpLegRot = -e.z * DEG2RAD;
			e = clip.sampleEuler("OuterLowerLeg", t);
			if (e != null) outLowLegRot = -e.z * DEG2RAD;

			if (shadowBm != null) {
				var shOx = clip.sampleFloat("", "shadowOffset.x", t);
				if (shOx != null) {
					shadowLocalX = shOx * 100.0 * (entity.faceLeft ? 1.0 : -1.0);
					shadowBm.x = (shadowInWorldLayer ? root.x : 0.0) + shadowLocalX;
				}
				var shSx = clip.sampleFloat("", "shadowScale.x", t);
				if (shSx != null) shadowBm.scaleX = shSx;
			}
		}

		if (bossBodyObj != null) {
			bossBodyObj.setPosition(bodyX, bodyY);
			bossBodyObj.rotation = bodyRot;
		}
		if (bossInnerArmBodyMirror != null) {
			bossInnerArmBodyMirror.setPosition(bodyX, bodyY);
			bossInnerArmBodyMirror.rotation = bodyRot;
		}
		if (bossHeadObj != null) {
			bossHeadObj.setPosition(headX, headY);
			bossHeadObj.rotation = headRot;
		}
		if (bossInnerArmCtrl != null) bossInnerArmCtrl.rotation = 0.0;
		if (bossOuterArmCtrl != null) bossOuterArmCtrl.rotation = 0.0;
		if (bossInnerUpperArm != null) {
			bossInnerUpperArm.setPosition(inUpArmX, inUpArmY);
			bossInnerUpperArm.rotation = inUpArmRot;
		}
		if (bossInnerLowerArm != null) bossInnerLowerArm.rotation = inLowArmRot;
		if (bossOuterUpperArm != null) {
			bossOuterUpperArm.setPosition(outUpArmX, outUpArmY);
			bossOuterUpperArm.rotation = outUpArmRot;
		}
		if (bossOuterLowerArm != null) bossOuterLowerArm.rotation = outLowArmRot;
		if (bossInnerUpperLeg != null) {
			bossInnerUpperLeg.setPosition(inUpLegX, inUpLegY);
			bossInnerUpperLeg.rotation = inUpLegRot;
		}
		if (bossInnerLowerLeg != null) bossInnerLowerLeg.rotation = inLowLegRot;
		if (bossOuterUpperLeg != null) {
			bossOuterUpperLeg.setPosition(outUpLegX, outUpLegY);
			bossOuterUpperLeg.rotation = outUpLegRot;
		}
		if (bossOuterLowerLeg != null) bossOuterLowerLeg.rotation = outLowLegRot;
	}

	function syncBossRig(timeSec:Float):Void {
		if (bossRoot == null || bossBodyObj == null) return;
		var f = assets.frankensteinFrames;
		var steel = entity.obsidianArmor;

		// 1. Swap all Flesh (Phase 1) <-> Steel (Phase 2) limbs 1:1 with frankenstein.prefab SpriteSwitchers
		if (f.length >= 15) {
			if (bossHeadBm != null) bossHeadBm.tile = steel ? f[1] : f[0];
			if (bossTorsoBm != null) bossTorsoBm.tile = steel ? f[3] : f[2];
			if (bossInnerUpperLegBm != null) bossInnerUpperLegBm.tile = steel ? f[5] : f[4];
			if (bossOuterUpperLegBm != null) bossOuterUpperLegBm.tile = steel ? f[5] : f[4];
			if (bossInnerLowerLegBm != null) bossInnerLowerLegBm.tile = steel ? f[10] : f[9];
			if (bossOuterLowerLegBm != null) bossOuterLowerLegBm.tile = steel ? f[10] : f[9];
			if (bossInnerUpperArmBm != null) bossInnerUpperArmBm.tile = steel ? f[12] : f[8];
			if (bossOuterUpperArmBm != null) bossOuterUpperArmBm.tile = steel ? f[12] : f[8];
			if (bossInnerLowerArmBm != null) bossInnerLowerArmBm.tile = steel ? f[11] : f[7];
			if (bossOuterLowerArmBm != null) bossOuterLowerArmBm.tile = steel ? f[11] : f[7];
		}

		// Detect landing transition (JUMP -> IDLE) to play frankenstein_land.anim knee compression!
		if (bossPrevState == Entity.STATE_BOSS_JUMP && entity.state == Entity.STATE_IDLE) {
			bossLandUntilSec = timeSec + 0.34;
		}
		bossPrevState = entity.state;

		bossRoot.scaleX = entity.faceLeft ? 1.0 : -1.0;
		bossRoot.setPosition(0, 0);
		bodyObj.rotation = 0.0;
		bodyObj.alpha = 1.0;

		if (bossHeadObj != null) bossHeadObj.visible = !entity.bossHeadDropped;
		if (bossMissileBm != null) bossMissileBm.visible = entity.bossMissileVisible;
		if (bossGunFireBm != null) {
			var flashOn = entity.bossGunFlashTicks > 0 && !entity.isDead;
			bossGunFireBm.visible = flashOn;
			if (flashOn) {
				bossGunFireBm.setScale(0.9 + Math.random() * 0.35);
			}
		}

		var stateSec = entity.bossStateTicks / 30.0;
		var sub = entity.bossSubState;

		// 2. Drive exact Unity AnimationClip curves per Boss state & substate
		if (entity.isDead || entity.state == Entity.STATE_DEAD) {
			if (sub == 0) {
				applyBossClip("frankenstein_die_stand", stateSec);
				// High-voltage electrocution tremor while standing before head blows off!
				bossRoot.x = Math.sin(timeSec * 58.0) * 3.0;
				bossRoot.y = Math.cos(timeSec * 46.0) * 1.6;
				var sparkGlow = 0.22 + 0.20 * Math.abs(Math.sin(timeSec * 28.0));
				shader.colorOffset.set(0.45, 0.88, 1.0, sparkGlow);
			} else {
				applyBossClip("frankenstein_die_head_drop", stateSec);
				if (bossHeadObj != null) bossHeadObj.visible = false;
				// Escalating overload tremor & critical flash right up to final 120t explosion!
				var crit = Math.min(1.0, stateSec / 4.0);
				bossRoot.x = Math.sin(timeSec * (45.0 + crit * 40.0)) * (2.0 + crit * 4.5);
				var pulse = Math.abs(Math.sin(timeSec * (14.0 + crit * 24.0)));
				shader.colorOffset.set(1.0, 0.55 + (1.0 - crit) * 0.4, 0.35 + (1.0 - crit) * 0.65, (0.20 + crit * 0.65) * pulse);
			}
		} else {
			switch (entity.state) {
				case Entity.STATE_BOSS_WAKING:
					if (sub == 0) {
						applyBossClip("frankenstein_awake", stateSec);
					} else if (sub == 1) {
						applyBossClip("frankenstein_laugh", timeSec);
					} else {
						applyBossClip("frankenstein_standup", stateSec);
					}
					if (steel && entity.hitFlashTicks <= 0) {
						var awakenGlow = Math.max(0.0, 0.55 - stateSec * 0.14);
						shader.colorOffset.set(0.45, 0.88, 1.0, awakenGlow);
					}
				case Entity.STATE_BOSS_FAINT:
					applyBossClip("frankenstein_faint", stateSec);
					if (shadowBm != null && stateSec > 0.4) {
						shadowLocalX = -32.0 * (entity.faceLeft ? 1.0 : -1.0);
						shadowBm.x = (shadowInWorldLayer ? root.x : 0.0) + shadowLocalX;
						shadowBm.scaleX = 2.2;
					}
					// If about to transform into Steel Phase (<=50% HP, not yet steel), pulse electric charge!
					if (!steel && entity.health <= entity.maxHealth * 0.5 && entity.hitFlashTicks <= 0) {
						var charge = Math.min(1.0, stateSec / 2.0);
						var p = 0.5 + 0.5 * Math.sin(timeSec * (12.0 + charge * 20.0));
						shader.colorOffset.set(0.35, 0.85, 1.0, charge * 0.55 * p);
					}
				case Entity.STATE_BOSS_JUMP:
					if (sub == 0) {
						applyBossClip("frankenstein_jump", stateSec);
					} else {
						applyBossClip("frankenstein_jump", 0.75);
						// Airborne dynamic extension & electric jump trail glow
						if (bossInnerUpperLeg != null) bossInnerUpperLeg.rotation = 18.0 * DEG2RAD;
						if (bossInnerLowerLeg != null) bossInnerLowerLeg.rotation = -8.0 * DEG2RAD;
						if (bossOuterUpperLeg != null) bossOuterUpperLeg.rotation = -22.0 * DEG2RAD;
						if (bossOuterLowerLeg != null) bossOuterLowerLeg.rotation = 28.0 * DEG2RAD;
						if (entity.hitFlashTicks <= 0) {
							shader.colorOffset.set(0.40, 0.88, 1.0, 0.25);
						}
					}
				case Entity.STATE_BOSS_GUN:
					applyBossClip("frankenstein_shoot", 0.0);
					if (bossInnerArmCtrl != null) {
						bossInnerArmCtrl.rotation = (entity.bossGunAngle - 180.0) * DEG2RAD;
					}
					if (sub == 1 && bossInnerUpperArm != null) {
						bossInnerUpperArm.x = (entity.bossGunFlashTicks > 0 ? 3.5 : 0.0);
					}
				case Entity.STATE_BOSS_MISSILE:
					if (sub == 0) {
						applyBossClip("frankenstein_fire", 0.0);
						if (bossOuterArmCtrl != null) {
							bossOuterArmCtrl.rotation = (entity.bossMissileAngle - 180.0) * DEG2RAD;
						}
					} else {
						applyBossClip("frankenstein_missile_fired", stateSec);
					}
				case Entity.STATE_BOSS_PUNCH:
					if (sub == 0) {
						applyBossClip("frankenstein_punch", stateSec);
						if (entity.hitFlashTicks <= 0) {
							var wp = Math.min(1.0, stateSec);
							shader.colorOffset.set(0.45, 0.90, 1.0, wp * 0.35);
						}
					} else if (sub == 1) {
						applyBossClip("frankenstein_punched", 0.0);
					} else {
						applyBossClip("frankenstein_after_punch", stateSec);
					}
				case Entity.STATE_BOSS_SHOCK:
					applyBossClip("frankenstein_shock", 0.0);
					if (entity.hitFlashTicks <= 0) {
						var sp = 0.26 + 0.24 * Math.abs(Math.sin(timeSec * 24.0));
						shader.colorOffset.set(0.30, 0.85, 1.0, sp);
					}
				default:
					if (timeSec < bossLandUntilSec) {
						var lt = 0.34 - (bossLandUntilSec - timeSec);
						applyBossClip("frankenstein_land", lt);
					} else {
						applyBossClip("frankenstein_stand", timeSec);
					}
			}

			// Subtle metallic electric sheen during Steel Phase when not overridden by hit flash
			if (steel && entity.hitFlashTicks <= 0 && shader.colorOffset.a < 0.12) {
				shader.colorOffset.set(0.32, 0.78, 1.0, 0.12 + 0.07 * Math.sin(timeSec * 8.0));
			}
		}

		// 3. EyeLight blink curve (exact frankenstein_eyelight_stable / unstable!)
		if (bossEyeLightBm != null) {
			if (entity.bossHeadDropped || (entity.isDead && sub >= 1)) {
				bossEyeLightBm.visible = false;
			} else {
				var eyeClip = assets.unityDb.getAnim(entity.bossEyeStable ? "frankenstein_eyelight_stable" : "frankenstein_eyelight_unstable");
				if (eyeClip != null) {
					var v = eyeClip.sampleFloat("EyeLight", "m_IsActive", timeSec);
					bossEyeLightBm.visible = (v != null ? v > 0.5 : true);
				} else {
					bossEyeLightBm.visible = entity.bossEyeStable ? true : (Std.int(timeSec * 14.0) % 2 == 0);
				}
				if (bossEyeLightBm.visible) {
					var bright = steel ? 1.35 : 1.0;
					bossEyeLightBm.color.set(0.55 * bright, 0.95 * bright, 1.0 * bright, 1.0);
				}
			}
		}
	}

	function syncZombieRig(timeSec:Float):Void {
		if (zCenter == null || zBodyObj == null) return;

		if (entity.isDead) {
			if (isGhostRig) {
				// Ghost death animation: rises smoothly into the air and dissipates into ether!
				var t = Math.min(1.0, entity.deathTicks / 24.0);
				zCenter.y = -56.0 - t * 44.0;
				bodyObj.alpha = Math.max(0.0, 1.0 - t);
				return;
			}
			if (entity.burned) {
				// 1:1 burn.hlsl fire-edge dissolve on MineTNT/TNT-blasted enemies
				var burnT = Math.min(1.0, entity.deathTicks / 26.0);
				shader.burnValue = burnT;
				shader.colorOffset.set(-0.4, -0.4, -0.4, Math.min(1.0, burnT * 1.8));
				if (zHeadObj != null) zHeadObj.visible = false;
			} else {
				// Exact humanoid_die.anim: Root euler Z 0 -> -90 deg over 0.5s (Heaps Y-down -> +90 deg falling backward)
				var dieClip = assets.unityDb.getAnim("humanoid_die");
				var elapsed = entity.deathTicks / 30.0;
				var deg = 90.0 * Math.min(1.0, elapsed / 0.5);
				if (dieClip != null) {
					var e = dieClip.sampleEuler("Root", elapsed);
					if (e != null) deg = -e.z;
				}
				bodyObj.rotation = deg * Math.PI / 180.0;
				bodyObj.alpha = 1.0 - Math.max(0.0, (entity.deathTicks - 10) / 12.0);
				if (zHeadObj != null) zHeadObj.visible = false; // Head/Skull popped off via GoreParticles!
				// Skeleton death scatter: splay limbs & drop bow as ribcage collapses!
				if (isSkeletonRig) {
					var splay = Math.min(1.0, elapsed / 0.35);
					if (zInnerArm != null) zInnerArm.rotation = -1.2 * splay;
					if (zOuterArm != null) zOuterArm.rotation = 1.4 * splay;
					if (zInnerLeg != null) zInnerLeg.rotation = -0.7 * splay;
					if (zOuterLeg != null) zOuterLeg.rotation = 0.8 * splay;
				}
			}
			return;
		}

		// Swap intact torso -> damaged torn torso when HP < 50%
		if (zTorsoBm != null) {
			var dmgd = entity.health < entity.maxHealth * 0.5;
			if (isSkeletonRig || isGhostRig) {
				zTorsoBm.tile = dmgd ? assets.skeletonTorsoDamaged : assets.skeletonTorso;
			} else if (isMummyRig && assets.mummyFrames.length >= 5) {
				zTorsoBm.tile = dmgd ? assets.mummyFrames[4] : assets.mummyFrames[3];
			} else if (isNecroRig && assets.necromancerFrames.length >= 3) {
				zTorsoBm.tile = dmgd ? assets.necromancerFrames[2] : assets.necromancerFrames[1];
			} else {
				zTorsoBm.tile = dmgd ? assets.zombieTorsoDamaged : assets.zombieTorso;
			}
		}

		if (isGhostRig) {
			// Ghost hover bob + wispy tail sway + illumination visibility!
			var hover = Math.sin(timeSec * 4.5 + entity.id) * 5.0;
			zCenter.y = -56.0 + hover;
			if (ghostTailBm != null) {
				ghostTailBm.rotation = Math.sin(timeSec * 6.5 + entity.id) * 0.14;
			}
			var lit = entity.level.isIlluminated(entity);
			bodyObj.alpha = lit ? 0.94 : 0.44;
			if (!lit && entity.hitFlashTicks <= 0) {
				shader.colorOffset.set(0.30, 0.65, 0.95, 0.22);
			}
		}

		var walking = (entity.state == Entity.STATE_WALK);
		var biting = (entity.state == Entity.STATE_MELEE_ATTACK);
		var shooting = (entity.state == Entity.STATE_RANGED_ATTACK);
		var speed = entity.getSpeed();
		var animT = timeSec * speed + entity.id * 0.37;

		// 1. Legs: evaluate exact exported humanoid_legs_walk.anim (InnerLeg & OuterLeg)
		var inLegRad = 0.0;
		var outLegRad = 0.0;
		var bob = 0.0;
		if (walking) {
			var walkClip = assets.unityDb.getAnim("humanoid_legs_walk");
			if (walkClip != null) {
				var eIn = walkClip.sampleEuler("InnerLeg", animT);
				var eOut = walkClip.sampleEuler("OuterLeg", animT);
				if (eIn != null) inLegRad = -eIn.z * Math.PI / 180.0;
				if (eOut != null) outLegRad = -eOut.z * Math.PI / 180.0;
			} else {
				inLegRad = Math.sin(animT * Math.PI * 2) * 0.43;
				outLegRad = -inLegRad;
			}
			bob = Math.abs(Math.sin(animT * Math.PI * 2)) * 2.2;
		}
		if (zInnerLeg != null) zInnerLeg.rotation = inLegRad;
		if (zOuterLeg != null) zOuterLeg.rotation = outLegRad;

		// 2. Arms: steady forward aim during Skeleton STATE_RANGED_ATTACK; otherwise humanoid_arm_attack / idle
		var inArmRad = 0.0;
		var outArmRad = 0.0;
		if (!shooting) {
			var armClip = assets.unityDb.getAnim(biting ? "humanoid_arm_attack" : "humanoid_arm_idle");
			if (armClip != null) {
				var eIn = armClip.sampleEuler("InnerArm", animT);
				var eOut = armClip.sampleEuler("OuterArm", animT);
				if (eIn != null) inArmRad = -eIn.z * Math.PI / 180.0;
				if (eOut != null) outArmRad = -eOut.z * Math.PI / 180.0;
			}
		}
		if (zInnerArm != null) {
			zInnerArm.rotation = inArmRad;
			zInnerArm.x = 2.0 + (isSkeletonRig ? entity.bowBlend * 10.0 : 0.0);
			zInnerArm.parent.y = 15 - bob;
		}
		if (zFlagBm != null && assets.flagFrames.length > 1) {
			zFlagBm.tile = assets.flagFrames[Std.int(timeSec * 5.0 + entity.id) % assets.flagFrames.length];
		}
		if (zOuterArm != null) zOuterArm.rotation = outArmRad;

		// 2b. Exact 1:1 Skeleton Bow bend + string pull + nocked arrow animation (bow.prefab + skeleton_bow_pull.anim)!
		if (isSkeletonRig && zBowGfx != null) {
			drawSkeletonBow(entity.bowBlend);
			if (zBowArrowBm != null) {
				zBowArrowBm.visible = entity.bowArrowVisible;
				zBowArrowBm.x = -11.0 * (1.0 - entity.bowBlend);
			}
		}

		// 3. Body bob & Head orientation (steady head when digging or aiming bow — no wobble!)
		zBodyObj.y = 15 - bob;
		if (zHeadObj != null) {
			zHeadObj.rotation = (biting || shooting) ? 0.0 : Math.sin(animT * Math.PI) * 0.03;
		}

		// 4. Armor damage stage (3 states: leather_cap_0..2 / iron_helmet_0..2)
		if (zArmorBm != null) {
			if (entity.mainArmor == null || entity.mainArmor.isDestroyed()) {
				zArmorBm.visible = false;
			} else {
				zArmorBm.visible = true;
				var frames = entity.mainArmor.definition.id.full == VanillaIDs.IRON_HELMET
					? assets.ironHelmetFrames
					: assets.leatherCapFrames;
				zArmorBm.tile = frames[entity.mainArmor.getDamageStage()];
			}
		}
	}

	/** Draws exact 9-point curved bow + stretching bowstring from bow.prefab & skeleton_bow_pull.anim */
	function drawSkeletonBow(blend:Float):Void {
		if (zBowGfx == null) return;
		var b = Math.max(0.0, Math.min(1.0, blend));
		var q = Std.int(Math.round(b * 60.0));
		if (q == lastBowBlendQ) return;
		lastBowBlendQ = q;
		zBowGfx.clear();
		var bowSx = 1.0 + 0.2 * b;  // skeleton_bow_idle (1.0) -> skeleton_bow_pull (1.2)
		var bowSy = 1.0 - 0.1 * b;  // skeleton_bow_idle (1.0) -> skeleton_bow_pull (0.9)

		// 1. Bowstring (exact String LineRenderer: top tip -> pulled nock -> bottom tip)
		var tipX = -5.0 + 10.0 * bowSx;
		var tipY = 16.0 * bowSy;
		var nockX = (5.0 + 1.0 * b) + 11.0 * b;
		zBowGfx.lineStyle(1.6, 0xDCDCDC, 0.92);
		zBowGfx.moveTo(tipX, -tipY);
		zBowGfx.lineTo(nockX, 0);
		zBowGfx.lineTo(tipX, tipY);

		// 2. Curved wooden bow limbs (exact 9 points from bow.prefab!)
		var pts = [
			{x: 10.0, y: -16.0},
			{x: 5.0, y: -12.0},
			{x: 2.0, y: -8.0},
			{x: 0.0, y: -4.0},
			{x: 0.0, y: 0.0},
			{x: 0.0, y: 4.0},
			{x: 2.0, y: 8.0},
			{x: 5.0, y: 12.0},
			{x: 10.0, y: 16.0}
		];
		// Dark outline + warm wood limbs
		zBowGfx.lineStyle(4.2, 0x22140A, 1.0);
		zBowGfx.moveTo(-5.0 + pts[0].x * bowSx, pts[0].y * bowSy);
		for (i in 1...pts.length) {
			zBowGfx.lineTo(-5.0 + pts[i].x * bowSx, pts[i].y * bowSy);
		}
		zBowGfx.lineStyle(2.6, 0x7A4B20, 1.0);
		zBowGfx.moveTo(-5.0 + pts[0].x * bowSx, pts[0].y * bowSy);
		for (i in 1...pts.length) {
			zBowGfx.lineTo(-5.0 + pts[i].x * bowSx, pts[i].y * bowSy);
		}
		// Metal gray center grip (matching bow_texture.png middle silver band!)
		zBowGfx.lineStyle(3.2, 0xB8B8B8, 1.0);
		zBowGfx.moveTo(-5.0, -4.0 * bowSy);
		zBowGfx.lineTo(-5.0, 4.0 * bowSy);
	}

	function drawHpBar():Void {
		if (entity.isDead || (entity.type != EntityTypes.ENEMY && entity.type != EntityTypes.PLANT)) {
			if (lastHpVis) {
				hpBar.clear();
				hpBar.visible = false;
				lastHpVis = false;
			}
			return;
		}

		var trigRing = entity.type == EntityTypes.PLANT && entity.level.isTriggerMode && entity.triggerReady && entity.triggerCooldown <= 0;
		var showBody = entity.health < entity.maxHealth || entity.obsidianArmor;
		var hasArmor = entity.mainArmor != null && !entity.mainArmor.isDestroyed();
		var showArmor = hasArmor && entity.mainArmor.health < entity.mainArmor.maxHealth;
		var showShield = entity.shieldArmor > 0.0 && entity.shieldArmorMax > 0.0;
		var needDraw = trigRing || showBody || showArmor || showShield;

		if (!needDraw) {
			if (lastHpVis) {
				hpBar.clear();
				hpBar.visible = false;
				lastHpVis = false;
			}
			return;
		}

		var ratio = Math.max(0.0, Math.min(1.0, entity.health / Math.max(1.0, entity.maxHealth)));
		var hpQ = Std.int(Math.round(ratio * 100.0));
		var arQ = hasArmor ? Std.int(Math.round(Math.max(0.0, Math.min(1.0, entity.mainArmor.health / Math.max(1.0, entity.mainArmor.maxHealth))) * 100.0)) : -1;
		var shQ = showShield ? Std.int(Math.round(Math.max(0.0, Math.min(1.0, entity.shieldArmor / Math.max(1.0, entity.shieldArmorMax))) * 100.0)) : -1;
		var elevQ = Std.int(Math.round(entity.groundY));

		if (lastHpVis && hpQ == lastHpQ && arQ == lastArmorQ && shQ == lastShieldQ && trigRing == lastTrigRing && elevQ == lastHpElevQ && entity.obsidianArmor == lastHpObsidian) {
			return;
		}
		lastHpVis = true;
		lastHpQ = hpQ;
		lastArmorQ = arQ;
		lastShieldQ = shQ;
		lastTrigRing = trigRing;
		lastHpElevQ = elevQ;
		lastHpObsidian = entity.obsidianArmor;

		hpBar.visible = true;
		hpBar.clear();

		var yOff = -entity.groundY;

		// Trigger-mode highlight ring on triggerable contraptions!
		if (trigRing) {
			hpBar.lineStyle(2.2, 0xFFDD44, 0.92);
			hpBar.drawCircle(0, -28 + yOff, 30);
		}

		if (!showBody && !showArmor && !showShield) return;

		var w = 38.0;
		var x = -w * 0.5;
		var y = (entity.type == EntityTypes.ENEMY ? -96.0 : -66.0) + yOff;

		hpBar.beginFill(0x111111, 0.75);
		hpBar.drawRect(x - 1, y - 1, w + 2, 6);
		hpBar.endFill();
		var col = entity.obsidianArmor ? 0x00EEFF : (entity.type == EntityTypes.ENEMY ? 0xEE4444 : 0x44DD66);
		hpBar.beginFill(col, 0.95);
		hpBar.drawRect(x, y, w * ratio, 4);
		hpBar.endFill();

		var nextBarY = y - 6;
		if (hasArmor) {
			var ar = Math.max(0.0, Math.min(1.0, entity.mainArmor.health / Math.max(1.0, entity.mainArmor.maxHealth)));
			hpBar.beginFill(0x111111, 0.75);
			hpBar.drawRect(x - 1, nextBarY - 1, w + 2, 5);
			hpBar.endFill();
			hpBar.beginFill(0x00EEFF, 0.95);
			hpBar.drawRect(x, nextBarY, w * ar, 3);
			hpBar.endFill();
			nextBarY -= 6;
		}
		if (showShield) {
			var sr = Math.max(0.0, Math.min(1.0, entity.shieldArmor / Math.max(1.0, entity.shieldArmorMax)));
			hpBar.beginFill(0x111111, 0.75);
			hpBar.drawRect(x - 1, nextBarY - 1, w + 2, 5);
			hpBar.endFill();
			hpBar.beginFill(0xFFE066, 0.95);
			hpBar.drawRect(x, nextBarY, w * sr, 3);
			hpBar.endFill();
		}
	}

	public function dispose():Void {
		if (shadowBm != null) {
			shadowBm.remove();
			shadowBm = null;
		}
		if (rig != null) {
			rig.dispose();
			rig = null;
		}
		root.remove();
	}
}
