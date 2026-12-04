package mvz2.heaps;

import h2d.Bitmap;
import h2d.BlendMode;
import h2d.Drawable;
import h2d.Graphics;
import h2d.Object;
import h2d.Tile;
import h3d.mat.Texture;
import hxsl.Shader;
import mvz2.heaps.shaders.NightmareDarknessShader;
import mvz2.heaps.shaders.PoolShader;
import mvz2.heaps.shaders.ReverseShader;
import mvz2.heaps.shaders.VolumeLightShader;

typedef ChapterFxFlashLight = {
	x:Float,
	y:Float,
	radius:Float,
	r:Float,
	g:Float,
	b:Float,
	life:Float,
	maxLife:Float
};

typedef FxSubParticle = {
	x:Float,
	y:Float,
	vx:Float,
	vy:Float,
	gravity:Float,
	size:Float,
	rot:Float,
	vrot:Float,
	color:Int,
	seed:Float
};

typedef ChapterEffectInstance = {
	kind:String,
	gfx:Graphics,
	x:Float,
	y:Float,
	tx:Float,
	ty:Float,
	radius:Float,
	angle:Float,
	spread:Float,
	color:Int,
	intensity:Float,
	flipX:Bool,
	fullscreen:Bool,
	age:Float,
	duration:Float,
	seed:Float,
	points:Null<Array<{x:Float, y:Float}>>,
	particles:Array<FxSubParticle>
};

typedef ReverseShockwaveAnim = {
	target:Drawable,
	shader:ReverseShader,
	age:Float,
	duration:Float,
	maxRadius:Float,
	detachOnEnd:Bool
};

/**
 * Reusable 2D VFX & Shader-Preset Manager for MVZ2 Chapters 2–7 and all 9 Bosses.
 *
 * - Renders 24 animated Heaps `h2d.Object` / `h2d.Graphics` effects via
 *   `spawnEffect(kind, x, y, ?opts)`, `update(dt)`, `clear()`, and `getActiveCount()`.
 * - Provides one-call factory & preset helpers to attach, drive, and sync all 4 custom
 *   HXSL shaders (`PoolShader`, `NightmareDarknessShader`, `VolumeLightShader`, `ReverseShader`)
 *   onto any `h2d.Drawable` or managed full-screen overlay layer.
 */
class ChapterEffects {
	public final root:Object;
	public final worldLayer:Object;
	public final overlayLayer:Object;
	public final flashLights:Array<ChapterFxFlashLight> = [];

	public var viewWidth:Float;
	public var viewHeight:Float;
	public var timeSec(default, null):Float = 0.0;
	public var screenShakeTime(default, null):Float = 0.0;
	public var screenShakeMaxTime(default, null):Float = 0.35;
	public var screenShakeAmp(default, null):Float = 0.0;

	final lighting:Null<LightingPass>;
	final assets:Null<AssetBank>;
	final active:Array<ChapterEffectInstance> = [];

	// Managed shaders automatically ticked by update(dt)
	final managedPoolShaders:Array<PoolShader> = [];
	final managedDarknessShaders:Array<NightmareDarknessShader> = [];
	final managedVolumeShaders:Array<VolumeLightShader> = [];
	final managedReverseShaders:Array<ReverseShader> = [];
	final reverseShockwaves:Array<ReverseShockwaveAnim> = [];

	// Optional managed full-screen atmosphere overlays
	var darknessOverlayBm:Null<Bitmap> = null;
	var darknessOverlayShader:Null<NightmareDarknessShader> = null;
	var volumeOverlayBm:Null<Bitmap> = null;
	var volumeOverlayShader:Null<VolumeLightShader> = null;
	final reverseOverlayMap:Map<Drawable, ReverseShader> = new Map();

	var rngState:Int = 133791;

	public function new(parent:Object, ?lighting:LightingPass, ?assets:AssetBank, viewW:Float = 1024.0, viewH:Float = 600.0) {
		this.lighting = lighting;
		this.assets = assets;
		this.viewWidth = viewW;
		this.viewHeight = viewH;

		this.root = new Object(parent);
		this.worldLayer = new Object(this.root);
		this.overlayLayer = new Object(this.root);
	}

	// =========================================================================
	// Public VFX API
	// =========================================================================

	/**
	 * Spawns an animated MVZ2 Chapter 2–7 or Boss visual effect at `(x, y)`.
	 *
	 * Supported `kind` values (24):
	 *   `nightmare_portal`, `scythe_slash`, `slender_static`, `seija_reverse_wave`,
	 *   `wither_explosion`, `wither_beam`, `giant_slam`, `giant_eye_beam`,
	 *   `dragon_breath`, `dragon_fireball`, `cannon_blast`, `water_splash`,
	 *   `ink_splatter`, `tentacle_ripple`, `lightning_chain`, `lock_chain`,
	 *   `ice_crystal`, `charm_heart`, `sleep_zzz`, `petrify_dust`,
	 *   `starshard_burst`, `evoke_ring`, `heal_plus`, `fire_burn`.
	 *
	 * Common optional fields on `opts`:
	 *   `tx`/`targetX`, `ty`/`targetY`, `radius`/`scale`, `angle`, `spread`,
	 *   `color` (0xRRGGBB), `duration`, `intensity`, `flipX`, `fullscreen`,
	 *   `count`, `points` (`Array<{x:Float, y:Float}>`), `additive` (Bool).
	 */
	public function spawnEffect(kind:String, x:Float, y:Float, ?opts:Dynamic):Void {
		if (kind == null) return;
		var norm = normalizeKind(kind);

		var defaultDur = getDefaultDuration(norm);
		var defaultRad = getDefaultRadius(norm);
		var defaultCol = getDefaultColor(norm);

		var duration = Math.max(0.08, optFloat(opts, "duration", defaultDur));
		var scale = optFloat(opts, "scale", 1.0);
		var radius = Math.max(8.0, optFloat(opts, "radius", defaultRad) * scale);
		var angle = optFloat(opts, "angle", defaultAngleFor(norm));
		var spread = optFloat(opts, "spread", 0.42);
		var color = optInt(opts, "color", defaultCol);
		var intensity = clampF(optFloat(opts, "intensity", 1.0), 0.05, 2.0);
		var flipX = optBool(opts, "flipX", false);
		var fullscreen = optBool(opts, "fullscreen", norm == "slender_static");
		var tx = optFloat(opts, "tx", optFloat(opts, "targetX", x + Math.cos(angle) * radius));
		var ty = optFloat(opts, "ty", optFloat(opts, "targetY", y + Math.sin(angle) * radius));
		var points:Null<Array<{x:Float, y:Float}>> = optPoints(opts);
		var count = optInt(opts, "count", defaultCountFor(norm));

		var layer = fullscreen ? overlayLayer : worldLayer;
		var gfx = new Graphics(layer);
		var isAdd = optBool(opts, "additive", isAdditiveByDefault(norm));
		if (isAdd) gfx.blendMode = Add;

		var seed = nextRand() * 1000.0;
		var particles = buildSubParticles(norm, radius, angle, spread, color, count, x, y, tx, ty);

		var inst:ChapterEffectInstance = {
			kind: norm,
			gfx: gfx,
			x: x,
			y: y,
			tx: tx,
			ty: ty,
			radius: radius,
			angle: angle,
			spread: spread,
			color: color,
			intensity: intensity,
			flipX: flipX,
			fullscreen: fullscreen,
			age: 0.0,
			duration: duration,
			seed: seed,
			points: points,
			particles: particles
		};
		active.push(inst);

		// Side effects: camera shake & 2D dynamic lightmap flash
		emitImpactFeedback(inst);

		// Immediate initial draw so frame 0 is never blank
		renderEffect(inst, 0.0);
	}

	/** Advances all active VFX animations, dynamic flash lights, screen shake, and managed HXSL shaders. */
	public function update(dt:Float):Void {
		if (dt <= 0.0) return;
		var step = dt > 0.1 ? 0.1 : dt;
		timeSec += step;

		// Screen shake decay
		if (screenShakeTime > 0.0) {
			screenShakeTime -= step;
			if (screenShakeTime <= 0.0) {
				screenShakeTime = 0.0;
				screenShakeAmp = 0.0;
			}
		}

		// Flash lights decay
		var fi = flashLights.length - 1;
		while (fi >= 0) {
			flashLights[fi].life -= step;
			if (flashLights[fi].life <= 0.0) {
				flashLights.splice(fi, 1);
			}
			fi--;
		}

		// Tick active VFX
		var i = active.length - 1;
		while (i >= 0) {
			var inst = active[i];
			inst.age += step;
			if (inst.age >= inst.duration) {
				inst.gfx.remove();
				active.splice(i, 1);
			} else {
				stepSubParticles(inst, step);
				renderEffect(inst, clampF(inst.age / inst.duration, 0.0, 1.0));
			}
			i--;
		}

		// Tick all managed HXSL shaders
		for (s in managedPoolShaders) s.time = timeSec;
		for (s in managedDarknessShaders) s.time = timeSec;
		for (s in managedVolumeShaders) s.time = timeSec;
		for (s in managedReverseShaders) s.time = timeSec;

		// Tick animated Seija reverse shockwaves
		var ri = reverseShockwaves.length - 1;
		while (ri >= 0) {
			var sw = reverseShockwaves[ri];
			sw.age += step;
			var t = clampF(sw.age / sw.duration, 0.0, 1.0);
			var ease = 1.0 - (1.0 - t) * (1.0 - t);
			sw.shader.radius = ease * sw.maxRadius;
			sw.shader.intensity = t < 0.72 ? 1.0 : clampF((1.0 - t) / 0.28, 0.0, 1.0);
			if (sw.age >= sw.duration) {
				if (sw.detachOnEnd) {
					detachShader(sw.target, sw.shader);
				} else {
					sw.shader.intensity = 0.0;
					sw.shader.radius = 0.0;
				}
				reverseShockwaves.splice(ri, 1);
			}
			ri--;
		}
	}

	/** Clears all active one-shot VFX particles, flash lights, and in-progress shockwave animations. */
	public function clear():Void {
		for (inst in active) {
			inst.gfx.remove();
		}
		active.resize(0);
		flashLights.resize(0);
		screenShakeTime = 0.0;
		screenShakeAmp = 0.0;

		for (sw in reverseShockwaves) {
			if (sw.detachOnEnd) {
				detachShader(sw.target, sw.shader);
			} else {
				sw.shader.intensity = 0.0;
				sw.shader.radius = 0.0;
			}
		}
		reverseShockwaves.resize(0);
	}

	/** Returns the number of currently active one-shot VFX instances. */
	public function getActiveCount():Int {
		return active.length;
	}

	/** Pushes active dynamic flash lights to `LightingPass` and syncs lightmap uniforms onto managed shaders. */
	public function syncLighting(?targetLighting:LightingPass):Void {
		var lp = targetLighting != null ? targetLighting : lighting;
		if (lp == null) return;

		for (fl in flashLights) {
			var ratio = clampF(fl.life / Math.max(fl.maxLife, 0.001), 0.0, 1.0);
			var rad = fl.radius * (0.72 + 0.28 * ratio);
			lp.addPointLight(fl.x, fl.y, rad, rad * 0.85, fl.r, fl.g, fl.b, ratio * 1.35);
		}

		for (ps in managedPoolShaders) {
			if (ps.useLightMap) {
				ps.lightMapSpot = lp.lightTexture;
				ps.flipY = lp.lightFlipY;
				ps.lightGlobal.load(lp.globalLight);
				ps.lightBackground.load(lp.backgroundLight);
			}
		}
		for (vs in managedVolumeShaders) {
			if (vs.useLightMap) {
				vs.lightMapTex = lp.lightTexture;
				vs.flipY = lp.lightFlipY;
			}
		}
	}

	/** Disposes all VFX graphics, overlays, and unregisters managed shaders. */
	public function dispose():Void {
		clear();
		clearChapterOverlays();
		for (target => rev in reverseOverlayMap) {
			target.removeShader(rev);
		}
		reverseOverlayMap.clear();
		managedPoolShaders.resize(0);
		managedDarknessShaders.resize(0);
		managedVolumeShaders.resize(0);
		managedReverseShaders.resize(0);
		root.remove();
	}

	// =========================================================================
	// Shader Factory & Attachment Helpers (Pool / Darkness / VolumeLight / Reverse)
	// =========================================================================

	/**
	 * Creates, styles, attaches, and auto-ticks a `PoolShader` on `target`.
	 * Styles: `"dream"`, `"nightmare"`, `"mountain"` / `"mountain_river"`.
	 */
	public function attachPoolShader(
		target:Drawable,
		style:String = "dream",
		?shadeTex:Texture,
		?causticTex:Texture,
		?lightMapTex:Texture
	):PoolShader {
		var lm = lightMapTex != null ? lightMapTex : (lighting != null ? lighting.lightTexture : null);
		var shader = new PoolShader(shadeTex, causticTex, lm, viewWidth, viewHeight);
		switch (normalizeAreaId(style)) {
			case "nightmare": shader.setNightmareStyle();
			case "mountain", "mountain_river": shader.setMountainRiverStyle();
			default: shader.setDreamStyle();
		}
		shader.time = timeSec;
		if (lighting != null && lm != null) {
			shader.flipY = lighting.lightFlipY;
			shader.lightGlobal.load(lighting.globalLight);
			shader.lightBackground.load(lighting.backgroundLight);
		}
		target.addShader(shader);
		managedPoolShaders.push(shader);
		return shader;
	}

	/**
	 * Creates and attaches a `PoolShader`-driven water surface `Bitmap` at `(x, y, width, height)`.
	 */
	public function createPoolOverlay(
		parent:Object,
		x:Float,
		y:Float,
		width:Float,
		height:Float,
		style:String = "dream",
		?waterTile:Tile,
		?shadeTex:Texture,
		?causticTex:Texture,
		?lightMapTex:Texture
	):{bitmap:Bitmap, shader:PoolShader} {
		var baseColor = switch (normalizeAreaId(style)) {
			case "nightmare": 0x5A1C3A;
			case "mountain", "mountain_river": 0x2F78A8;
			default: 0x3593C4;
		};
		var tile = waterTile != null ? waterTile : Tile.fromColor(baseColor, Std.int(Math.max(1, width)), Std.int(Math.max(1, height)), 0.88);
		var bm = new Bitmap(tile, parent);
		bm.x = x;
		bm.y = y;
		if (waterTile != null && waterTile.width > 0 && waterTile.height > 0) {
			bm.scaleX = width / waterTile.width;
			bm.scaleY = height / waterTile.height;
		}
		var shader = attachPoolShader(bm, style, shadeTex, causticTex, lightMapTex);
		return {bitmap: bm, shader: shader};
	}

	/**
	 * Creates, configures, attaches, and auto-ticks a `NightmareDarknessShader` on `target`.
	 */
	public function attachNightmareDarkness(
		target:Drawable,
		vignette:Bool = true,
		?noiseTex:Texture
	):NightmareDarknessShader {
		var nt = noiseTex != null ? noiseTex : (assets != null ? assets.burnNoiseTex : null);
		var shader = new NightmareDarknessShader(nt);
		if (vignette) {
			shader.setVignetteMode(0.55, 0.45, 0.35);
		} else {
			shader.setUnityDiscMode(1.0, 0.2);
		}
		shader.time = timeSec;
		target.addShader(shader);
		managedDarknessShaders.push(shader);
		return shader;
	}

	/**
	 * Creates, styles, attaches, and auto-ticks a `VolumeLightShader` on `target`.
	 * Styles: `"mausoleum"`, `"palace"`, `"ship"`, `"lightmap"` / `"unity"`.
	 */
	public function attachVolumeLight(
		target:Drawable,
		style:String = "palace",
		?lightMapTex:Texture,
		setAdditiveBlend:Bool = true
	):VolumeLightShader {
		var sNorm = normalizeAreaId(style);
		var useLm = (sNorm == "lightmap" || sNorm == "unity") ? (lightMapTex != null ? lightMapTex : (lighting != null ? lighting.lightTexture : null)) : lightMapTex;
		var shader = new VolumeLightShader(useLm);
		switch (sNorm) {
			case "mausoleum": shader.setMausoleumStyle();
			case "ship": shader.setShipStyle();
			case "lightmap", "unity":
				shader.setUnityLightmapMode(useLm, 0.051, lighting != null ? lighting.lightFlipY : 0.0);
			default: shader.setPalaceStyle();
		}
		shader.time = timeSec;
		if (setAdditiveBlend) target.blendMode = Add;
		target.addShader(shader);
		managedVolumeShaders.push(shader);
		return shader;
	}

	/**
	 * Creates, configures, attaches, and auto-ticks a `ReverseShader` on `target`.
	 */
	public function attachReverseShader(
		target:Drawable,
		intensity:Float = 1.0,
		flipX:Bool = false,
		flipY:Bool = false
	):ReverseShader {
		var shader = new ReverseShader(intensity, flipX ? 1.0 : 0.0, flipY ? 1.0 : 0.0);
		shader.time = timeSec;
		target.addShader(shader);
		managedReverseShaders.push(shader);
		return shader;
	}

	/** Removes a shader from `target` and stops ticking it in `ChapterEffects.update(dt)`. */
	public function detachShader(target:Drawable, shader:Shader):Void {
		if (target != null && shader != null) {
			target.removeShader(shader);
		}
		if (Std.isOfType(shader, PoolShader)) {
			managedPoolShaders.remove(cast shader);
		} else if (Std.isOfType(shader, NightmareDarknessShader)) {
			managedDarknessShaders.remove(cast shader);
		} else if (Std.isOfType(shader, VolumeLightShader)) {
			managedVolumeShaders.remove(cast shader);
		} else if (Std.isOfType(shader, ReverseShader)) {
			managedReverseShaders.remove(cast shader);
		}
	}

	// =========================================================================
	// Managed Full-Screen Chapter & Boss Overlays
	// =========================================================================

	/**
	 * Enables or updates the managed full-screen Nightmare Darkness overlay (`overlayLayer`).
	 */
	public function setNightmareDarknessOverlay(
		enabled:Bool,
		vignette:Bool = true,
		intensity:Float = 0.85,
		radius:Float = 0.55,
		?noiseTex:Texture,
		?overlayParent:Object
	):NightmareDarknessShader {
		if (darknessOverlayBm == null || darknessOverlayShader == null) {
			var host = overlayParent != null ? overlayParent : overlayLayer;
			darknessOverlayBm = new Bitmap(Tile.fromColor(0xFFFFFF, Std.int(viewWidth), Std.int(viewHeight)), host);
			darknessOverlayShader = attachNightmareDarkness(darknessOverlayBm, vignette, noiseTex);
		} else if (noiseTex != null) {
			darknessOverlayShader.setNoiseTexture(noiseTex);
		}
		if (vignette) {
			darknessOverlayShader.setVignetteMode(radius, 0.45, 0.35);
		} else {
			darknessOverlayShader.setUnityDiscMode(radius, 0.2);
		}
		darknessOverlayShader.intensity = clampF(intensity, 0.0, 1.0);
		darknessOverlayBm.visible = enabled;
		return darknessOverlayShader;
	}

	/**
	 * Drives Nightmareaper's 1:1 expanding/shrinking blackout disc (`discRadius` 1.0 -> 0.0).
	 */
	public function setNightmareBossBlackout(active:Bool, discRadius:Float = 1.0):NightmareDarknessShader {
		return setNightmareDarknessOverlay(active, false, active ? 1.0 : 0.0, clampF(discRadius, 0.0, 1.2));
	}

	/**
	 * Enables or updates the managed full-screen Volumetric Light beams overlay (`overlayLayer`).
	 */
	public function setVolumeLightOverlay(
		enabled:Bool,
		style:String = "palace",
		intensity:Float = 0.62,
		?lightMapTex:Texture,
		?overlayParent:Object
	):VolumeLightShader {
		if (volumeOverlayBm == null || volumeOverlayShader == null) {
			var host = overlayParent != null ? overlayParent : overlayLayer;
			volumeOverlayBm = new Bitmap(Tile.fromColor(0xFFFFFF, Std.int(viewWidth), Std.int(viewHeight)), host);
			volumeOverlayShader = attachVolumeLight(volumeOverlayBm, style, lightMapTex, true);
		} else {
			switch (normalizeAreaId(style)) {
				case "mausoleum": volumeOverlayShader.setMausoleumStyle();
				case "ship": volumeOverlayShader.setShipStyle();
				case "lightmap", "unity":
					volumeOverlayShader.setUnityLightmapMode(lightMapTex, 0.051, lighting != null ? lighting.lightFlipY : 0.0);
				default: volumeOverlayShader.setPalaceStyle();
			}
		}
		volumeOverlayShader.intensity = clampF(intensity, 0.0, 1.5);
		volumeOverlayBm.visible = enabled;
		return volumeOverlayShader;
	}

	/**
	 * Toggles Seija's `ReverseShader` color/spatial inversion directly on a target `Drawable`
	 * (such as the level background bitmap, scene RT bitmap, or an entity bitmap).
	 */
	public function setReverseOverlay(
		target:Drawable,
		enabled:Bool,
		intensity:Float = 1.0,
		flipX:Bool = false,
		flipY:Bool = false
	):ReverseShader {
		var existing = reverseOverlayMap.get(target);
		if (enabled) {
			if (existing == null) {
				existing = attachReverseShader(target, intensity, flipX, flipY);
				reverseOverlayMap.set(target, existing);
			} else {
				existing.intensity = clampF(intensity, 0.0, 1.0);
				existing.setFlip(flipX, flipY);
			}
			return existing;
		} else {
			if (existing != null) {
				detachShader(target, existing);
				reverseOverlayMap.remove(target);
				return existing;
			}
			var inactive = new ReverseShader(0.0, 0.0, 0.0);
			return inactive;
		}
	}

	/**
	 * Plays an expanding Seija radial inversion shockwave on `target` (`radius` 0 -> `maxRadius`)
	 * and detaches the temporary `ReverseShader` automatically when finished.
	 */
	public function triggerReverseShockwave(
		target:Drawable,
		cx:Float = 0.5,
		cy:Float = 0.5,
		duration:Float = 0.85,
		maxRadius:Float = 1.45
	):ReverseShader {
		var existing = reverseOverlayMap.get(target);
		var detachOnEnd = (existing == null);
		var shader = existing != null ? existing : attachReverseShader(target, 1.0, false, false);
		shader.setShockwave(cx, cy, 0.002, 0.035);
		shader.intensity = 1.0;

		reverseShockwaves.push({
			target: target,
			shader: shader,
			age: 0.0,
			duration: Math.max(0.1, duration),
			maxRadius: maxRadius,
			detachOnEnd: detachOnEnd
		});

		spawnEffect("seija_reverse_wave", cx * viewWidth, cy * viewHeight, {
			radius: Math.min(viewWidth, viewHeight) * 0.45,
			duration: duration
		});
		return shader;
	}

	/**
	 * Applies chapter-appropriate atmosphere overlays for any MVZ2 area ID
	 * (`day`, `halloween`, `dream`, `nightmare`, `castle`, `mausoleum`, `ship`, `palace`, `mountain`).
	 */
	public function applyChapterPreset(areaId:String, ?overlayParent:Object, ?lightMapTex:Texture):Void {
		clearChapterOverlays();
		switch (normalizeAreaId(areaId)) {
			case "nightmare":
				setNightmareDarknessOverlay(true, true, 0.86, 0.54, null, overlayParent);
			case "mausoleum":
				setVolumeLightOverlay(true, "mausoleum", 0.56, lightMapTex, overlayParent);
			case "ship":
				setVolumeLightOverlay(true, "ship", 0.52, lightMapTex, overlayParent);
			case "palace":
				setVolumeLightOverlay(true, "palace", 0.64, lightMapTex, overlayParent);
			default:
				// day, halloween, dream, castle, mountain: no full-screen darkness/shaft overlay by default
		}
	}

	/** Hides all managed full-screen atmosphere overlays. */
	public function clearChapterOverlays():Void {
		if (darknessOverlayBm != null) darknessOverlayBm.visible = false;
		if (volumeOverlayBm != null) volumeOverlayBm.visible = false;
	}

	// =========================================================================
	// Internal VFX Rendering (All 24 MVZ2 Ch2-Ch7 & Boss Effects)
	// =========================================================================

	function renderEffect(inst:ChapterEffectInstance, t:Float):Void {
		var g = inst.gfx;
		g.clear();

		switch (inst.kind) {
			case "nightmare_portal": drawNightmarePortal(inst, g, t);
			case "scythe_slash": drawScytheSlash(inst, g, t);
			case "slender_static": drawSlenderStatic(inst, g, t);
			case "seija_reverse_wave": drawSeijaReverseWave(inst, g, t);
			case "wither_explosion": drawWitherExplosion(inst, g, t);
			case "wither_beam": drawWitherBeam(inst, g, t);
			case "giant_slam": drawGiantSlam(inst, g, t);
			case "giant_eye_beam": drawGiantEyeBeam(inst, g, t);
			case "dragon_breath": drawDragonBreath(inst, g, t);
			case "dragon_fireball": drawDragonFireball(inst, g, t);
			case "cannon_blast": drawCannonBlast(inst, g, t);
			case "water_splash": drawWaterSplash(inst, g, t);
			case "ink_splatter": drawInkSplatter(inst, g, t);
			case "tentacle_ripple": drawTentacleRipple(inst, g, t);
			case "lightning_chain": drawLightningChain(inst, g, t);
			case "lock_chain": drawLockChain(inst, g, t);
			case "ice_crystal": drawIceCrystal(inst, g, t);
			case "charm_heart": drawCharmHeart(inst, g, t);
			case "sleep_zzz": drawSleepZzz(inst, g, t);
			case "petrify_dust": drawPetrifyDust(inst, g, t);
			case "starshard_burst": drawStarshardBurst(inst, g, t);
			case "evoke_ring": drawEvokeRing(inst, g, t);
			case "heal_plus": drawHealPlus(inst, g, t);
			case "fire_burn": drawFireBurn(inst, g, t);
			default: drawGenericBurst(inst, g, t);
		}
	}

	// 1. nightmare_portal
	function drawNightmarePortal(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var openCurve = t < 0.2 ? easeOutCubic(t / 0.2) : (t > 0.78 ? clampF((1.0 - t) / 0.22, 0.0, 1.0) : 1.0);
		var rx = inst.radius * 0.65 * openCurve;
		var ry = inst.radius * 1.12 * openCurve;
		var alpha = clampF(openCurve * inst.intensity, 0.0, 1.0);
		var spin = inst.age * 3.8 + inst.seed;

		// Outer crimson-violet halo
		g.beginFill(0x520B2B, alpha * 0.42);
		g.drawEllipse(inst.x, inst.y, rx * 1.32, ry * 1.24, 0, 28);
		g.endFill();

		// Swirling jagged petals
		for (k in 0...8) {
			var a = spin + k * (Math.PI * 2.0 / 8.0);
			var a2 = a + 0.38;
			var ox = inst.x + Math.cos(a) * rx * 1.18;
			var oy = inst.y + Math.sin(a) * ry * 1.14;
			g.lineStyle(3.0, (k & 1) == 0 ? inst.color : 0xD81B60, alpha * 0.78);
			g.moveTo(inst.x + Math.cos(a2) * rx * 0.48, inst.y + Math.sin(a2) * ry * 0.48);
			g.lineTo(ox, oy);
		}
		g.lineStyle();

		// Dark nightmare core & glowing crimson rim
		g.beginFill(0x0B0212, alpha * 0.92);
		g.drawEllipse(inst.x, inst.y, rx * 0.86, ry * 0.86, 0, 24);
		g.endFill();

		g.lineStyle(2.5, 0xFF2858, alpha * 0.90);
		g.drawEllipse(inst.x, inst.y, rx * 0.92, ry * 0.92, 0, 24);
		g.lineStyle();

		// Spiraling void motes
		for (p in inst.particles) {
			var pa = p.rot + inst.age * 4.5;
			var pr = p.size * (1.0 - t * 0.55) * openCurve;
			var px = inst.x + Math.cos(pa) * (rx * (0.55 + p.seed * 0.65));
			var py = inst.y + Math.sin(pa) * (ry * (0.55 + p.seed * 0.65));
			g.beginFill(p.color, alpha * 0.85);
			g.drawCircle(px, py, Math.max(1.5, pr), 8);
			g.endFill();
		}
	}

	// 2. scythe_slash
	function drawScytheSlash(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = 1.0 - t * t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var dir = inst.flipX ? -1.0 : 1.0;
		var sweep = easeOutCubic(t);
		var startAng = inst.angle - dir * 1.35 + dir * sweep * 1.15;
		var arcLen = dir * (1.85 - t * 0.85);
		var rOuter = inst.radius * (0.82 + sweep * 0.30);
		var rInner = rOuter * (0.52 + t * 0.34);

		// Outer crimson-violet slash wake
		g.beginFill(inst.color, alpha * 0.55);
		g.drawPieInner(inst.x, inst.y, rOuter, rInner * 0.88, startAng, arcLen, 24);
		g.endFill();

		// Razor white-magenta blade edge
		g.beginFill(0xFFE6F2, alpha * 0.92);
		g.drawPieInner(inst.x, inst.y, rOuter * 1.02, rOuter * 0.84, startAng + arcLen * 0.15, arcLen * 0.78, 20);
		g.endFill();

		// Trailing sparks
		for (p in inst.particles) {
			g.beginFill(p.color, alpha * 0.85);
			g.drawCircle(p.x, p.y, Math.max(1.5, p.size * (1.0 - t)), 8);
			g.endFill();
		}
	}

	// 3. slender_static
	function drawSlenderStatic(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var envelope = t < 0.15 ? (t / 0.15) : (1.0 - (t - 0.15) / 0.85);
		var alpha = clampF(envelope * inst.intensity, 0.0, 1.0);
		var frameTick = Std.int(inst.age * 36.0);
		var minX = inst.fullscreen ? 0.0 : (inst.x - inst.radius);
		var minY = inst.fullscreen ? 0.0 : (inst.y - inst.radius);
		var w = inst.fullscreen ? viewWidth : inst.radius * 2.0;
		var h = inst.fullscreen ? viewHeight : inst.radius * 2.0;

		// Faint dark static wash
		g.beginFill(0x0A0810, alpha * 0.24);
		g.drawRect(minX, minY, w, h);
		g.endFill();

		// Horizontal glitch tear bars
		var barCount = inst.fullscreen ? 26 : 12;
		for (k in 0...barCount) {
			var r1 = hashF(frameTick * 17 + k * 31 + Std.int(inst.seed));
			var r2 = hashF(frameTick * 29 + k * 47 + Std.int(inst.seed) + 3);
			var r3 = hashF(frameTick * 13 + k * 53 + Std.int(inst.seed) + 9);
			var by = minY + r1 * h;
			var bh = 2.0 + r2 * (inst.fullscreen ? 14.0 : 7.0);
			var bx = minX + (r3 - 0.2) * w * 0.5;
			var bw = w * (0.35 + r2 * 0.75);
			var col = r3 > 0.82 ? 0xD81B45 : (r2 > 0.45 ? 0xE6E6EE : 0x1E1A26);
			g.beginFill(col, alpha * (0.22 + r1 * 0.52));
			g.drawRect(bx, by, bw, bh);
			g.endFill();
		}

		// Scanline flicker stripes
		var stepY = inst.fullscreen ? 12.0 : 8.0;
		var yCur = minY + (frameTick % 3) * 4.0;
		g.lineStyle(1.0, 0xFFFFFF, alpha * 0.20);
		while (yCur < minY + h) {
			g.moveTo(minX, yCur);
			g.lineTo(minX + w, yCur);
			yCur += stepY;
		}
		g.lineStyle();
	}

	// 4. seija_reverse_wave
	function drawSeijaReverseWave(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var ease = easeOutCubic(t);
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var r = inst.radius * (0.14 + ease * 0.96);

		// Crimson & cyan opposing inversion rings (Seija signature dual-tone)
		g.lineStyle(6.0 * (1.0 - t * 0.55), 0xFF1F4B, alpha * 0.92);
		g.drawCircle(inst.x, inst.y, r, 36);
		g.lineStyle(4.0 * (1.0 - t * 0.50), 0x1FE8FF, alpha * 0.88);
		g.drawCircle(inst.x, inst.y, r * 0.86, 32);

		// Counter-rotating inverted diamond sigils
		for (d in 0...2) {
			var rot = (d == 0 ? 1.0 : -1.0) * (inst.age * 3.5 + inst.seed);
			var dr = r * (d == 0 ? 0.64 : 0.46);
			g.lineStyle(2.5, d == 0 ? 0xFFFFFF : 0xFF3366, alpha * 0.82);
			for (v in 0...4) {
				var a1 = rot + v * (Math.PI * 0.5);
				var a2 = a1 + Math.PI * 0.5;
				g.moveTo(inst.x + Math.cos(a1) * dr, inst.y + Math.sin(a1) * dr);
				g.lineTo(inst.x + Math.cos(a2) * dr, inst.y + Math.sin(a2) * dr);
			}
		}

		// Axis inversion crossflash
		var crossLen = r * 1.18;
		g.lineStyle(2.0, 0xFFFFFF, alpha * 0.55);
		g.moveTo(inst.x - crossLen, inst.y);
		g.lineTo(inst.x + crossLen, inst.y);
		g.moveTo(inst.x, inst.y - crossLen);
		g.lineTo(inst.x, inst.y + crossLen);
		g.lineStyle();
	}

	// 5. wither_explosion
	function drawWitherExplosion(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var ease = easeOutCubic(t);
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var r = inst.radius * (0.20 + ease * 0.95);

		// Dark obsidian-violet blast cloud
		g.beginFill(0x1E0B2E, alpha * 0.78);
		g.drawCircle(inst.x, inst.y, r * 0.92, 28);
		g.endFill();

		// Expanding purple-magenta shockwave ring
		g.lineStyle(6.0 * fade + 1.5, 0xB84DFF, alpha * 0.92);
		g.drawCircle(inst.x, inst.y, r * 1.10, 32);
		g.lineStyle();

		// Hot pale-lavender core flash
		if (t < 0.45) {
			var coreA = (1.0 - t / 0.45) * alpha;
			g.beginFill(0xF5DDFF, coreA);
			g.drawCircle(inst.x, inst.y, r * 0.48, 20);
			g.endFill();
		}

		// Obsidian shards & soul-smoke puffs
		for (p in inst.particles) {
			var sz = Math.max(2.0, p.size * (1.0 - t * 0.55));
			g.beginFill(p.color, alpha * 0.85);
			g.drawRect(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz);
			g.endFill();
		}
	}

	// 6. wither_beam
	function drawWitherBeam(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var pulse = 0.82 + 0.18 * Math.sin(inst.age * 42.0);
		var fade = t < 0.15 ? (t / 0.15) : (1.0 - (t - 0.15) / 0.85);
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var w = (18.0 + inst.radius * 0.05) * pulse * fade;

		// Outer dark purple sheath
		g.lineStyle(w * 1.8, 0x5B189A, alpha * 0.55);
		g.moveTo(inst.x, inst.y);
		g.lineTo(inst.tx, inst.ty);

		// Inner bright violet beam
		g.lineStyle(w * 0.85, inst.color, alpha * 0.88);
		g.moveTo(inst.x, inst.y);
		g.lineTo(inst.tx, inst.ty);

		// White-hot dark-energy core
		g.lineStyle(Math.max(2.0, w * 0.34), 0xF5E6FF, alpha);
		g.moveTo(inst.x, inst.y);
		g.lineTo(inst.tx, inst.ty);

		// Crackling spiral arc around beam
		drawJaggedBolt(g, inst.x, inst.y, inst.tx, inst.ty, 9, 14.0, 0xD28CFF, alpha * 0.78, 2.0, Std.int(inst.age * 28) + Std.int(inst.seed));
		g.lineStyle();

		// Origin & impact flares
		g.beginFill(0xC77DFF, alpha * 0.85);
		g.drawCircle(inst.x, inst.y, w * 0.95, 16);
		g.drawCircle(inst.tx, inst.ty, w * 1.25, 16);
		g.endFill();
	}

	// 7. giant_slam
	function drawGiantSlam(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var ease = easeOutCubic(t);
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var rx = inst.radius * (0.22 + ease * 1.05);
		var ry = rx * 0.42;

		// Dual ground perspective shockwave rings
		g.lineStyle(7.0 * fade + 1.5, 0xD8C4A0, alpha * 0.88);
		g.drawEllipse(inst.x, inst.y, rx, ry, 0, 32);
		g.lineStyle(3.5 * fade + 1.0, 0x8E7B60, alpha * 0.72);
		g.drawEllipse(inst.x, inst.y, rx * 0.68, ry * 0.68, 0, 24);

		// Radiating ground fissures
		g.lineStyle(2.5, 0x3D3228, alpha * 0.85);
		for (k in 0...7) {
			var a = (k / 7.0) * Math.PI * 2.0 + inst.seed * 0.1;
			var len = rx * (0.55 + hashF(k * 19 + Std.int(inst.seed)) * 0.45);
			var mx = inst.x + Math.cos(a) * len * 0.55;
			var my = inst.y + Math.sin(a) * len * 0.24;
			var ex = inst.x + Math.cos(a + 0.12) * len;
			var ey = inst.y + Math.sin(a + 0.12) * len * 0.42;
			g.moveTo(inst.x, inst.y);
			g.lineTo(mx, my);
			g.lineTo(ex, ey);
		}
		g.lineStyle();

		// Flying stone debris chunks
		for (p in inst.particles) {
			var sz = Math.max(2.0, p.size * (1.0 - t * 0.4));
			g.beginFill(p.color, alpha * 0.90);
			g.drawRect(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz * 0.8);
			g.endFill();
		}
	}

	// 8. giant_eye_beam
	function drawGiantEyeBeam(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = t < 0.12 ? (t / 0.12) : (1.0 - (t - 0.12) / 0.88);
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var pulse = 0.85 + 0.15 * Math.sin(inst.age * 52.0);
		var w = (16.0 + inst.radius * 0.04) * pulse * fade;

		// Outer crimson laser glow
		g.lineStyle(w * 2.0, 0xD9162B, alpha * 0.46);
		g.moveTo(inst.x, inst.y);
		g.lineTo(inst.tx, inst.ty);

		// Mid fiery orange-red plasma
		g.lineStyle(w * 1.0, inst.color, alpha * 0.88);
		g.moveTo(inst.x, inst.y);
		g.lineTo(inst.tx, inst.ty);

		// Incandescent white-gold center
		g.lineStyle(Math.max(2.0, w * 0.42), 0xFFF4D6, alpha);
		g.moveTo(inst.x, inst.y);
		g.lineTo(inst.tx, inst.ty);
		g.lineStyle();

		// Origin eye flare & target scorch flare
		g.beginFill(0xFF4757, alpha * 0.72);
		g.drawCircle(inst.x, inst.y, w * 1.15, 16);
		g.drawCircle(inst.tx, inst.ty, w * 1.45, 16);
		g.endFill();
		g.beginFill(0xFFF6DE, alpha * 0.95);
		g.drawCircle(inst.x, inst.y, w * 0.45, 12);
		g.drawCircle(inst.tx, inst.ty, w * 0.55, 12);
		g.endFill();
	}

	// 9. dragon_breath
	function drawDragonBreath(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = t < 0.15 ? (t / 0.15) : (1.0 - (t - 0.15) / 0.85);
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);

		// Billowing flame cone particles expanding outward
		for (p in inst.particles) {
			var pNorm = clampF(t * 1.15, 0.0, 1.0);
			var r = p.size * (0.45 + pNorm * 1.25);
			g.beginFill(p.color, alpha * 0.56);
			g.drawCircle(p.x, p.y, r, 12);
			g.endFill();
			g.beginFill(0xFFF0B3, alpha * 0.42);
			g.drawCircle(p.x, p.y, r * 0.42, 8);
			g.endFill();
		}

		// Hot throat flare at origin
		g.beginFill(0xFFAA22, alpha * 0.75);
		g.drawCircle(inst.x, inst.y, 16.0 * fade + 6.0, 14);
		g.endFill();
	}

	// 10. dragon_fireball
	function drawDragonFireball(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var ease = easeOutCubic(t);
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var r = inst.radius * (0.25 + ease * 0.95);

		// Outer crimson blast glow
		g.beginFill(0xE8321A, alpha * 0.55);
		g.drawCircle(inst.x, inst.y, r, 26);
		g.endFill();

		// Expanding amber ring
		g.lineStyle(5.5 * fade + 1.0, 0xFF9E1B, alpha * 0.92);
		g.drawCircle(inst.x, inst.y, r * 1.12, 28);
		g.lineStyle();

		// Bright orange-gold core
		g.beginFill(0xFFD24D, alpha * 0.85);
		g.drawCircle(inst.x, inst.y, r * 0.58 * (1.0 - t * 0.35), 20);
		g.endFill();

		// Rising cinder sparks
		for (p in inst.particles) {
			g.beginFill(p.color, alpha * 0.90);
			g.drawCircle(p.x, p.y, Math.max(1.8, p.size * (1.0 - t * 0.65)), 8);
			g.endFill();
		}
	}

	// 11. cannon_blast
	function drawCannonBlast(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var ease = easeOutCubic(t);
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var r = inst.radius * (0.22 + ease * 0.95);

		// Concussive shock ring
		g.lineStyle(4.5 * fade + 1.0, 0xFFE6A3, alpha * 0.85);
		g.drawCircle(inst.x, inst.y, r * 1.15, 24);
		g.lineStyle();

		// Initial muzzle flash
		if (t < 0.35) {
			var fA = (1.0 - t / 0.35) * alpha;
			g.beginFill(0xFFF6D4, fA * 0.95);
			g.drawCircle(inst.x, inst.y, r * 0.62, 18);
			g.endFill();
		}

		// Gunpowder smoke puffs & sparks
		for (p in inst.particles) {
			var puffR = p.size * (0.65 + ease * 0.95);
			g.beginFill(p.color, alpha * 0.68);
			g.drawCircle(p.x, p.y, puffR, 12);
			g.endFill();
		}
	}

	// 12. water_splash
	function drawWaterSplash(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var ease = easeOutCubic(t);
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);

		// 3 concentric water surface ripples
		for (k in 0...3) {
			var kt = clampF(t * 1.25 - k * 0.14, 0.0, 1.0);
			if (kt <= 0.0) continue;
			var ka = (1.0 - kt) * alpha;
			var rx = inst.radius * (0.25 + easeOutCubic(kt) * 0.95);
			var ry = rx * 0.36;
			g.lineStyle(2.5 * (1.0 - kt) + 0.8, k == 0 ? 0xE6FAFF : inst.color, ka * 0.88);
			g.drawEllipse(inst.x, inst.y, rx, ry, 0, 26);
		}
		g.lineStyle();

		// Arcing water droplets
		for (p in inst.particles) {
			var dr = Math.max(1.6, p.size * (1.0 - t * 0.45));
			g.beginFill(p.color, alpha * 0.90);
			g.drawCircle(p.x, p.y, dr, 8);
			g.endFill();
		}
	}

	// 13. ink_splatter
	function drawInkSplatter(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var spreadEase = t < 0.2 ? easeOutCubic(t / 0.2) : 1.0;
		var fade = t < 0.6 ? 1.0 : clampF((1.0 - t) / 0.4, 0.0, 1.0);
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var baseR = inst.radius * (0.40 + spreadEase * 0.55);

		// Central organic ink blotch
		g.beginFill(inst.color, alpha * 0.90);
		g.drawCircle(inst.x, inst.y, baseR * 0.62, 20);
		for (p in inst.particles) {
			var sz = p.size * spreadEase;
			g.drawCircle(p.x, p.y, sz, 12);
		}
		g.endFill();

		// Subtle indigo-gloss specular rim
		g.beginFill(0x4A3A7A, alpha * 0.35);
		g.drawEllipse(inst.x - baseR * 0.18, inst.y - baseR * 0.18, baseR * 0.22, baseR * 0.12, -0.4, 12);
		g.endFill();
	}

	// 14. tentacle_ripple
	function drawTentacleRipple(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var spin = inst.age * 4.2 + inst.seed;

		// Swirling whirlpool rings
		for (k in 0...3) {
			var kt = clampF(t * 1.15 - k * 0.12, 0.0, 1.0);
			var rx = inst.radius * (0.30 + easeOutCubic(kt) * 0.85);
			var ry = rx * 0.40;
			g.lineStyle(3.0 * (1.0 - kt) + 1.0, (k & 1) == 0 ? inst.color : 0xA26BFF, (1.0 - kt) * alpha * 0.88);
			g.drawEllipse(inst.x, inst.y, rx, ry, 0, 26);
		}

		// Swirling foam arcs
		g.lineStyle(2.5, 0xD8F8FF, alpha * 0.82);
		for (s in 0...4) {
			var a = spin + s * (Math.PI * 0.5);
			var r = inst.radius * (0.38 + t * 0.42);
			g.moveTo(inst.x + Math.cos(a) * r, inst.y + Math.sin(a) * r * 0.40);
			g.lineTo(inst.x + Math.cos(a + 0.55) * r * 1.08, inst.y + Math.sin(a + 0.55) * r * 0.43);
		}
		g.lineStyle();

		// Spray droplets
		for (p in inst.particles) {
			g.beginFill(p.color, alpha * 0.85);
			g.drawCircle(p.x, p.y, Math.max(1.5, p.size * (1.0 - t * 0.4)), 8);
			g.endFill();
		}
	}

	// 15. lightning_chain
	function drawLightningChain(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var frameSeed = Std.int(inst.age * 30.0) + Std.int(inst.seed);

		if (inst.points != null && inst.points.length >= 2) {
			for (k in 0...inst.points.length - 1) {
				var a = inst.points[k];
				var b = inst.points[k + 1];
				drawJaggedBolt(g, a.x, a.y, b.x, b.y, 7, 15.0, inst.color, alpha * 0.55, 6.0, frameSeed + k * 17);
				drawJaggedBolt(g, a.x, a.y, b.x, b.y, 7, 12.0, 0xE8FDFF, alpha, 2.2, frameSeed + k * 17);
				g.beginFill(0xFFFFFF, alpha * 0.85);
				g.drawCircle(b.x, b.y, 6.0 * fade + 2.0, 10);
				g.endFill();
			}
		} else {
			drawJaggedBolt(g, inst.x, inst.y, inst.tx, inst.ty, 9, 18.0, inst.color, alpha * 0.55, 7.0, frameSeed);
			drawJaggedBolt(g, inst.x, inst.y, inst.tx, inst.ty, 9, 14.0, 0xF0FEFF, alpha, 2.4, frameSeed);
			g.beginFill(inst.color, alpha * 0.72);
			g.drawCircle(inst.x, inst.y, 10.0 * fade + 3.0, 12);
			g.drawCircle(inst.tx, inst.ty, 13.0 * fade + 3.0, 12);
			g.endFill();
		}
		g.lineStyle();
	}

	// 16. lock_chain
	function drawLockChain(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var snap = t < 0.25 ? easeOutCubic(t / 0.25) : 1.0;
		var fade = t < 0.7 ? 1.0 : clampF((1.0 - t) / 0.3, 0.0, 1.0);
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);

		var dx = inst.tx - inst.x;
		var dy = inst.ty - inst.y;
		var dist = Math.sqrt(dx * dx + dy * dy);
		if (dist < 12.0) {
			// Crossed shackle chains around target
			var r = inst.radius * snap;
			drawChainLine(g, inst.x - r, inst.y - r * 0.65, inst.x + r, inst.y + r * 0.65, alpha);
			drawChainLine(g, inst.x - r, inst.y + r * 0.65, inst.x + r, inst.y - r * 0.65, alpha);
		} else {
			var curX = inst.x + dx * snap;
			var curY = inst.y + dy * snap;
			drawChainLine(g, inst.x, inst.y, curX, curY, alpha);
		}

		// Golden keyhole padlock seal flash at center/target
		var cx = dist < 12.0 ? inst.x : inst.tx;
		var cy = dist < 12.0 ? inst.y : inst.ty;
		g.beginFill(0xFFD54F, alpha * 0.85);
		g.drawCircle(cx, cy, 10.0 * snap, 14);
		g.endFill();
		g.beginFill(0x221C16, alpha * 0.92);
		g.drawCircle(cx, cy - 2.0, 3.2 * snap, 10);
		g.drawRect(cx - 1.8 * snap, cy - 1.0, 3.6 * snap, 6.5 * snap);
		g.endFill();
	}

	// 17. ice_crystal
	function drawIceCrystal(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var pop = t < 0.22 ? easeOutCubic(t / 0.22) : 1.0;
		var fade = 1.0 - t * t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var r = inst.radius * (0.45 + pop * 0.55);
		var rot = inst.age * 0.9 + inst.seed;

		// Soft icy aura
		g.beginFill(inst.color, alpha * 0.28);
		g.drawCircle(inst.x, inst.y, r * 0.95, 20);
		g.endFill();

		// 6-pointed frost snowflake geometry
		g.lineStyle(2.8, 0xE6FBFF, alpha * 0.95);
		for (k in 0...6) {
			var a = rot + k * (Math.PI / 3.0);
			var ex = inst.x + Math.cos(a) * r;
			var ey = inst.y + Math.sin(a) * r;
			g.moveTo(inst.x, inst.y);
			g.lineTo(ex, ey);
			// Crystalline side barbs
			var bx = inst.x + Math.cos(a) * (r * 0.62);
			var by = inst.y + Math.sin(a) * (r * 0.62);
			var barb = r * 0.26;
			g.moveTo(bx, by);
			g.lineTo(bx + Math.cos(a + 0.65) * barb, by + Math.sin(a + 0.65) * barb);
			g.moveTo(bx, by);
			g.lineTo(bx + Math.cos(a - 0.65) * barb, by + Math.sin(a - 0.65) * barb);
		}
		g.lineStyle();

		// Popping diamond shards
		for (p in inst.particles) {
			drawDiamond(g, p.x, p.y, Math.max(2.0, p.size * (1.0 - t * 0.5)), p.color, alpha * 0.9);
		}
	}

	// 18. charm_heart
	function drawCharmHeart(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = t < 0.15 ? (t / 0.15) : (1.0 - (t - 0.15) / 0.85);
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);

		for (p in inst.particles) {
			var sway = Math.sin(inst.age * 5.2 + p.seed * 6.283) * 8.0;
			var sz = p.size * (0.75 + Math.sin(t * Math.PI) * 0.35);
			drawVectorHeart(g, p.x + sway, p.y, sz, p.color, alpha * 0.92);
		}
	}

	// 19. sleep_zzz
	function drawSleepZzz(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = t < 0.18 ? (t / 0.18) : (1.0 - (t - 0.18) / 0.82);
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);

		for (k in 0...inst.particles.length) {
			var p = inst.particles[k];
			var kt = clampF(t * 1.25 - k * 0.16, 0.0, 1.0);
			if (kt <= 0.0) continue;
			var za = (1.0 - kt) * alpha;
			var sway = Math.sin(inst.age * 3.2 + k * 1.7) * 7.0;
			var zx = inst.x + sway + k * 11.0;
			var zy = inst.y - kt * (inst.radius * 1.15) - k * 8.0;
			var sz = (8.0 + kt * 9.0) * (0.8 + k * 0.15);
			drawVectorZ(g, zx, zy, sz, p.color, za);
		}
	}

	// 20. petrify_dust
	function drawPetrifyDust(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var ease = easeOutCubic(t);
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);

		// Swirling stone dust ring
		g.lineStyle(3.0 * fade + 1.0, 0xB8B8C2, alpha * 0.72);
		g.drawEllipse(inst.x, inst.y, inst.radius * (0.35 + ease * 0.65), inst.radius * 0.35 * (0.35 + ease * 0.65), 0, 22);
		g.lineStyle();

		for (p in inst.particles) {
			var sz = p.size * (0.7 + ease * 0.5);
			g.beginFill(p.color, alpha * 0.72);
			if (p.seed > 0.5) {
				g.drawCircle(p.x, p.y, sz, 10);
			} else {
				g.drawRect(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz);
			}
			g.endFill();
		}
	}

	// 21. starshard_burst
	function drawStarshardBurst(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var ease = easeOutCubic(t);
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var r = inst.radius * (0.30 + ease * 0.85);
		var spin = inst.age * 2.6 + inst.seed;

		// Expanding starlight halo
		g.lineStyle(3.5 * fade + 1.0, inst.color, alpha * 0.88);
		g.drawCircle(inst.x, inst.y, r, 28);
		g.lineStyle();

		// 8-point starburst rays
		for (k in 0...8) {
			var a = spin + k * (Math.PI * 0.25);
			var rayLen = r * ((k & 1) == 0 ? 1.15 : 0.72);
			g.lineStyle((k & 1) == 0 ? 3.5 : 2.0, (k & 1) == 0 ? 0xFFF7C2 : inst.color, alpha * 0.92);
			g.moveTo(inst.x, inst.y);
			g.lineTo(inst.x + Math.cos(a) * rayLen, inst.y + Math.sin(a) * rayLen);
		}
		g.lineStyle();

		// Radiant core + twinkling star motes
		g.beginFill(0xFFFFFF, alpha * 0.92);
		g.drawCircle(inst.x, inst.y, r * 0.24 * fade + 3.0, 14);
		g.endFill();
		for (p in inst.particles) {
			drawDiamond(g, p.x, p.y, Math.max(2.0, p.size * (1.0 - t * 0.5)), p.color, alpha * 0.92);
		}
	}

	// 22. evoke_ring
	function drawEvokeRing(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var ease = easeOutCubic(t);
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var r = inst.radius * (0.22 + ease * 0.98);
		var spin = inst.age * 4.0 + inst.seed;

		// Vertical radiant evocation pillar
		var pillarW = inst.radius * 0.52 * (1.0 - t * 0.55);
		g.beginFill(inst.color, alpha * 0.34);
		g.drawRect(inst.x - pillarW * 0.5, inst.y - inst.radius * 1.9, pillarW, inst.radius * 2.1);
		g.endFill();

		// Double expanding golden halo rings
		g.lineStyle(5.0 * fade + 1.2, 0xFFE66D, alpha * 0.95);
		g.drawCircle(inst.x, inst.y, r, 32);
		g.lineStyle(2.5 * fade + 0.8, 0xFFFFFF, alpha * 0.82);
		g.drawCircle(inst.x, inst.y, r * 0.74, 26);

		// Orbiting rune ticks
		g.lineStyle(2.5, 0xFFF3B0, alpha * 0.9);
		for (k in 0...6) {
			var a = spin + k * (Math.PI / 3.0);
			g.moveTo(inst.x + Math.cos(a) * (r * 0.64), inst.y + Math.sin(a) * (r * 0.64));
			g.lineTo(inst.x + Math.cos(a) * (r * 0.84), inst.y + Math.sin(a) * (r * 0.84));
		}
		g.lineStyle();

		for (p in inst.particles) {
			drawDiamond(g, p.x, p.y, Math.max(2.0, p.size * fade), p.color, alpha * 0.9);
		}
	}

	// 23. heal_plus
	function drawHealPlus(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = t < 0.18 ? (t / 0.18) : (1.0 - (t - 0.18) / 0.82);
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);

		// Soft ascending healing ring
		var r = inst.radius * (0.45 + easeOutCubic(t) * 0.55);
		g.lineStyle(2.5, inst.color, alpha * 0.62);
		g.drawEllipse(inst.x, inst.y - t * 24.0, r * 0.72, r * 0.28, 0, 22);
		g.lineStyle();

		// Rising emerald `+` crosses
		for (p in inst.particles) {
			var sz = p.size * (0.85 + Math.sin(t * Math.PI) * 0.25);
			var arm = sz * 0.34;
			g.beginFill(p.color, alpha * 0.95);
			g.drawRect(p.x - sz, p.y - arm, sz * 2.0, arm * 2.0);
			g.drawRect(p.x - arm, p.y - sz, arm * 2.0, sz * 2.0);
			g.endFill();
		}
	}

	// 24. fire_burn
	function drawFireBurn(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = t < 0.15 ? (t / 0.15) : (1.0 - (t - 0.15) / 0.85);
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		var flicker = 0.88 + 0.12 * Math.sin(inst.age * 28.0 + inst.seed);
		var r = inst.radius * 0.55 * flicker;

		// Multi-tongue layered flickering flame
		for (k in 0...3) {
			var ox = (k - 1) * r * 0.52;
			var sway = Math.sin(inst.age * 16.0 + k * 2.1 + inst.seed) * 4.5;
			var h = r * (k == 1 ? 1.55 : 1.12);
			g.beginFill(inst.color, alpha * 0.62);
			g.drawEllipse(inst.x + ox + sway * 0.5, inst.y - h * 0.38, r * 0.56, h * 0.68, 0, 14);
			g.endFill();
			g.beginFill(0xFFE066, alpha * 0.78);
			g.drawEllipse(inst.x + ox + sway * 0.7, inst.y - h * 0.28, r * 0.28, h * 0.42, 0, 10);
			g.endFill();
		}

		// Rising ember sparks
		for (p in inst.particles) {
			g.beginFill(p.color, alpha * 0.90);
			g.drawCircle(p.x, p.y, Math.max(1.5, p.size * (1.0 - t * 0.6)), 8);
			g.endFill();
		}
	}

	function drawGenericBurst(inst:ChapterEffectInstance, g:Graphics, t:Float):Void {
		var fade = 1.0 - t;
		var alpha = clampF(fade * inst.intensity, 0.0, 1.0);
		g.lineStyle(3.0 * fade + 1.0, inst.color, alpha * 0.85);
		g.drawCircle(inst.x, inst.y, inst.radius * (0.2 + easeOutCubic(t) * 0.8), 20);
		g.lineStyle();
		for (p in inst.particles) {
			g.beginFill(p.color, alpha * 0.88);
			g.drawCircle(p.x, p.y, Math.max(1.5, p.size * fade), 8);
			g.endFill();
		}
	}

	// =========================================================================
	// Drawing Primitives & Particle Helpers
	// =========================================================================

	function drawJaggedBolt(
		g:Graphics,
		x0:Float, y0:Float,
		x1:Float, y1:Float,
		segments:Int,
		jitter:Float,
		color:Int,
		alpha:Float,
		width:Float,
		seed:Int
	):Void {
		var dx = x1 - x0;
		var dy = y1 - y0;
		var len = Math.sqrt(dx * dx + dy * dy);
		var nx = len > 0.001 ? (-dy / len) : 0.0;
		var ny = len > 0.001 ? (dx / len) : 1.0;

		g.lineStyle(width, color, alpha);
		g.moveTo(x0, y0);
		for (i in 1...segments) {
			var frac = i / segments;
			var off = (hashF(seed + i * 37) - 0.5) * 2.0 * jitter;
			g.lineTo(x0 + dx * frac + nx * off, y0 + dy * frac + ny * off);
		}
		g.lineTo(x1, y1);
	}

	function drawChainLine(g:Graphics, x0:Float, y0:Float, x1:Float, y1:Float, alpha:Float):Void {
		var dx = x1 - x0;
		var dy = y1 - y0;
		var len = Math.sqrt(dx * dx + dy * dy);
		if (len < 1.0) return;
		var ang = Math.atan2(dy, dx);
		var step = 12.0;
		var links = Std.int(Math.max(1, Math.floor(len / step)));
		for (i in 0...links) {
			var frac = (i + 0.5) / links;
			var lx = x0 + dx * frac;
			var ly = y0 + dy * frac;
			var even = (i & 1) == 0;
			g.lineStyle(2.4, even ? 0xB8C2CC : 0x6E7884, alpha * 0.92);
			g.drawEllipse(lx, ly, even ? 6.5 : 4.5, even ? 3.5 : 2.5, ang, 10);
		}
		g.lineStyle();
	}

	function drawDiamond(g:Graphics, cx:Float, cy:Float, r:Float, color:Int, alpha:Float):Void {
		g.beginFill(color, alpha);
		g.moveTo(cx, cy - r);
		g.lineTo(cx + r * 0.72, cy);
		g.lineTo(cx, cy + r);
		g.lineTo(cx - r * 0.72, cy);
		g.lineTo(cx, cy - r);
		g.endFill();
	}

	function drawVectorHeart(g:Graphics, cx:Float, cy:Float, s:Float, color:Int, alpha:Float):Void {
		g.beginFill(color, alpha);
		g.drawCircle(cx - s * 0.42, cy - s * 0.25, s * 0.52, 10);
		g.drawCircle(cx + s * 0.42, cy - s * 0.25, s * 0.52, 10);
		g.moveTo(cx - s * 0.90, cy - s * 0.08);
		g.lineTo(cx + s * 0.90, cy - s * 0.08);
		g.lineTo(cx, cy + s * 1.02);
		g.lineTo(cx - s * 0.90, cy - s * 0.08);
		g.endFill();
	}

	function drawVectorZ(g:Graphics, cx:Float, cy:Float, s:Float, color:Int, alpha:Float):Void {
		var h = s * 0.55;
		g.lineStyle(Math.max(2.0, s * 0.18), color, alpha);
		g.moveTo(cx - h, cy - h);
		g.lineTo(cx + h, cy - h);
		g.lineTo(cx - h, cy + h);
		g.lineTo(cx + h, cy + h);
		g.lineStyle();
	}

	function buildSubParticles(
		kind:String,
		radius:Float,
		angle:Float,
		spread:Float,
		color:Int,
		count:Int,
		x:Float, y:Float,
		tx:Float, ty:Float
	):Array<FxSubParticle> {
		var list:Array<FxSubParticle> = [];
		for (i in 0...count) {
			var rA = nextRand();
			var rB = nextRand();
			var rC = nextRand();
			var px = x;
			var py = y;
			var vx = 0.0;
			var vy = 0.0;
			var grav = 0.0;
			var sz = 4.0 + rC * 4.0;
			var col = color;

			switch (kind) {
				case "dragon_breath":
					var a = angle + (rA - 0.5) * spread * 2.0;
					var spd = (140.0 + rB * 220.0) * (radius / 180.0);
					vx = Math.cos(a) * spd;
					vy = Math.sin(a) * spd - 12.0;
					sz = 10.0 + rC * 14.0;
					col = rB > 0.55 ? 0xFF7B1F : (rB > 0.25 ? 0xE62A17 : 0xFFC93C);
				case "water_splash", "tentacle_ripple":
					var a = -Math.PI * (0.18 + rA * 0.64);
					var spd = 75.0 + rB * 135.0;
					vx = Math.cos(a) * spd;
					vy = Math.sin(a) * spd;
					grav = 380.0;
					sz = 3.0 + rC * 4.0;
					col = rA > 0.5 ? 0xE8FCFF : color;
				case "ink_splatter":
					var a = rA * Math.PI * 2.0;
					var dist = radius * (0.28 + rB * 0.68);
					px = x + Math.cos(a) * dist;
					py = y + Math.sin(a) * dist * 0.82;
					sz = 4.0 + rC * (radius * 0.22);
				case "giant_slam":
					var a = -Math.PI * (0.12 + rA * 0.76);
					var spd = 90.0 + rB * 180.0;
					vx = Math.cos(a) * spd;
					vy = Math.sin(a) * spd;
					grav = 480.0;
					sz = 5.0 + rC * 6.0;
					col = rB > 0.5 ? 0x9C8B74 : 0x615548;
				case "cannon_blast":
					var a = angle + (rA - 0.5) * 1.1;
					var spd = 70.0 + rB * 170.0;
					vx = Math.cos(a) * spd;
					vy = Math.sin(a) * spd - 20.0;
					sz = 7.0 + rC * 12.0;
					col = rB > 0.68 ? 0xFFBE44 : 0x6E6A66;
				case "wither_explosion":
					var a = rA * Math.PI * 2.0;
					var spd = 65.0 + rB * 170.0;
					vx = Math.cos(a) * spd;
					vy = Math.sin(a) * spd - 25.0;
					grav = 180.0;
					sz = 4.0 + rC * 6.0;
					col = rB > 0.5 ? 0xC77DFF : 0x2A1438;
				case "charm_heart", "heal_plus":
					px = x + (rA - 0.5) * radius * 0.9;
					py = y + (rB - 0.5) * radius * 0.4;
					vx = (rC - 0.5) * 20.0;
					vy = -(42.0 + rB * 48.0);
					sz = 5.0 + rC * 4.0;
				case "petrify_dust":
					var a = rA * Math.PI * 2.0;
					vx = Math.cos(a) * (35.0 + rB * 75.0);
					vy = Math.sin(a) * (25.0 + rB * 55.0) - 18.0;
					grav = 140.0;
					sz = 5.0 + rC * 7.0;
					col = rB > 0.45 ? 0xA6A6B2 : 0x6E6E78;
				case "fire_burn":
					px = x + (rA - 0.5) * radius * 0.7;
					py = y + (rB - 0.5) * 10.0;
					vx = (rC - 0.5) * 32.0;
					vy = -(55.0 + rB * 85.0);
					sz = 2.5 + rC * 3.5;
					col = rB > 0.5 ? 0xFFE066 : color;
				default:
					var a = rA * Math.PI * 2.0;
					var spd = 50.0 + rB * 125.0;
					vx = Math.cos(a) * spd;
					vy = Math.sin(a) * spd;
					sz = 3.0 + rC * 4.5;
					col = rA > 0.55 ? 0xFFFFFF : color;
			}

			list.push({
				x: px, y: py,
				vx: vx, vy: vy,
				gravity: grav,
				size: sz,
				rot: rA * Math.PI * 2.0,
				vrot: (rB - 0.5) * 6.0,
				color: col,
				seed: rC
			});
		}
		return list;
	}

	function stepSubParticles(inst:ChapterEffectInstance, dt:Float):Void {
		if (inst.kind == "ink_splatter" || inst.kind == "nightmare_portal" || inst.kind == "sleep_zzz") return;
		for (p in inst.particles) {
			p.vy += p.gravity * dt;
			p.x += p.vx * dt;
			p.y += p.vy * dt;
			p.rot += p.vrot * dt;
		}
	}

	function emitImpactFeedback(inst:ChapterEffectInstance):Void {
		switch (inst.kind) {
			case "wither_explosion":
				triggerShake(11.0, 0.42);
				pushFlash(inst.x, inst.y, inst.radius * 2.2, 0.75, 0.30, 1.0, 0.42);
			case "giant_slam":
				triggerShake(12.0, 0.45);
				pushFlash(inst.x, inst.y, inst.radius * 1.6, 1.0, 0.86, 0.62, 0.26);
			case "dragon_fireball":
				triggerShake(9.5, 0.36);
				pushFlash(inst.x, inst.y, inst.radius * 2.4, 1.0, 0.55, 0.16, 0.42);
			case "cannon_blast":
				triggerShake(8.0, 0.30);
				pushFlash(inst.x, inst.y, inst.radius * 2.0, 1.0, 0.80, 0.38, 0.30);
			case "seija_reverse_wave":
				triggerShake(6.5, 0.28);
				pushFlash(inst.x, inst.y, inst.radius * 2.0, 1.0, 0.20, 0.45, 0.38);
			case "giant_eye_beam":
				pushFlash(inst.tx, inst.ty, 130.0, 1.0, 0.28, 0.18, 0.34);
			case "wither_beam":
				pushFlash(inst.tx, inst.ty, 125.0, 0.72, 0.30, 1.0, 0.34);
			case "lightning_chain":
				pushFlash(inst.tx, inst.ty, 120.0, 0.45, 0.90, 1.0, 0.24);
			case "starshard_burst", "evoke_ring":
				pushFlash(inst.x, inst.y, inst.radius * 2.2, 1.0, 0.92, 0.40, 0.42);
			case "nightmare_portal":
				pushFlash(inst.x, inst.y, inst.radius * 1.8, 0.90, 0.16, 0.38, 0.45);
			case "dragon_breath", "fire_burn":
				pushFlash(inst.x, inst.y, inst.radius * 1.3, 1.0, 0.52, 0.15, 0.30);
			default:
		}
	}

	function triggerShake(amp:Float, dur:Float):Void {
		if (amp >= screenShakeAmp || screenShakeTime <= 0.02) {
			screenShakeAmp = amp;
			screenShakeTime = Math.max(screenShakeTime, dur);
			screenShakeMaxTime = Math.max(screenShakeTime, dur);
		}
	}

	function pushFlash(x:Float, y:Float, radius:Float, r:Float, g:Float, b:Float, life:Float):Void {
		flashLights.push({
			x: x, y: y, radius: radius,
			r: r, g: g, b: b,
			life: life, maxLife: life
		});
	}

	// =========================================================================
	// Defaults & Utility Helpers
	// =========================================================================

	static function normalizeKind(s:String):String {
		var low = StringTools.trim(s).toLowerCase();
		var idx = low.indexOf(":");
		return idx >= 0 ? low.substr(idx + 1) : low;
	}

	static function normalizeAreaId(s:String):String {
		if (s == null) return "";
		var low = StringTools.trim(s).toLowerCase();
		var idx = low.indexOf(":");
		return idx >= 0 ? low.substr(idx + 1) : low;
	}

	static function getDefaultDuration(kind:String):Float {
		return switch (kind) {
			case "nightmare_portal": 1.15;
			case "scythe_slash": 0.34;
			case "slender_static": 0.48;
			case "seija_reverse_wave": 0.72;
			case "wither_explosion": 0.65;
			case "wither_beam": 0.45;
			case "giant_slam": 0.58;
			case "giant_eye_beam": 0.52;
			case "dragon_breath": 0.62;
			case "dragon_fireball": 0.56;
			case "cannon_blast": 0.50;
			case "water_splash": 0.55;
			case "ink_splatter": 1.25;
			case "tentacle_ripple": 0.75;
			case "lightning_chain": 0.30;
			case "lock_chain": 0.65;
			case "ice_crystal": 0.58;
			case "charm_heart": 0.95;
			case "sleep_zzz": 1.20;
			case "petrify_dust": 0.72;
			case "starshard_burst": 0.60;
			case "evoke_ring": 0.68;
			case "heal_plus": 0.85;
			case "fire_burn": 0.52;
			default: 0.45;
		};
	}

	static function getDefaultRadius(kind:String):Float {
		return switch (kind) {
			case "nightmare_portal": 54.0;
			case "scythe_slash": 76.0;
			case "slender_static": 140.0;
			case "seija_reverse_wave": 165.0;
			case "wither_explosion": 88.0;
			case "wither_beam": 340.0;
			case "giant_slam": 115.0;
			case "giant_eye_beam": 420.0;
			case "dragon_breath": 220.0;
			case "dragon_fireball": 82.0;
			case "cannon_blast": 74.0;
			case "water_splash": 48.0;
			case "ink_splatter": 72.0;
			case "tentacle_ripple": 62.0;
			case "lightning_chain": 160.0;
			case "lock_chain": 52.0;
			case "ice_crystal": 44.0;
			case "charm_heart": 42.0;
			case "sleep_zzz": 46.0;
			case "petrify_dust": 50.0;
			case "starshard_burst": 64.0;
			case "evoke_ring": 74.0;
			case "heal_plus": 44.0;
			case "fire_burn": 36.0;
			default: 48.0;
		};
	}

	static function getDefaultColor(kind:String):Int {
		return switch (kind) {
			case "nightmare_portal": 0xA8144D;
			case "scythe_slash": 0xD81B60;
			case "slender_static": 0xD0D0D8;
			case "seija_reverse_wave": 0xFF1F4B;
			case "wither_explosion": 0x9B4DFF;
			case "wither_beam": 0x9B4DFF;
			case "giant_slam": 0xCBB799;
			case "giant_eye_beam": 0xFF3824;
			case "dragon_breath": 0xFF6B1A;
			case "dragon_fireball": 0xFF7B1F;
			case "cannon_blast": 0xFFB84D;
			case "water_splash": 0x5AD2FF;
			case "ink_splatter": 0x120D1F;
			case "tentacle_ripple": 0x3FD2E6;
			case "lightning_chain": 0x4CE4FF;
			case "lock_chain": 0xB8C2CC;
			case "ice_crystal": 0x7CE8FF;
			case "charm_heart": 0xFF4DA6;
			case "sleep_zzz": 0xA6B8FF;
			case "petrify_dust": 0x9E9EAA;
			case "starshard_burst": 0xFFD94A;
			case "evoke_ring": 0xFFDF5C;
			case "heal_plus": 0x3DF57A;
			case "fire_burn": 0xFF5A1F;
			default: 0xFFFFFF;
		};
	}

	static function defaultAngleFor(kind:String):Float {
		return switch (kind) {
			case "wither_beam", "giant_eye_beam", "dragon_breath": Math.PI;
			default: 0.0;
		};
	}

	static function defaultCountFor(kind:String):Int {
		return switch (kind) {
			case "dragon_breath": 18;
			case "wither_explosion", "cannon_blast", "giant_slam", "petrify_dust": 12;
			case "water_splash", "ink_splatter", "tentacle_ripple", "dragon_fireball": 10;
			case "nightmare_portal", "starshard_burst", "evoke_ring", "ice_crystal", "fire_burn": 8;
			case "scythe_slash", "charm_heart", "heal_plus": 5;
			case "sleep_zzz": 3;
			default: 6;
		};
	}

	static function isAdditiveByDefault(kind:String):Bool {
		return switch (kind) {
			case "ink_splatter", "petrify_dust", "giant_slam", "lock_chain", "slender_static", "sleep_zzz": false;
			default: true;
		};
	}

	static function optFloat(opts:Dynamic, field:String, fallback:Float):Float {
		if (opts == null || !Reflect.hasField(opts, field)) return fallback;
		var v:Dynamic = Reflect.field(opts, field);
		if (v == null) return fallback;
		var f:Float = Std.isOfType(v, Float) || Std.isOfType(v, Int) ? cast v : Std.parseFloat(Std.string(v));
		return Math.isNaN(f) ? fallback : f;
	}

	static function optInt(opts:Dynamic, field:String, fallback:Int):Int {
		if (opts == null || !Reflect.hasField(opts, field)) return fallback;
		var v:Dynamic = Reflect.field(opts, field);
		if (v == null) return fallback;
		if (Std.isOfType(v, Int)) return cast v;
		if (Std.isOfType(v, Float)) return Std.int(cast v);
		var p = Std.parseInt(Std.string(v));
		return p != null ? p : fallback;
	}

	static function optBool(opts:Dynamic, field:String, fallback:Bool):Bool {
		if (opts == null || !Reflect.hasField(opts, field)) return fallback;
		var v:Dynamic = Reflect.field(opts, field);
		if (v == null) return fallback;
		return Std.isOfType(v, Bool) ? cast v : fallback;
	}

	static function optPoints(opts:Dynamic):Null<Array<{x:Float, y:Float}>> {
		if (opts == null || !Reflect.hasField(opts, "points")) return null;
		var v:Dynamic = Reflect.field(opts, "points");
		if (v == null || !Std.isOfType(v, Array)) return null;
		return cast v;
	}

	static inline function easeOutCubic(t:Float):Float {
		var inv = 1.0 - clampF(t, 0.0, 1.0);
		return 1.0 - inv * inv * inv;
	}

	static inline function clampF(v:Float, lo:Float, hi:Float):Float {
		return v < lo ? lo : (v > hi ? hi : v);
	}

	function nextRand():Float {
		rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF;
		return rngState / 2147483647.0;
	}

	static inline function hashF(n:Int):Float {
		var x = (n ^ 61) ^ (n >> 16);
		x = x + (x << 3);
		x = x ^ (x >> 4);
		x = x * 0x27d4eb2d;
		x = x ^ (x >> 15);
		return (x & 0x7FFFFFFF) / 2147483647.0;
	}
}
