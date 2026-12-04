package mvz2.heaps;

import h2d.Bitmap;
import h2d.Graphics;
import h2d.Object;
import h2d.Tile;
import mvz2.heaps.shaders.ParticleLightShader;

typedef ElectricArcInstance = {
	sx:Float,
	sy:Float,
	dx:Float,
	dy:Float,
	life:Float,
	maxLife:Float,
	seed:Float
};

typedef FxSpriteInstance = {
	bm:Bitmap,
	frames:Null<Array<Tile>>,
	x:Float,
	y:Float,
	groundY:Float,
	vx:Float,
	vy:Float,
	gravity:Float,
	drag:Float,
	bounce:Float,
	rot:Float,
	vrot:Float,
	scaleStart:Float,
	scaleEnd:Float,
	alphaStart:Float,
	alphaEnd:Float,
	life:Float,
	maxLife:Float,
	elasticPop:Bool,
	fadeMode:Int // 0 = quadratic fade, 1 = linear fade (matches mine_debris_idle.anim), 2 = hold then fade
};

typedef DynamicFlashLight = {
	x:Float,
	y:Float,
	radius:Float,
	r:Float,
	g:Float,
	b:Float,
	life:Float,
	maxLife:Float
};

/**
 * 1:1 Heaps Textured Particle & VFX Runtime faithfully ported from MVZ2 effect prefabs:
 *   - Explosion + MineDebris (16-frame explosion.png + 8-frame smoke + fire_particle + boom.png rising 50px/1s + mine_debris crater + shine_ring + light flash + shake)
 *   - DirtRise (dirt mound chunks kicking upward on MineTNT rise)
 *   - EvocationStar (golden evocation_star.png + shine_ring + golden flash light on Starshard ultimate)
 *   - BrokenArmor (flying spinning damaged helmet with ground bounce)
 *   - Fragment (3x3 sprite-shattered contraption blocks with gravity & bounce)
 *   - GoreParticles (4-frame flesh_part.png droplets + zombie head pop-off)
 *   - MuzzleFlash (flash.png + smoke wisp) & Furnace Fire/Embers
 */
class UnityParticleSystem {
	final assets:AssetBank;
	final layer:Object;
	final arcGfx:Graphics;
	public final particleLightShader:ParticleLightShader;
	final active:Array<FxSpriteInstance> = [];
	final arcs:Array<ElectricArcInstance> = [];
	public final flashLights:Array<DynamicFlashLight> = [];
	public var screenShakeTime:Float = 0.0;
	public var screenShakeMaxTime:Float = 0.40;
	public var screenShakeAmp:Float = 0.0;

	public function new(assets:AssetBank, lighting:LightingPass, parent:Object) {
		this.assets = assets;
		this.layer = new Object(parent);
		this.arcGfx = new Graphics(this.layer);
		this.arcGfx.blendMode = Add;
		this.particleLightShader = new ParticleLightShader(lighting.lightTexture, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
	}

	public function triggerScreenShake(amp:Float, durationSec:Float):Void {
		var dur = Math.max(0.05, durationSec);
		if (amp >= screenShakeAmp || screenShakeTime <= 0.02) {
			screenShakeAmp = amp;
			screenShakeTime = Math.max(screenShakeTime, dur);
			screenShakeMaxTime = Math.max(screenShakeTime, dur);
		}
	}

	function spawnOne(
		tile:Tile,
		?frames:Array<Tile>,
		x:Float, y:Float, groundY:Float,
		vx:Float, vy:Float,
		gravity:Float, drag:Float, bounce:Float,
		rot:Float, vrot:Float,
		scaleStart:Float, scaleEnd:Float,
		alphaStart:Float, alphaEnd:Float,
		life:Float,
		r:Float = 1.0, g:Float = 1.0, b:Float = 1.0,
		additive:Bool = false,
		elasticPop:Bool = false,
		fadeMode:Int = 0
	):Void {
		var bm = new Bitmap(tile, layer);
		bm.x = x;
		bm.y = y;
		bm.rotation = rot;
		bm.setScale(scaleStart);
		bm.color.set(r, g, b, alphaStart);
		if (additive) {
			bm.blendMode = Add;
		} else {
			// 1:1 ApplyLightParticle on non-additive world particles (smoke, debris, gore, fragments, armor)
			bm.addShader(particleLightShader);
		}
		active.push({
			bm: bm,
			frames: frames,
			x: x, y: y, groundY: groundY,
			vx: vx, vy: vy,
			gravity: gravity, drag: drag, bounce: bounce,
			rot: rot, vrot: vrot,
			scaleStart: scaleStart, scaleEnd: scaleEnd,
			alphaStart: alphaStart, alphaEnd: alphaEnd,
			life: life, maxLife: life,
			elasticPop: elasticPop,
			fadeMode: fadeMode
		});
	}

	/** 1:1 MineTNT Explosion (explosion.prefab + mine_debris.prefab + mine_debris_idle.anim) */
	public function spawnExplosion(sx:Float, sy:Float, groundY:Float, radius:Float):Void {
		triggerScreenShake(10.0, 0.40);

		// Bright warm explosion flash on the 2D lightmap
		flashLights.push({
			x: sx, y: sy, radius: radius * 3.0,
			r: 1.0, g: 0.72, b: 0.22,
			life: 0.45, maxLife: 0.45
		});

		// Lingering MineDebris scorched crater on ground (mine_debris.prefab Debris)
		if (assets.fxMineDebris != null) {
			spawnOne(
				assets.fxMineDebris, null,
				sx, groundY - 4, groundY,
				0, 0, 0, 1.0, 0,
				0, 0, 0.85, 0.85, 0.95, 0.0,
				1.35, 1.0, 1.0, 1.0, false, false, 2
			);
		}

		// Expanding golden shockwave ring (shine_ring.png)
		if (assets.fxShineRing != null) {
			spawnOne(assets.fxShineRing, null, sx, sy, groundY, 0, 0, 0, 1.0, 0,
				0, 0, 0.22, 1.45, 0.95, 0.0, 0.34, 1.0, 0.78, 0.30, true, false, 1);
		}

		// 16-frame explosion clouds (exact explosion.prefab: UVModule 16 sprites, radius=60px, startLifetime=0.5s)
		if (assets.fxExplosionFrames.length > 0) {
			for (i in 0...18) {
				var ang = Math.random() * Math.PI * 2;
				var dist = Math.random() * 56.0;
				var spd = 25.0 + Math.random() * 110.0;
				var sc = 0.95 + Math.random() * 1.1;
				spawnOne(
					assets.fxExplosionFrames[0], assets.fxExplosionFrames,
					sx + Math.cos(ang) * dist, sy + Math.sin(ang) * dist * 0.6, groundY,
					Math.cos(ang) * spd, Math.sin(ang) * spd - 55,
					100, 0.94, 0.0,
					Math.random() * 6.28, (Math.random() - 0.5) * 3.0,
					sc, sc * 1.4, 1.0, 0.0,
					0.45 + Math.random() * 0.25,
					1.0, 0.90 + Math.random() * 0.10, 0.72 + Math.random() * 0.2, false, false, 1
				);
			}
		}

		// Additive fire tongues (fire_particle.png)
		if (assets.fxFireParticle != null) {
			for (i in 0...10) {
				var ang = Math.random() * Math.PI * 2;
				var spd = 70 + Math.random() * 130;
				spawnOne(
					assets.fxFireParticle, null,
					sx, sy, groundY,
					Math.cos(ang) * spd, Math.sin(ang) * spd - 70,
					160, 0.95, 0, ang, (Math.random() - 0.5) * 6.0,
					0.9, 0.3, 1.0, 0.0, 0.36 + Math.random() * 0.18,
					1.0, 0.65, 0.18, true, false, 1
				);
			}
		}

		// Rising dark smoke plumes (filled_smoke.png 8 frames)
		if (assets.fxSmokeFrames.length > 0) {
			for (i in 0...12) {
				var ang = Math.random() * Math.PI * 2;
				spawnOne(
					assets.fxSmokeFrames[0], assets.fxSmokeFrames,
					sx + Math.cos(ang) * 32, sy - 10, groundY,
					(Math.random() - 0.5) * 85, -80 - Math.random() * 100,
					-18, 0.96, 0.0,
					Math.random() * 6.28, (Math.random() - 0.5) * 2.0,
					1.0, 2.4, 0.80, 0.0,
					0.70 + Math.random() * 0.40,
					0.38, 0.35, 0.33, false, false, 1
				);
			}
		}

		// Flying dirt/rock chunks (fragment.png)
		if (assets.fxFragment != null) {
			for (i in 0...14) {
				spawnOne(
					assets.fxFragment, null,
					sx + (Math.random() - 0.5) * 30, sy, groundY + 4,
					(Math.random() - 0.5) * 300, -190 - Math.random() * 210,
					700, 0.99, 0.36,
					Math.random() * 6.28, (Math.random() - 0.5) * 16.0,
					0.7 + Math.random() * 0.6, 0.5, 1.0, 0.0,
					0.75 + Math.random() * 0.35,
					0.52, 0.38, 0.25, false, false, 2
				);
			}
		}

		// Exact mine_debris_idle.anim: BOOM! sprite rises -50px (0 -> 0.5m) & fades alpha 1 -> 0 over 1.0s!
		var boomTile = assets.fxBoom != null ? assets.fxBoom : assets.fxPow;
		if (boomTile != null) {
			spawnOne(
				boomTile, null,
				sx, sy - 20, groundY,
				0, -50, 0, 1.0, 0.0,
				0, 0,
				0.72, 1.05, 1.0, 0.0,
				1.0,
				1.0, 1.0, 1.0, false, true, 1
			);
		}
	}

	/** 1:1 MineTNT rising dirt burst (Root/Dirt/Particle in mine_tnt_rise.anim) */
	public function spawnDirtRise(sx:Float, sy:Float, groundY:Float):Void {
		if (assets.fxFragment == null) return;
		for (i in 0...10) {
			spawnOne(
				assets.fxFragment, null,
				sx + (Math.random() - 0.5) * 26, groundY - 4, groundY + 2,
				(Math.random() - 0.5) * 110, -110 - Math.random() * 110,
				520, 0.99, 0.25,
				Math.random() * 6.28, (Math.random() - 0.5) * 12.0,
				0.55 + Math.random() * 0.35, 0.4, 1.0, 0.0,
				0.55 + Math.random() * 0.25,
				0.56, 0.39, 0.24, false, false, 2
			);
		}
	}

	/** 1:1 Starshard Evocation burst (evocation_star.png + shine_ring.png + golden light) */
	public function spawnEvoke(sx:Float, sy:Float, groundY:Float):Void {
		flashLights.push({
			x: sx, y: sy, radius: 190,
			r: 1.0, g: 0.88, b: 0.35,
			life: 0.55, maxLife: 0.55
		});
		if (assets.fxShineRing != null) {
			spawnOne(assets.fxShineRing, null, sx, sy, groundY, 0, 0, 0, 1.0, 0,
				0, 0, 0.15, 1.1, 0.95, 0.0, 0.45, 1.0, 0.90, 0.35, true, false, 1);
		}
		if (assets.fxEvocationStar != null) {
			spawnOne(assets.fxEvocationStar, null, sx, sy, groundY, 0, -25, 0, 0.96, 0,
				0, 3.2, 0.35, 1.25, 1.0, 0.0, 0.65, 1.0, 0.95, 0.55, true, true, 1);
		}
		spawnHitSparks(sx, sy, groundY, 1.0, 0.92, 0.35);
	}

	/** 1:1 BrokenArmor.cs: real damaged helmet spinning & bouncing off zombie head */
	public function spawnBrokenArmor(sx:Float, sy:Float, groundY:Float, helmetTile:Tile):Void {
		spawnOne(
			helmetTile, null,
			sx, sy, groundY,
			45 + Math.random() * 75, -175 - Math.random() * 75,
			560, 0.99, 0.42,
			0, 8.5 + Math.random() * 5.0,
			1.0, 1.0, 1.0, 0.0,
			1.05, 1.0, 1.0, 1.0, false, false, 2
		);
	}

	/** 1:1 Minecraft/MVZ2 block-mining micro-chips when zombies dig a contraption or crack a helmet */
	public function spawnDigChips(sx:Float, sy:Float, groundY:Float, srcTile:Tile):Void {
		var chipSize = Math.max(6.0, Math.min(10.0, Math.min(srcTile.width, srcTile.height) * 0.28));
		for (_ in 0...5) {
			var rx = Math.random() * Math.max(1.0, srcTile.width - chipSize);
			var ry = Math.random() * Math.max(1.0, srcTile.height - chipSize);
			var sub = srcTile.sub(rx, ry, chipSize, chipSize, -chipSize * 0.5, -chipSize * 0.5);
			spawnOne(
				sub, null,
				sx + (Math.random() - 0.5) * 22, sy + (Math.random() - 0.5) * 16, groundY + 2,
				(Math.random() - 0.5) * 135, -85 - Math.random() * 100,
				540, 0.99, 0.32,
				Math.random() * 6.28, (Math.random() - 0.5) * 13.0,
				1.15, 0.85, 1.0, 0.0,
				0.48 + Math.random() * 0.24,
				1.0, 1.0, 1.0, false, false, 2
			);
		}
	}

	/** 1:1 Fragment.cs: shatters contraption sprite into 3x3 flying square blocks */
	public function spawnSpriteFragments(sx:Float, sy:Float, groundY:Float, srcTile:Tile):Void {
		var cols = 3;
		var rows = 3;
		var cw = srcTile.width / cols;
		var ch = srcTile.height / rows;
		for (r in 0...rows) {
			for (c in 0...cols) {
				var sub = srcTile.sub(c * cw, r * ch, cw, ch, -cw * 0.5, -ch * 0.5);
				var ox = (c - 1) * cw * 0.7;
				var oy = (r - 1.5) * ch * 0.7;
				spawnOne(
					sub, null,
					sx + ox, sy + oy, groundY + 4,
					ox * 3.8 + (Math.random() - 0.5) * 85,
					-130 - Math.random() * 140,
					600, 0.99, 0.34,
					0, (Math.random() - 0.5) * 14.0,
					0.95, 0.75, 1.0, 0.0,
					0.70 + Math.random() * 0.25,
					1.0, 1.0, 1.0, false, false, 2
				);
			}
		}
	}

	/** 1:1 GoreParticles.cs: flesh_part.png droplets + zombie head pop-off */
	public function spawnGore(sx:Float, sy:Float, groundY:Float, fatal:Bool, ?headTile:Tile):Void {
		var count = fatal ? 11 : 4;
		if (assets.fxFleshFrames.length > 0) {
			for (i in 0...count) {
				var tile = assets.fxFleshFrames[Std.random(assets.fxFleshFrames.length)];
				spawnOne(
					tile, null,
					sx + (Math.random() - 0.5) * 16, sy + (Math.random() - 0.5) * 20, groundY + 2,
					45 + Math.random() * 140, -95 - Math.random() * 130,
					540, 0.99, 0.26,
					Math.random() * 6.28, (Math.random() - 0.5) * 12.0,
					0.65, 0.55, 0.95, 0.0,
					0.60 + Math.random() * 0.25,
					0.82, 0.08, 0.08, false, false, 2
				);
			}
		}
		if (fatal && headTile != null) {
			spawnOne(
				headTile, null,
				sx, sy - 24, groundY,
				38 + Math.random() * 65, -160 - Math.random() * 55,
				560, 0.98, 0.42,
				0, 7.5 + Math.random() * 4.5,
				1.0, 1.0, 1.0, 0.0,
				1.15, 0.94, 0.96, 0.94, false, false, 2
			);
		}
	}

	public function spawnMuzzleFlash(sx:Float, sy:Float, groundY:Float):Void {
		if (assets.fxFlash != null) {
			spawnOne(assets.fxFlash, null, sx, sy, groundY, 20, 0, 0, 0.9, 0,
				0, 0, 1.45, 0.35, 1.0, 0.0, 0.14, 1.0, 0.92, 0.65, true, false, 1);
		}
		if (assets.fxSmokeFrames.length > 0) {
			spawnOne(assets.fxSmokeFrames[0], assets.fxSmokeFrames, sx + 4, sy, groundY,
				38, -18, 0, 0.94, 0, 0, 1.5, 0.45, 0.95, 0.65, 0.0, 0.28, 0.9, 0.9, 0.9, false, false, 1);
		}
	}

	public function spawnHitSparks(sx:Float, sy:Float, groundY:Float, r:Float, g:Float, b:Float):Void {
		var tile = assets.fxFlash != null ? assets.fxFlash : assets.fxFragment;
		if (tile == null) return;
		for (i in 0...6) {
			var ang = Math.random() * Math.PI * 2;
			var spd = 55 + Math.random() * 95;
			spawnOne(tile, null, sx, sy, groundY,
				Math.cos(ang) * spd, Math.sin(ang) * spd - 30,
				260, 0.96, 0, ang, 4.0,
				0.55, 0.15, 1.0, 0.0, 0.22 + Math.random() * 0.12,
				r, g, b, true, false, 1);
		}
	}

	/** Furnace embers + subtle warm fire wisp */
	public function spawnFurnaceEmber(sx:Float, sy:Float, groundY:Float):Void {
		if (assets.fxEmberFrames.length > 0) {
			var tile = assets.fxEmberFrames[Std.random(assets.fxEmberFrames.length)];
			spawnOne(tile, null, sx + (Math.random() - 0.5) * 18, sy, groundY,
				(Math.random() - 0.5) * 16, -34 - Math.random() * 24,
				-8, 0.98, 0, 0, 2.0,
				0.95, 0.35, 0.95, 0.0, 0.55 + Math.random() * 0.25,
				1.0, 0.68, 0.22, true, false, 1);
		}
		if (assets.fxFireParticle != null && Math.random() < 0.35) {
			spawnOne(assets.fxFireParticle, null, sx + (Math.random() - 0.5) * 10, sy + 6, groundY,
				(Math.random() - 0.5) * 8, -22,
				0, 0.98, 0, 0, 0,
				0.32, 0.14, 0.72, 0.0, 0.35,
				1.0, 0.62, 0.18, true, false, 1);
		}
	}

	public function spawnDustPuff(sx:Float, sy:Float, groundY:Float, r:Float, g:Float, b:Float):Void {
		if (assets.fxSmokeFrames.length == 0) return;
		for (i in 0...6) {
			var ang = Math.random() * Math.PI * 2;
			spawnOne(
				assets.fxSmokeFrames[0], assets.fxSmokeFrames,
				sx + Math.cos(ang) * 14, sy, groundY,
				Math.cos(ang) * 55, -20 - Math.random() * 35,
				40, 0.93, 0, Math.random() * 6.28, (Math.random() - 0.5) * 3.0,
				0.6, 1.15, 0.72, 0.0, 0.35 + Math.random() * 0.15,
				r, g, b, false, false, 1
			);
		}
	}

	/** 1:1 thunder_bolt.prefab: vertical sky lightning strike + bright magenta-white flash light + impact ring */
	public function spawnThunderBolt(sx:Float, groundY:Float):Void {
		flashLights.push({
			x: sx, y: groundY - 90, radius: 900.0,
			r: 1.0, g: 0.78, b: 1.0,
			life: 0.65, maxLife: 0.65
		});
		if (assets.fxThunderBolt != null) {
			// Primary lightning pillar (2.0x exact thunder_bolt.prefab scale!)
			spawnOne(
				assets.fxThunderBolt, null,
				sx, groundY, groundY,
				0, 0, 0, 1.0, 0,
				0, 0, 2.0, 1.65, 1.0, 0.0,
				1.0, 1.0, 0.92, 1.0, true, false, 1
			);
			// Blinding core pulse during first 0.35s
			spawnOne(
				assets.fxThunderBolt, null,
				sx, groundY, groundY,
				0, 0, 0, 1.0, 0,
				0, 0, 1.45, 0.85, 1.0, 0.0,
				0.35, 1.0, 1.0, 1.0, true, false, 1
			);
		}
		if (assets.fxShineRing != null) {
			spawnOne(
				assets.fxShineRing, null,
				sx, groundY - 24, groundY,
				0, 0, 0, 1.0, 0,
				0, 0, 0.20, 1.85, 0.95, 0.0,
				0.45, 0.90, 0.55, 1.0, true, false, 1
			);
		}
		spawnElectricSparks(sx, groundY - 30, groundY, 12);
	}

	/** 1:1 electric_arc.prefab + ElectricArcModel.cs: jagged multi-strand cyan/white lightning arc */
	public function spawnElectricArc(sx:Float, sy:Float, dx:Float, dy:Float, lifeSec:Float = 0.60):Void {
		arcs.push({
			sx: sx,
			sy: sy,
			dx: dx,
			dy: dy,
			life: lifeSec,
			maxLife: lifeSec,
			seed: Math.random() * 1000.0
		});
		flashLights.push({
			x: (sx + dx) * 0.5, y: (sy + dy) * 0.5, radius: 180.0,
			r: 0.35, g: 0.82, b: 1.0,
			life: Math.min(0.35, lifeSec), maxLife: Math.min(0.35, lifeSec)
		});
	}

	/** 1:1 frankenstein_jump_trail.prefab: electric blue-cyan afterimage during Boss leap */
	public function spawnBossJumpTrail(sx:Float, sy:Float, groundY:Float, steel:Bool):Void {
		if (assets.frankensteinJumpTrail == null) return;
		spawnOne(
			assets.frankensteinJumpTrail, null,
			sx - 18, sy - 95, groundY,
			0, 0, 0, 1.0, 0,
			0, 0, 1.0, 1.02, 0.52, 0.0,
			0.60,
			steel ? 0.55 : 0.80, steel ? 0.92 : 0.98, 1.0,
			true, false, 1
		);
	}

	/** 1:1 FrankensteinHead.cs: spinning, bouncing decapitated Boss head on death substate 1 */
	public function spawnBossHeadDrop(sx:Float, sy:Float, groundY:Float, steel:Bool):Void {
		var f = assets.frankensteinFrames;
		if (f.length >= 2) {
			var headTile = (steel ? f[1] : f[0]).clone();
			headTile.setCenterRatio(0.5, 0.5);
			spawnOne(
				headTile, null,
				sx, sy, groundY - 14,
				-145.0, -55.0,
				520.0, 0.992, 0.40,
				0, -7.8,
				1.0, 1.0, 1.0, 0.0,
				3.5,
				1.0, 1.0, 1.0, false, false, 2
			);
		}
		spawnElectricSparks(sx, sy, groundY, 10);
	}

	/** 1:1 FrankensteinModel.cs shellCaseParticle: brass shell casing ejected from minigun */
	public function spawnBossShellCase(sx:Float, sy:Float, groundY:Float):Void {
		var tile = assets.fxFragment != null ? assets.fxFragment : assets.fxFlash;
		if (tile == null) return;
		spawnOne(
			tile, null,
			sx, sy, groundY + 2,
			65.0 + Math.random() * 65.0, -110.0 - Math.random() * 75.0,
			620.0, 0.99, 0.45,
			Math.random() * 6.28, 10.0 + Math.random() * 10.0,
			0.38, 0.34, 1.0, 0.0,
			0.85 + Math.random() * 0.25,
			1.0, 0.84, 0.30, false, false, 2
		);
	}

	/** Crackling cyan-white electrical sparks for Boss death, Shock aura, and Charged TNT */
	public function spawnElectricSparks(sx:Float, sy:Float, groundY:Float, count:Int = 6):Void {
		var tile = assets.fxFlash != null ? assets.fxFlash : assets.fxFragment;
		if (tile == null) return;
		for (_ in 0...count) {
			var ang = Math.random() * Math.PI * 2;
			var spd = 65.0 + Math.random() * 145.0;
			spawnOne(
				tile, null,
				sx + (Math.random() - 0.5) * 28, sy + (Math.random() - 0.5) * 28, groundY,
				Math.cos(ang) * spd, Math.sin(ang) * spd - 40.0,
				320.0, 0.96, 0.25,
				ang, (Math.random() - 0.5) * 14.0,
				0.72, 0.16, 1.0, 0.0,
				0.24 + Math.random() * 0.18,
				0.48, 0.92, 1.0, true, false, 1
			);
		}
	}

	public function update(dt:Float):Void {
		if (screenShakeTime > 0) {
			screenShakeTime = Math.max(0.0, screenShakeTime - dt);
		}

		// Redraw live jittering ElectricArc polylines (Arc1/Arc2 cyan + Arc3 white core!)
		arcGfx.clear();
		var ai = arcs.length - 1;
		while (ai >= 0) {
			var a = arcs[ai];
			a.life -= dt;
			if (a.life <= 0) {
				arcs.splice(ai, 1);
			} else {
				var alpha = Math.max(0.0, Math.min(1.0, a.life / Math.max(0.01, a.maxLife)));
				var dx = a.dx - a.sx;
				var dy = a.dy - a.sy;
				var len = Math.sqrt(dx * dx + dy * dy);
				var segs = Std.int(Math.max(4, Math.min(18, Math.round(len / 28.0))));
				var nx = len > 0.001 ? -dy / len : 0.0;
				var ny = len > 0.001 ? dx / len : 1.0;
				var amp = Math.min(26.0, Math.max(8.0, len * 0.09));
				var lift = (1.0 - alpha) * 14.0;

				// 2 cyan outer bolts + 1 white core bolt matching electric_arc.prefab
				for (strand in 0...3) {
					var isCore = (strand == 2);
					var col = isCore ? 0xFFFFFF : (strand == 0 ? 0x0088FF : 0x44DDFF);
					var width = isCore ? 2.0 : 3.4;
					var sAlpha = isCore ? alpha * 0.95 : alpha * 0.72;
					arcGfx.lineStyle(width, col, sAlpha);
					arcGfx.moveTo(a.sx, a.sy);
					for (k in 1...segs) {
						var t = k / segs;
						var env = -4.0 * (t - 0.5) * (t - 0.5) + 1.0;
						var jitter = (Math.random() - 0.5) * 2.0 * amp * env;
						var px = a.sx + dx * t + nx * jitter;
						var py = a.sy + dy * t + ny * jitter - lift * env;
						arcGfx.lineTo(px, py);
					}
					arcGfx.lineTo(a.dx, a.dy);
				}
			}
			ai--;
		}

		// Keep arcGfx rendered cleanly above particle sprites
		if (arcs.length > 0) layer.addChild(arcGfx);

		var li = flashLights.length - 1;
		while (li >= 0) {
			flashLights[li].life -= dt;
			if (flashLights[li].life <= 0) flashLights.splice(li, 1);
			li--;
		}

		var i = active.length - 1;
		while (i >= 0) {
			var p = active[i];
			p.life -= dt;
			if (p.life <= 0) {
				p.bm.remove();
				active.splice(i, 1);
			} else {
				var progress = 1.0 - (p.life / p.maxLife);
				p.vy += p.gravity * dt;
				p.vx *= Math.pow(p.drag, dt * 60.0);
				p.x += p.vx * dt;
				p.y += p.vy * dt;
				p.rot += p.vrot * dt;

				if (p.bounce > 0 && p.y > p.groundY) {
					p.y = p.groundY;
					p.vy = -Math.abs(p.vy) * p.bounce;
					p.vx *= 0.72;
					p.vrot *= 0.65;
				}

				var sc:Float;
				if (p.elasticPop) {
					var pop = progress < 0.22 ? (progress / 0.22) * 1.18 : 1.18 - ((progress - 0.22) / 0.78) * 0.18;
					sc = p.scaleStart + (p.scaleEnd - p.scaleStart) * pop;
				} else {
					sc = p.scaleStart + (p.scaleEnd - p.scaleStart) * progress;
				}

				var fadeT = switch (p.fadeMode) {
					case 1: progress;
					case 2: progress < 0.65 ? 0.0 : (progress - 0.65) / 0.35;
					default: progress * progress;
				};
				var alpha = p.alphaStart + (p.alphaEnd - p.alphaStart) * fadeT;

				p.bm.x = p.x;
				p.bm.y = p.y;
				p.bm.rotation = p.rot;
				p.bm.setScale(sc);
				p.bm.color.a = Math.max(0.0, Math.min(1.0, alpha));

				if (p.frames != null && p.frames.length > 0) {
					var fIdx = Std.int(Math.min(p.frames.length - 1, Math.floor(progress * p.frames.length)));
					p.bm.tile = p.frames[fIdx];
				}
			}
			i--;
		}
	}

	public function clear():Void {
		for (p in active) p.bm.remove();
		active.resize(0);
		arcs.resize(0);
		arcGfx.clear();
		flashLights.resize(0);
		screenShakeTime = 0;
		screenShakeAmp = 0;
	}
}
