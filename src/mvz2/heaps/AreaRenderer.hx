package mvz2.heaps;

import h2d.Bitmap;
import h2d.Object;
import h2d.Tile;
import h3d.mat.Texture;
import mvz2.heaps.shaders.EntityShader;
import mvz2.heaps.shaders.NightmareDarknessShader;
import mvz2.heaps.shaders.PoolShader;
import mvz2.heaps.shaders.ReverseShader;
import mvz2.heaps.shaders.VolumeLightShader;
import mvz2.vanilla.stages.AreaMechanics;
import mvz2.vanilla.stages.AreaMechanics.AreaRuntimeState;
import mvz2.vanilla.stages.AreaMechanics.AreaSpec;

typedef AreaColorRGBA = {
	r:Float,
	g:Float,
	b:Float,
	a:Float
};

typedef AreaLightDef = {
	name:String,
	worldX:Float,
	worldY:Float,
	radiusX:Float,
	radiusY:Float,
	r:Float,
	g:Float,
	b:Float,
	intensity:Float,
	flicker:Bool
};

private typedef WaterSparkle = {
	bm:Bitmap,
	x:Float,
	y:Float,
	phase:Float,
	speed:Float,
	baseScale:Float
};

private typedef WaterfallMist = {
	bm:Bitmap,
	baseX:Float,
	baseY:Float,
	phase:Float,
	speed:Float,
	baseScale:Float
};

private typedef AutumnLeaf = {
	bm:Bitmap,
	x:Float,
	y:Float,
	vx:Float,
	vy:Float,
	rotSpeed:Float,
	phase:Float
};

/**
 * Data-driven 1:1 MVZ2 Area Renderer supporting ALL 8 areas (10 canonical AreaMechanics IDs):
 *   - Day (`mvz2:day`): lawn + door + foreground house cover
 *   - Halloween (`mvz2:halloween`): normal & Boss `cloudy` preset + house cover + moon/pumpkin lights
 *   - Dream & Nightmare (`mvz2:dream`, `mvz2:nightmare`): horizon sky + ground + 6-lane central pool
 *     (`PoolShader` + `pool_shade`/`pool_shade_nightmare` + sparkles) + house cover + live Dream<->Nightmare
 *     switching + `NightmareDarknessShader` radial fog/eyes & Boss blackout disc + TaintedSun eclipse tint
 *   - Castle (`mvz2:castle`): sloped roof courtyard + foreground wall + optional twilight orb + 3 flickering
 *     candles + Seija `ReverseShader` hook
 *   - Mausoleum & Minigame (`mvz2:mausoleum`, `mvz2:mausoleum_minigame`): ancient hall + pillbox foreground +
 *     `VolumeLightShader` cyan-jade cathedral shafts
 *   - Ship (`mvz2:ship`): seamless scrolling sky (`sky.png` / `cloudy_noise.jpg`), dual-band parallax clouds
 *     driven by `AreaRuntimeState.skyOffsetSpeed` (1->10), ship back/deck/EndShip + broken-deck toggle +
 *     `VolumeLightShader` sky beams
 *   - Palace (`mvz2:palace`): subterranean hall + foreground gate + 6 RodLights + `VolumeLightShader` golden shafts
 *   - Mountain (`mvz2:mountain`): mountain backdrop + flowing 4-lane river (`PoolShader` driven by
 *     `waterFlowVelocityX`) + waterfall spray + river sparkles + wooden bridge + foreground house + drifting leaves
 *
 * All sprite coordinates and pivots are verified 1:1 against Unity's `Assets/GameContent/Assets/mvz2/areamodels/*.prefab`.
 */
class AreaRenderer {
	public static inline final VIEW_WIDTH:Int = 1024;
	public static inline final VIEW_HEIGHT:Int = 600;
	public static inline final BG_WORLD_WIDTH:Float = 1400.0;
	public static inline final BG_WORLD_HEIGHT:Float = 1020.0;

	final assets:AssetBank;
	final lighting:LightingPass;

	// Scene hierarchy: bgRoot sits behind grid/entities; fgRoot sits above entities (house covers + screen FX)
	public final bgRoot:Object;
	public final fgRoot:Object;

	final skyScrollLayer:Object;
	final worldBgLayer:Object;
	final worldFgLayer:Object;
	final screenFxLayer:Object;

	// Lazy-cached sprite tiles loaded on demand from HeapsPort/res/sprites/
	final tileCache:Map<String, Null<Tile>> = new Map();

	// Shared shaders
	final bgLitShader:EntityShader;
	final poolShader:PoolShader;
	final nightmareDarknessShader:NightmareDarknessShader;
	final volumeLightShader:VolumeLightShader;
	final reverseShader:ReverseShader;

	// Bitmaps currently bound to bgLitShader (for optional Seija ReverseShader pass)
	final litBitmaps:Array<Bitmap> = [];
	var reverseAttached:Bool = false;

	// Active area state
	var currentAreaId:String = AreaMechanics.AREA_DAY;
	var currentSpec:AreaSpec;
	var currentPreset:String = "default";
	var nightmareActive:Bool = false;
	var shipDeckBroken:Bool = false;

	// Dynamic layer handles (rebuilt cleanly per area)
	var dreamSkyBm:Null<Bitmap> = null;
	var nightmareSkyBm:Null<Bitmap> = null;
	var dreamGroundBm:Null<Bitmap> = null;
	var nightmareGroundBm:Null<Bitmap> = null;
	var poolBm:Null<Bitmap> = null;
	var hasActivePool:Bool = false;

	var castleTwilightBm:Null<Bitmap> = null;

	// Ship scrolling sky & parallax cloud banks
	final shipSkyTiles:Array<Bitmap> = [];
	final shipUpperClouds:Array<Bitmap> = [];
	final shipLowerClouds:Array<Bitmap> = [];
	var shipSkyTileW:Float = 1524.0;
	var shipCloudTileW:Float = 720.0;
	var shipSkyScrollX:Float = 0.0;
	var shipUpperCloudScrollX:Float = 0.0;
	var shipLowerCloudScrollX:Float = 0.0;
	var shipDeckBm:Null<Bitmap> = null;
	var shipEndShipBm:Null<Bitmap> = null;
	var shipEndShipBaseY:Float = -842.0;

	// Water sparkles, waterfall spray & mountain autumn leaves
	final waterSparkles:Array<WaterSparkle> = [];
	final waterfallMists:Array<WaterfallMist> = [];
	final autumnLeaves:Array<AutumnLeaf> = [];

	// Persistent screen-space FX overlays (viewport-locked 1024x600)
	final volumeLightBm:Bitmap;
	var volumeLightEnabled:Bool = false;
	var volumeLightBaseIntensity:Float = 0.6;

	final eclipseOverlayBm:Bitmap;
	var eclipseBlend:Float = 0.0;

	final nightmareDarknessBm:Bitmap;
	var nightmareFade:Float = 0.0;
	var nightmareDiscActive:Bool = false;
	var nightmareDiscRadius:Float = 1.0;
	var nightmareDiscEdge:Float = 0.2;

	var nightmareGlassBm:Null<Bitmap> = null;
	var nightmareEyeBm:Null<Bitmap> = null;
	var nightmareGlassAlpha:Float = 0.0;
	var nightmareEyeAlpha:Float = 0.0;

	// Seija ReverseShader state
	var reverseIntensity:Float = 0.0;

	// Per-area lighting & static lights
	var nightArea:Bool = false;
	final baseAmbient:AreaColorRGBA = {r: 1.0, g: 1.0, b: 1.0, a: 1.0};
	final effectiveAmbient:AreaColorRGBA = {r: 1.0, g: 1.0, b: 1.0, a: 1.0};
	final bgLightColor:AreaColorRGBA = {r: 1.0, g: 1.0, b: 1.0, a: 1.0};
	final staticLights:Array<AreaLightDef> = [];

	// Deterministic pseudo-random seed for sparkles & leaves
	var rngState:Int = 0x5A17F23D;

	public function new(assets:AssetBank, lighting:LightingPass, bgParent:Object, ?fgParent:Object) {
		this.assets = assets;
		this.lighting = lighting;
		this.currentSpec = AreaMechanics.getSpec(AreaMechanics.AREA_DAY);

		bgRoot = new Object(bgParent);
		skyScrollLayer = new Object(bgRoot);
		worldBgLayer = new Object(bgRoot);

		fgRoot = new Object(fgParent != null ? fgParent : bgParent);
		worldFgLayer = new Object(fgRoot);
		screenFxLayer = new Object(fgRoot);

		// Shared lighting & special shaders
		bgLitShader = new EntityShader(assets.burnNoiseTex, lighting.lightTexture, VIEW_WIDTH, VIEW_HEIGHT);
		poolShader = new PoolShader(null, null, lighting.lightTexture, VIEW_WIDTH, VIEW_HEIGHT);
		nightmareDarknessShader = new NightmareDarknessShader();
		volumeLightShader = new VolumeLightShader();
		reverseShader = new ReverseShader(0.0, 0.0, 0.0);

		// Screen-space additive volumetric shafts (Mausoleum / Ship / Palace)
		var fullWhite = Tile.fromColor(0xFFFFFF, VIEW_WIDTH, VIEW_HEIGHT);
		volumeLightBm = new Bitmap(fullWhite, screenFxLayer);
		volumeLightBm.blendMode = Add;
		volumeLightBm.addShader(volumeLightShader);
		volumeLightBm.visible = false;

		// Screen-space TaintedSun solar eclipse tint (Dream huge wave)
		eclipseOverlayBm = new Bitmap(fullWhite, screenFxLayer);
		eclipseOverlayBm.color.set(0.18, 0.03, 0.14, 0.0);
		eclipseOverlayBm.visible = false;

		// Screen-space Nightmare darkness vignette & Nightmareaper blackout disc
		nightmareDarknessBm = new Bitmap(fullWhite, screenFxLayer);
		nightmareDarknessBm.addShader(nightmareDarknessShader);
		nightmareDarknessBm.visible = false;

		setArea(AreaMechanics.AREA_DAY, false, "default");
	}

	/**
	 * Configures and builds the exact 1:1 visual layers, water/sky shaders, foreground covers,
	 * ambient lighting, and static light definitions for any MVZ2 area.
	 *
	 * @param areaId      Canonical (`mvz2:dream`) or short (`dream`) area ID from `AreaMechanics`.
	 * @param isNightmare Forces Nightmare visual preset (used by Dream nightmare stages/boss).
	 * @param preset      Optional Unity AreaModelPreset (`"default"`, `"cloudy"`, `"nightmare"`, `"twilight"`).
	 */
	public function setArea(areaId:String, isNightmare:Bool = false, ?preset:String):Void {
		var canonical = AreaMechanics.normalizeAreaId(areaId);
		currentAreaId = canonical;
		currentSpec = AreaMechanics.getSpec(canonical);

		var resolvedPreset = (preset != null && preset.length > 0) ? preset.toLowerCase() : "default";
		nightmareActive = isNightmare || canonical == AreaMechanics.AREA_NIGHTMARE || resolvedPreset == "nightmare";
		currentPreset = resolvedPreset;

		clearAreaLayers();
		configureAreaLighting();

		switch (canonical) {
			case AreaMechanics.AREA_DAY:
				buildDayArea();
			case AreaMechanics.AREA_HALLOWEEN:
				buildHalloweenArea();
			case AreaMechanics.AREA_DREAM, AreaMechanics.AREA_NIGHTMARE:
				buildDreamArea();
			case AreaMechanics.AREA_CASTLE:
				buildCastleArea();
			case AreaMechanics.AREA_MAUSOLEUM:
				buildMausoleumArea(false);
			case AreaMechanics.AREA_MAUSOLEUM_MINIGAME:
				buildMausoleumArea(true);
			case AreaMechanics.AREA_SHIP:
				buildShipArea();
			case AreaMechanics.AREA_PALACE:
				buildPalaceArea();
			case AreaMechanics.AREA_MOUNTAIN:
				buildMountainArea();
			default:
				buildDayArea();
		}

		// Re-apply active ReverseShader if Seija inversion is already engaged
		if (reverseIntensity > 0.001) {
			syncReverseAttachment(true);
		}

		// Sync LightingPass night/day state cleanly
		lighting.setNightMode(nightArea, true);
		nightmareFade = nightmareActive ? 1.0 : 0.0;
		updateNightmareVisuals();
		updateEffectiveAmbient();
	}

	/**
	 * Live-toggles Dream <-> Nightmare visuals (ground, sky, pool shader/shade texture,
	 * Nightmare darkness vignette, and ambient lighting) without rebuilding the scene.
	 */
	public function setNightmare(enabled:Bool):Void {
		if (nightmareActive == enabled) return;
		nightmareActive = enabled;
		if (currentAreaId == AreaMechanics.AREA_DREAM || currentAreaId == AreaMechanics.AREA_NIGHTMARE) {
			configureAreaLighting();
			lighting.setNightMode(nightArea, false);
			updateNightmareVisuals();
			updateEffectiveAmbient();
		}
	}

	/** Switches area visual preset (`"default"`, `"cloudy"`, `"nightmare"`, `"twilight"`). */
	public function setPreset(preset:String):Void {
		var next = (preset != null && preset.length > 0) ? preset.toLowerCase() : "default";
		if (next == currentPreset) return;
		setArea(currentAreaId, nightmareActive || next == "nightmare", next);
	}

	/** Toggles Ship Ch5-11 broken right deck visuals (matches `ship.prefab` TerrainMasks/Broken). */
	public function setShipDeckBroken(broken:Bool):Void {
		shipDeckBroken = broken;
		if (shipDeckBm != null) shipDeckBm.visible = !broken;
		if (shipEndShipBm != null) shipEndShipBm.visible = !broken;
	}

	/**
	 * Controls Nightmareaper's expanding/shrinking 1:1 Unity blackout disc overlay.
	 * When `active == false`, restores ambient Nightmare radial vignette automatically if in Nightmare mode.
	 */
	public function setNightmareDarknessDisc(active:Bool, radius:Float = 1.0, edgeWidth:Float = 0.2):Void {
		nightmareDiscActive = active;
		nightmareDiscRadius = clampF(radius, 0.0, 1.5);
		nightmareDiscEdge = Math.max(0.01, edgeWidth);
		if (active) {
			nightmareDarknessShader.setUnityDiscMode(nightmareDiscRadius, nightmareDiscEdge);
			nightmareDarknessShader.intensity = 1.0;
			nightmareDarknessBm.visible = true;
		} else {
			nightmareDarknessShader.setVignetteMode(0.58, 0.44, 0.35);
			nightmareDarknessBm.visible = nightmareFade > 0.005;
		}
	}

	/** Optional Nightmareaper boss overlays (`nightmare_broken_glass.png` and `nightmare_eye_mask.png`). */
	public function setNightmareBossOverlays(glassAlpha:Float, eyeAlpha:Float):Void {
		nightmareGlassAlpha = clampF(glassAlpha, 0.0, 1.0);
		nightmareEyeAlpha = clampF(eyeAlpha, 0.0, 1.0);
		if (nightmareGlassAlpha > 0.005 && nightmareGlassBm == null) {
			var glassTile = loadLevelTile("level/dream/nightmare_broken_glass.png");
			if (glassTile != null) {
				nightmareGlassBm = new Bitmap(glassTile, screenFxLayer);
				nightmareGlassBm.setPosition((VIEW_WIDTH - glassTile.width) * 0.5, (VIEW_HEIGHT - glassTile.height) * 0.5);
			}
		}
		if (nightmareEyeAlpha > 0.005 && nightmareEyeBm == null) {
			var eyeTile = loadLevelTile("level/dream/nightmare_eye_mask.png");
			if (eyeTile != null) {
				nightmareEyeBm = new Bitmap(eyeTile, screenFxLayer);
				nightmareEyeBm.blendMode = Add;
				nightmareEyeBm.setPosition((VIEW_WIDTH - eyeTile.width) * 0.5, (VIEW_HEIGHT - eyeTile.height) * 0.5);
			}
		}
		if (nightmareGlassBm != null) {
			nightmareGlassBm.visible = nightmareGlassAlpha > 0.005;
			nightmareGlassBm.alpha = nightmareGlassAlpha;
		}
		if (nightmareEyeBm != null) {
			nightmareEyeBm.visible = nightmareEyeAlpha > 0.005;
			nightmareEyeBm.alpha = nightmareEyeAlpha;
		}
	}

	/** Controls Seija's `ReverseShader` color + spatial inversion across the active area backdrops. */
	public function setReverseEffect(intensity:Float, flipX:Bool = false, flipY:Bool = false):Void {
		reverseIntensity = clampF(intensity, 0.0, 1.0);
		reverseShader.intensity = reverseIntensity;
		reverseShader.setFlip(flipX, flipY);
		reverseShader.radius = 0.0;
		syncReverseAttachment(reverseIntensity > 0.001);
	}

	/** Controls Seija's expanding radial inversion shockwave ring centered at normalized `(cx, cy)`. */
	public function setReverseShockwave(cx:Float, cy:Float, radius:Float, edgeWidth:Float = 0.03, intensity:Float = 1.0):Void {
		reverseIntensity = radius > 0.001 ? clampF(intensity, 0.0, 1.0) : 0.0;
		reverseShader.intensity = reverseIntensity;
		reverseShader.setShockwave(cx, cy, radius, edgeWidth);
		syncReverseAttachment(reverseIntensity > 0.001);
	}

	/**
	 * Per-frame update: syncs camera scroll, lighting shaders, PoolShader caustics/waves,
	 * Ship scrolling sky & clouds (`skyOffsetSpeed`), Mountain flowing river & waterfall,
	 * Dream Nightmare/TaintedSun transitions, NightmareDarknessShader, VolumeLightShader, and ReverseShader.
	 */
	public function update(dt:Float, timeSec:Float, cameraX:Float, ?state:AreaRuntimeState):Void {
		var safeDt = clampF(dt, 0.0, 0.1);

		// 1. Auto-sync live Dream <-> Nightmare mode from AreaRuntimeState
		if (state != null && (currentAreaId == AreaMechanics.AREA_DREAM || currentAreaId == AreaMechanics.AREA_NIGHTMARE)) {
			var wantNightmare = state.nightmareMode || currentAreaId == AreaMechanics.AREA_NIGHTMARE || currentPreset == "nightmare";
			if (wantNightmare != nightmareActive) {
				setNightmare(wantNightmare);
			}
		}

		// 2. Smooth TaintedSun solar eclipse fade (Dream huge wave mechanic)
		var targetEclipse = (state != null && state.taintedSunTicks > 0) ? 1.0 : 0.0;
		eclipseBlend += (targetEclipse - eclipseBlend) * Math.min(1.0, safeDt * 3.0);
		updateEffectiveAmbient();

		if (eclipseBlend > 0.005) {
			eclipseOverlayBm.visible = true;
			var pulse = 0.92 + 0.08 * Math.sin(timeSec * 2.2);
			eclipseOverlayBm.color.set(0.22, 0.03, 0.16, 0.36 * eclipseBlend * pulse);
		} else {
			eclipseOverlayBm.visible = false;
		}

		// 3. Camera scroll on world layers
		worldBgLayer.x = -cameraX;
		worldFgLayer.x = -cameraX;

		// 4. Sync shared EntityShader with LightingPass (and apply TaintedSun eclipse darkening if active)
		lighting.applyToShader(bgLitShader, true);
		if (eclipseBlend > 0.005) {
			var eclipseMulR = 1.0 - 0.30 * eclipseBlend;
			var eclipseMulG = 1.0 - 0.56 * eclipseBlend;
			var eclipseMulB = 1.0 - 0.42 * eclipseBlend;
			bgLitShader.lightGlobal.set(
				bgLitShader.lightGlobal.x * eclipseMulR,
				bgLitShader.lightGlobal.y * eclipseMulG,
				bgLitShader.lightGlobal.z * eclipseMulB,
				1.0
			);
		}

		// 5. Area-specific animated layers
		switch (currentAreaId) {
			case AreaMechanics.AREA_DREAM, AreaMechanics.AREA_NIGHTMARE:
				updateDreamArea(safeDt, timeSec, state);
			case AreaMechanics.AREA_CASTLE:
				updateCastleArea(timeSec);
			case AreaMechanics.AREA_SHIP:
				updateShipArea(safeDt, timeSec, cameraX, state);
			case AreaMechanics.AREA_MOUNTAIN:
				updateMountainArea(safeDt, timeSec, state);
			default:
		}

		// 6. Volumetric light shafts (Mausoleum / Ship / Palace)
		if (volumeLightEnabled) {
			volumeLightShader.time = timeSec;
			volumeLightShader.flipY = 0.0;
			volumeLightShader.intensity = volumeLightBaseIntensity * (1.0 - 0.55 * eclipseBlend);
			volumeLightBm.visible = true;
		} else {
			volumeLightBm.visible = false;
		}

		// 7. Nightmare darkness shader (ambient vignette or Boss blackout disc)
		var targetNm = nightmareActive ? 1.0 : 0.0;
		nightmareFade += (targetNm - nightmareFade) * Math.min(1.0, safeDt * 2.5);
		if (nightmareDiscActive) {
			nightmareDarknessShader.time = timeSec;
			nightmareDarknessShader.radius = nightmareDiscRadius;
			nightmareDarknessShader.edge = nightmareDiscEdge;
			nightmareDarknessShader.intensity = 1.0;
			nightmareDarknessBm.visible = true;
		} else if (nightmareFade > 0.005) {
			nightmareDarknessShader.time = timeSec;
			nightmareDarknessShader.intensity = 0.82 * nightmareFade;
			nightmareDarknessBm.visible = true;
		} else {
			nightmareDarknessBm.visible = false;
		}

		// 8. Seija ReverseShader animation
		if (reverseAttached) {
			reverseShader.time = timeSec;
		}
	}

	/**
	 * Submits this area's static ambient lights (Halloween Moon/Pumpkin, Castle Candles 1-3,
	 * Palace RodLights 1-6) directly into `LightingPass` using exact Unity prefab positions.
	 */
	public function emitAreaLights(cameraX:Float, timeSec:Float):Void {
		for (i in 0...staticLights.length) {
			var l = staticLights[i];
			var sx = l.worldX - cameraX;
			var sy = VIEW_HEIGHT - l.worldY;
			var intensity = l.intensity;
			if (l.flicker) {
				var flick = 0.88 + 0.12 * Math.sin(timeSec * 8.5 + i * 2.1) * Math.cos(timeSec * 5.2 + i * 1.3);
				intensity *= flick;
			}
			lighting.addPointLight(sx, sy, l.radiusX, l.radiusY, l.r, l.g, l.b, intensity);
		}
	}

	/**
	 * Applies this area's exact ambient & background light colors onto a `LightingPass`
	 * (useful during Wave 2 LevelRenderer integration to get rich per-area mood lighting).
	 */
	public function applyAmbientToLighting(?target:LightingPass):Void {
		var lp = target != null ? target : lighting;
		lp.globalLight.set(effectiveAmbient.r, effectiveAmbient.g, effectiveAmbient.b, effectiveAmbient.a);
		lp.backgroundLight.set(bgLightColor.r, bgLightColor.g, bgLightColor.b, bgLightColor.a);
	}

	/** Returns the current area's effective ambient light color (including Night/Nightmare/Cloudy/TaintedSun). */
	public function getAmbientColor():AreaColorRGBA {
		return {
			r: effectiveAmbient.r,
			g: effectiveAmbient.g,
			b: effectiveAmbient.b,
			a: effectiveAmbient.a
		};
	}

	/** Returns the current area's background light multiplier (matching Unity `areas.xml`). */
	public function getBackgroundLightColor():AreaColorRGBA {
		return {
			r: bgLightColor.r,
			g: bgLightColor.g,
			b: bgLightColor.b,
			a: bgLightColor.a
		};
	}

	/** Returns true when the current area (or Nightmare mode) uses nocturnal lighting. */
	public inline function isNightArea():Bool return nightArea;

	/** Returns true when Dream/Nightmare is currently rendering Nightmare visuals. */
	public inline function isNightmareActive():Bool return nightmareActive;

	/** Returns the current normalized canonical area ID (e.g. `"mvz2:dream"`). */
	public inline function getAreaId():String return currentAreaId;

	/** Returns the `AreaSpec` for the active area. */
	public inline function getSpec():AreaSpec return currentSpec;

	/** Returns current TaintedSun eclipse intensity in `[0, 1]`. */
	public inline function getEclipseFactor():Float return eclipseBlend;

	/** Returns static area light definitions (exact Unity `Light.prefab` placements). */
	public function getStaticLights():Array<AreaLightDef> return staticLights;

	public function setVisible(v:Bool):Void {
		bgRoot.visible = v;
		fgRoot.visible = v;
	}

	public function dispose():Void {
		clearAreaLayers();
		tileCache.clear();
		bgRoot.remove();
		fgRoot.remove();
	}

	// =========================================================================
	// Per-Area Builders (Exact Unity areamodels/*.prefab coordinates & pivots)
	// =========================================================================

	function buildDayArea():Void {
		// day.prefab: day.png (1400x1020, bl @ 0,-210), day_door.png (6x157, center @ 74,303), day_house_cover.png (133x740, tl @ 0,810)
		addLitBg(loadLevelTileOr("level/day/day.png", assets.dayBg), 0, -210);
		addLitBg(loadLevelTileOr("level/day/day_door.png", assets.dayDoor), 71, 218.5);
		addLitFg(loadLevelTileOr("level/day/day_house_cover.png", assets.dayHouseCover), 0, -210);
	}

	function buildHalloweenArea():Void {
		// halloween.prefab: halloween.png / halloween_cloudy.png (1400x1020 @ 0,-210) + halloween_house_cover.png (188x870 @ 0,-210)
		var isCloudy = currentPreset == "cloudy";
		var bgTile = isCloudy
			? loadLevelTileOr("level/halloween/halloween_cloudy.png", assets.halloweenCloudyBg)
			: loadLevelTileOr("level/halloween/halloween.png", assets.halloweenBg);
		addLitBg(bgTile, 0, -210);
		var cover = loadLevelTile("level/halloween/halloween_house_cover.png");
		if (cover != null) addLitFg(cover, 0, -210);

		// Exact halloween.prefab static Light.prefab instances
		if (!isCloudy) {
			staticLights.push({
				name: "MoonLight", worldX: 962, worldY: 786,
				radiusX: 220, radiusY: 220, r: 0.72, g: 0.80, b: 1.0, intensity: 0.45, flicker: false
			});
			staticLights.push({
				name: "MoonReflection", worldX: 962, worldY: 610,
				radiusX: 180, radiusY: 140, r: 0.62, g: 0.72, b: 0.96, intensity: 0.28, flicker: false
			});
		}
		staticLights.push({
			name: "PumpkinLight", worldX: 95, worldY: 85,
			radiusX: 165, radiusY: 145, r: 1.0, g: 0.74, b: 0.14, intensity: 0.72, flicker: true
		});
	}

	function buildDreamArea():Void {
		// dream.prefab + Nightmare.prefab:
		//   Sky (1400x250, bl @ 0,560 -> sy=-210) at order -100
		//   Ground (1400x1020, center @ 700,300 -> sx=0, sy=-210) at order 0
		//   Pool (shading/pool.png 512x512 * 0.625 = 320x320, center @ 660,280 -> sx=500, sy=160) at order +100
		//   GameOver/Door (day_door.png @ 71, 218.5) & House (dream_house_cover.png 149x811 @ 0,-210)
		var dSky = loadLevelTile("level/dream/dream_sky.png");
		if (dSky != null) {
			dreamSkyBm = new Bitmap(dSky, worldBgLayer);
			dreamSkyBm.setPosition(0, -210);
		}
		var nSky = loadLevelTile("level/dream/nightmare_sky.png");
		if (nSky != null) {
			nightmareSkyBm = new Bitmap(nSky, worldBgLayer);
			nightmareSkyBm.setPosition(0, -210);
		}

		dreamGroundBm = addLitBg(loadLevelTileOr("level/dream/dream_ground.png", assets.dayBg), 0, -210);
		var nGround = loadLevelTile("level/dream/nightmare_ground.png");
		if (nGround != null) {
			nightmareGroundBm = addLitBg(nGround, 0, -210);
		}

		// Central 4-lane x 4-column animated pool (cols 3..6, lanes 1..4 -> world x=500..820, sy=160..480)
		var poolTile = loadLevelTile("shading/pool.png");
		if (poolTile == null) poolTile = Tile.fromColor(0x3B9AE1, 512, 512);
		poolBm = new Bitmap(poolTile, worldBgLayer);
		poolBm.setPosition(500, 160);
		poolBm.setScale(0.625);
		setUvRectFromTile(poolShader.uvRect, poolTile);
		poolShader.setLightMap(lighting.lightTexture, lighting.lightFlipY);
		poolBm.addShader(poolShader);
		hasActivePool = true;

		// Twinkling pool surface sparkles
		var sparkleTile = loadLevelTile("level/dream/pool_sparkle.png");
		if (sparkleTile != null) {
			var centered = sparkleTile.clone();
			centered.setCenterRatio(0.5, 0.5);
			for (_ in 0...10) {
				var sx = 520.0 + nextRand() * 280.0;
				var sy = 178.0 + nextRand() * 284.0;
				var sbm = new Bitmap(centered, worldBgLayer);
				sbm.blendMode = Add;
				sbm.setPosition(sx, sy);
				var baseScale = 0.45 + nextRand() * 0.45;
				sbm.setScale(baseScale);
				waterSparkles.push({
					bm: sbm,
					x: sx,
					y: sy,
					phase: nextRand() * 6.2831853,
					speed: 1.5 + nextRand() * 1.8,
					baseScale: baseScale
				});
			}
		}

		// Door & foreground house cover
		addLitBg(loadLevelTileOr("level/day/day_door.png", assets.dayDoor), 71, 218.5);
		var cover = loadLevelTile("level/dream/dream_house_cover.png");
		if (cover != null) addLitFg(cover, 0, -210);

		// Configure Nightmare darkness vignette defaults
		if (!nightmareDiscActive) {
			nightmareDarknessShader.setVignetteMode(0.58, 0.44, 0.35);
		}
	}

	function buildCastleArea():Void {
		// castle.prefab: castle.png (1400x1020 @ 0,-210) + foreground.png (128x1020 @ 0,-210)
		addLitBg(loadLevelTileOr("level/castle/castle.png", assets.halloweenBg), 0, -210);

		// Optional twilight glowing moon/orb accent in `"twilight"` preset
		if (currentPreset == "twilight") {
			var tw = loadLevelTile("level/castle/castle_twilight.png");
			if (tw != null) {
				var centered = tw.clone();
				centered.setCenterRatio(0.5, 0.5);
				castleTwilightBm = new Bitmap(centered, worldBgLayer);
				castleTwilightBm.blendMode = Add;
				castleTwilightBm.setPosition(700, 120);
				castleTwilightBm.alpha = 0.26;
			}
		}

		var fg = loadLevelTile("level/castle/foreground.png");
		if (fg != null) addLitFg(fg, 0, -210);

		// Exact castle.prefab Candle1..3 static Light.prefab instances
		staticLights.push({
			name: "Candle1", worldX: 175, worldY: 735,
			radiusX: 190, radiusY: 190, r: 1.0, g: 0.72, b: 0.14, intensity: 0.72, flicker: true
		});
		staticLights.push({
			name: "Candle2", worldX: 805, worldY: 760,
			radiusX: 190, radiusY: 190, r: 1.0, g: 0.72, b: 0.14, intensity: 0.72, flicker: true
		});
		staticLights.push({
			name: "Candle3", worldX: 740, worldY: 245,
			radiusX: 210, radiusY: 175, r: 1.0, g: 0.70, b: 0.16, intensity: 0.78, flicker: true
		});
	}

	function buildMausoleumArea(isMinigame:Bool):Void {
		// mausoleum.prefab / mausoleum_minigame.prefab:
		//   Background (1400x1020 @ 0,-210) + Pillbox (72x242, tl @ 0,306 -> sy=294)
		var bgPath = isMinigame ? "level/mausoleum/mausoleum_minigame.png" : "level/mausoleum/mausoleum.png";
		addLitBg(loadLevelTileOr(bgPath, assets.halloweenBg), 0, -210);

		if (!isMinigame) {
			var pillbox = loadLevelTile("level/mausoleum/pillbox.png");
			if (pillbox != null) addLitFg(pillbox, 0, 294);
		}

		// Atmospheric cyan-jade cathedral volumetric shafts
		volumeLightShader.setMausoleumStyle();
		volumeLightBaseIntensity = 0.56;
		volumeLightEnabled = true;
	}

	function buildShipArea():Void {
		// ship.prefab:
		//   Sky: sky.png (1524x1251) or cloudy_noise.jpg tinted (0.28,0.24,0.28) scrolling seamlessly
		//   Upper Clouds: clouds.png (720x301, center @ 620,459 -> sy=-9.5)
		//   Lower Clouds: clouds.png (720x301, center @ 620,49 -> sy=400.5)
		//   Left Back: ship_back.png (420x1020, tl @ 0,810 -> sx=0, sy=-210)
		//   Right Deck: deck.png (400x261, tl @ 420,400 -> sx=420, sy=200)
		//   Right EndShip: end_ship.png (580x1652, br @ 1400,-210 -> sx=820, sy=-842)
		var isCloudy = currentPreset == "cloudy";

		// 1. Seamless scrolling sky backdrop (two horizontally tiled panels)
		var skyTile = isCloudy
			? loadLevelTile("level/ship/cloudy_noise.jpg")
			: loadLevelTile("level/ship/sky.png");
		if (skyTile == null) skyTile = loadLevelTile("level/ship/sky.png");
		if (skyTile == null) skyTile = Tile.fromColor(isCloudy ? 0x3A3442 : 0x6AA8E8, 1524, 1020);

		shipSkyTileW = Math.max(1024.0, skyTile.width);
		var skyScaleY = skyTile.height < VIEW_HEIGHT ? (VIEW_HEIGHT / skyTile.height) : 1.0;
		var skyBaseY = (VIEW_HEIGHT - skyTile.height * skyScaleY) * 0.5;
		for (i in 0...2) {
			var sbm = new Bitmap(skyTile, skyScrollLayer);
			sbm.scaleY = skyScaleY;
			sbm.setPosition(i * shipSkyTileW, skyBaseY);
			if (isCloudy) {
				sbm.color.set(0.32, 0.28, 0.36, 1.0);
			}
			shipSkyTiles.push(sbm);
		}

		// 2. Parallax scrolling Upper & Lower cloud banks behind the deck
		var cloudTile = loadLevelTile("level/ship/clouds.png");
		if (cloudTile != null) {
			shipCloudTileW = Math.max(360.0, cloudTile.width);
			for (i in 0...3) {
				var ubm = addLitBg(cloudTile, i * shipCloudTileW, -9.5);
				var lbm = addLitBg(cloudTile, i * shipCloudTileW, 400.5);
				if (isCloudy) {
					ubm.color.set(0.43, 0.38, 0.43, 1.0);
					lbm.color.set(0.43, 0.38, 0.43, 1.0);
				}
				shipUpperClouds.push(ubm);
				shipLowerClouds.push(lbm);
			}
		}

		// 3. Ship hull structures (exact ship.prefab positions)
		var backTile = loadLevelTile("level/ship/ship_back.png");
		if (backTile != null) addLitBg(backTile, 0, -210);

		var deckTile = loadLevelTile("level/ship/deck.png");
		if (deckTile != null) {
			shipDeckBm = addLitBg(deckTile, 420, 200);
			shipDeckBm.visible = !shipDeckBroken;
		}

		var endShipTile = loadLevelTile("level/ship/end_ship.png");
		if (endShipTile != null) {
			shipEndShipBaseY = -842.0;
			shipEndShipBm = addLitBg(endShipTile, 820, shipEndShipBaseY);
			shipEndShipBm.visible = !shipDeckBroken;
		}

		// 4. High-altitude sky volumetric beams
		volumeLightShader.setShipStyle();
		volumeLightBaseIntensity = isCloudy ? 0.22 : 0.48;
		volumeLightEnabled = true;
	}

	function buildPalaceArea():Void {
		// palace.prefab: palace.png (1400x1020 @ 0,-210) + palace_gate.png (180x475, bl @ 0,59 -> sy=66)
		addLitBg(loadLevelTileOr("level/palace/palace.png", assets.halloweenBg), 0, -210);
		var gate = loadLevelTile("level/palace/palace_gate.png");
		if (gate != null) addLitFg(gate, 0, 66);

		// Exact palace.prefab RodLight1..6 static Light.prefab instances
		var upperX = [380.0, 620.0, 860.0, 1100.0, 1340.0];
		for (idx in 0...upperX.length) {
			staticLights.push({
				name: 'RodLight${idx + 1}',
				worldX: upperX[idx],
				worldY: 560, // Top cornice glow projecting into upper lanes
				radiusX: 175,
				radiusY: 160,
				r: 1.0,
				g: 0.78,
				b: 0.42,
				intensity: 0.52,
				flicker: true
			});
		}
		staticLights.push({
			name: "RodLight6", worldX: 540, worldY: 24,
			radiusX: 195, radiusY: 150, r: 1.0, g: 0.72, b: 0.36, intensity: 0.56, flicker: true
		});

		// Warm golden-amber hall shafts
		volumeLightShader.setPalaceStyle();
		volumeLightBaseIntensity = 0.62;
		volumeLightEnabled = true;
	}

	function buildMountainArea():Void {
		// mountain.prefab:
		//   Ground: mountain.png (1400x1020, center @ 700,300 -> sx=0, sy=-210)
		//   River: river.png (1300x320, center @ 750,280 -> sx=100, sy=160) with PoolShader.setMountainRiverStyle()
		//   Bridge: bridge.png (240x560, center @ 1180,280 -> sx=1060, sy=40) OVER river
		//   House: mountain_house.png (420x1020, tl @ 0,810 -> sx=0, sy=-210) foreground
		addLitBg(loadLevelTileOr("level/mountain/mountain.png", assets.dayBg), 0, -210);

		// Animated flowing river across lanes 1..4
		var riverTile = loadLevelTile("level/mountain/river.png");
		if (riverTile == null) riverTile = Tile.fromColor(0x2F84C8, 1300, 320);
		poolBm = new Bitmap(riverTile, worldBgLayer);
		poolBm.setPosition(100, 160);
		poolShader.setMountainRiverStyle();
		var shadeTile = loadLevelTile("shading/pool_shade.png", true);
		poolShader.setShadeTexture(shadeTile != null ? shadeTile.getTexture() : null);
		setUvRectFromTile(poolShader.uvRect, riverTile);
		poolShader.setLightMap(lighting.lightTexture, lighting.lightFlipY);
		poolBm.addShader(poolShader);
		hasActivePool = true;

		// Flowing river sparkles (drifting -X with river current)
		var sparkleTile = loadLevelTile("level/dream/pool_sparkle.png");
		if (sparkleTile != null) {
			var centered = sparkleTile.clone();
			centered.setCenterRatio(0.5, 0.5);
			for (_ in 0...14) {
				var sx = 120.0 + nextRand() * 1000.0;
				var sy = 175.0 + nextRand() * 290.0;
				var sbm = new Bitmap(centered, worldBgLayer);
				sbm.blendMode = Add;
				sbm.setPosition(sx, sy);
				var sc = 0.42 + nextRand() * 0.48;
				sbm.setScale(sc);
				waterSparkles.push({
					bm: sbm,
					x: sx,
					y: sy,
					phase: nextRand() * 6.2831853,
					speed: 1.6 + nextRand() * 1.4,
					baseScale: sc
				});
			}
		}

		// Right-side waterfall foam/mist cascade feeding the river (behind the bridge!)
		var mistTile = loadLevelTile("entity/effect/waterfall_particle_mask.png");
		if (mistTile == null) mistTile = sparkleTile;
		if (mistTile != null) {
			var centeredMist = mistTile.clone();
			centeredMist.setCenterRatio(0.5, 0.5);
			for (i in 0...10) {
				var bx = 1140.0 + nextRand() * 140.0;
				var by = 175.0 + (i / 9.0) * 290.0;
				var mbm = new Bitmap(centeredMist, worldBgLayer);
				mbm.blendMode = Add;
				mbm.setPosition(bx, by);
				var sc = 0.55 + nextRand() * 0.55;
				mbm.setScale(sc);
				mbm.color.set(0.84, 0.96, 1.0, 0.42);
				waterfallMists.push({
					bm: mbm,
					baseX: bx,
					baseY: by,
					phase: nextRand() * 6.2831853,
					speed: 2.6 + nextRand() * 1.8,
					baseScale: sc
				});
			}
		}

		// Wooden bridge spanning the right side of the river (order +200)
		var bridgeTile = loadLevelTile("level/mountain/bridge.png");
		if (bridgeTile != null) addLitBg(bridgeTile, 1060, 40);

		// Foreground mountain house cover
		var houseTile = loadLevelTile("level/mountain/mountain_house.png");
		if (houseTile != null) addLitFg(houseTile, 0, -210);

		// Drifting autumn maple leaves (echoing FallenLeavesWindSetter.cs in mountain.prefab)
		var leafColors = [0xD94E2A, 0xE87A24, 0xF0A830, 0xB83228];
		for (i in 0...12) {
			var leafTile = Tile.fromColor(leafColors[i % leafColors.length], 8, 5);
			leafTile.setCenterRatio(0.5, 0.5);
			var lbm = new Bitmap(leafTile, worldFgLayer);
			var lx = 120.0 + nextRand() * 1240.0;
			var ly = -40.0 + nextRand() * 640.0;
			lbm.setPosition(lx, ly);
			lbm.alpha = 0.72;
			autumnLeaves.push({
				bm: lbm,
				x: lx,
				y: ly,
				vx: -(24.0 + nextRand() * 28.0),
				vy: 18.0 + nextRand() * 20.0,
				rotSpeed: (nextRand() - 0.5) * 3.2,
				phase: nextRand() * 6.2831853
			});
		}
	}

	// =========================================================================
	// Per-Area Per-Frame Animation Updates
	// =========================================================================

	function updateDreamArea(dt:Float, timeSec:Float, state:Null<AreaRuntimeState>):Void {
		// Subtle sky atmospheric pulse / NightmareSkyAnimator sway
		if (dreamSkyBm != null && dreamSkyBm.visible) {
			dreamSkyBm.y = -210.0 + Math.sin(timeSec * 0.45) * 2.5;
		}
		if (nightmareSkyBm != null && nightmareSkyBm.visible) {
			nightmareSkyBm.y = -210.0 + Math.sin(timeSec * 1.15) * 4.0;
			var glow = 0.88 + 0.12 * Math.sin(timeSec * 1.8);
			nightmareSkyBm.color.set(1.0, glow, glow, 1.0);
		}

		// Sync PoolShader with lighting & AreaRuntimeState.poolWave
		if (hasActivePool) {
			syncPoolShaderLighting();
			poolShader.time = timeSec;
			poolShader.warpTime = state != null ? (state.poolWave / 6.2831853) : 0.0;
			poolShader.warpSpeed = nightmareActive ? 1.35 : 1.0;
		}

		// Animate pool sparkles
		for (sp in waterSparkles) {
			var tw = 0.5 + 0.5 * Math.sin(timeSec * sp.speed + sp.phase);
			var glint = tw * tw;
			sp.bm.x = sp.x + Math.sin(timeSec * 0.9 + sp.phase) * 5.0;
			sp.bm.y = sp.y + Math.cos(timeSec * 1.1 + sp.phase) * 3.0;
			sp.bm.setScale(sp.baseScale * (0.7 + 0.5 * glint));
			if (nightmareActive) {
				sp.bm.color.set(1.0, 0.34, 0.52, 0.12 + 0.42 * glint);
			} else {
				sp.bm.color.set(0.86, 0.98, 1.0, 0.14 + 0.48 * glint);
			}
		}
	}

	function updateCastleArea(timeSec:Float):Void {
		if (castleTwilightBm != null) {
			castleTwilightBm.rotation = timeSec * 0.06;
			castleTwilightBm.alpha = 0.22 + 0.06 * Math.sin(timeSec * 0.9);
		}
	}

	function updateShipArea(dt:Float, timeSec:Float, cameraX:Float, state:Null<AreaRuntimeState>):Void {
		// Exact Ship skyOffsetSpeed: 1.0 normal cruise -> 10.0 rapid surge during huge waves!
		var speedMul = state != null ? Math.max(0.2, state.skyOffsetSpeed) : 1.0;

		// Scroll sky seamlessly leftwards
		shipSkyScrollX = wrapMod(shipSkyScrollX + 26.0 * speedMul * dt, shipSkyTileW);
		var skyParallaxX = -cameraX * 0.18;
		for (i in 0...shipSkyTiles.length) {
			var x = skyParallaxX - shipSkyScrollX + i * shipSkyTileW;
			while (x + shipSkyTileW < -64.0) x += shipSkyTileW * shipSkyTiles.length;
			shipSkyTiles[i].x = x;
		}

		// Scroll upper & lower cloud bands seamlessly across the air void
		shipUpperCloudScrollX = wrapMod(shipUpperCloudScrollX + 48.0 * speedMul * dt, shipCloudTileW);
		shipLowerCloudScrollX = wrapMod(shipLowerCloudScrollX + 64.0 * speedMul * dt, shipCloudTileW);
		for (i in 0...shipUpperClouds.length) {
			var ux = -shipUpperCloudScrollX + i * shipCloudTileW;
			shipUpperClouds[i].x = ux;
		}
		for (i in 0...shipLowerClouds.length) {
			var lx = -shipLowerCloudScrollX + i * shipCloudTileW;
			shipLowerClouds[i].x = lx;
		}

		// Subtle floating buoyancy bob on the distant End Ship
		if (shipEndShipBm != null && shipEndShipBm.visible) {
			shipEndShipBm.y = shipEndShipBaseY + Math.sin(timeSec * 1.4) * 3.0;
		}
	}

	function updateMountainArea(dt:Float, timeSec:Float, state:Null<AreaRuntimeState>):Void {
		var flow = state != null ? state.waterFlowVelocityX : AreaMechanics.MOUNTAIN_WATER_FLOW_X;
		var flowScale = clampF(flow / Math.max(1.0, AreaMechanics.MOUNTAIN_WATER_FLOW_X), 0.35, 3.5);

		if (hasActivePool) {
			syncPoolShaderLighting();
			poolShader.time = timeSec;
			poolShader.warpTime = state != null ? (state.poolWave / 6.2831853) : 0.0;
			poolShader.warpSpeed = 1.15 * flowScale;
			poolShader.caustic1Speed.set(-1.2 * flowScale, -0.35);
			poolShader.caustic2Speed.set(-0.7 * flowScale, 0.35);
		}

		// River surface glints flowing continuously downstream (-X)
		var driftSpeed = 42.0 * flowScale;
		for (sp in waterSparkles) {
			sp.x -= driftSpeed * dt;
			if (sp.x < 105.0) {
				sp.x += 1020.0;
				sp.y = 175.0 + nextRand() * 290.0;
			}
			var tw = 0.5 + 0.5 * Math.sin(timeSec * sp.speed + sp.phase);
			sp.bm.x = sp.x;
			sp.bm.y = sp.y + Math.sin(timeSec * 2.2 + sp.phase) * 2.5;
			sp.bm.setScale(sp.baseScale * (0.65 + 0.45 * tw));
			sp.bm.color.set(0.86, 0.97, 1.0, 0.16 + 0.42 * tw * tw);
		}

		// Waterfall foam spray bubbling at the right river inlet
		for (m in waterfallMists) {
			var cyc = (timeSec * m.speed + m.phase) % 6.2831853;
			var p = cyc / 6.2831853;
			m.bm.x = m.baseX - p * 46.0 * flowScale;
			m.bm.y = m.baseY + Math.sin(cyc * 2.0) * 8.0;
			var fade = Math.sin(p * Math.PI);
			m.bm.setScale(m.baseScale * (0.6 + 0.7 * p));
			m.bm.alpha = 0.45 * fade;
		}

		// Wind-drifted autumn mountain leaves
		var windBoost = 1.0 + (flowScale - 1.0) * 0.45;
		for (lf in autumnLeaves) {
			lf.x += lf.vx * windBoost * dt;
			lf.y += (lf.vy + Math.sin(timeSec * 2.4 + lf.phase) * 14.0) * dt;
			lf.bm.rotation += lf.rotSpeed * dt;
			if (lf.x < 40.0 || lf.y > 630.0) {
				lf.x = 1260.0 + nextRand() * 140.0;
				lf.y = -30.0 + nextRand() * 440.0;
			}
			lf.bm.setPosition(lf.x, lf.y);
		}
	}

	// =========================================================================
	// Lighting, Visual Toggles & Helpers
	// =========================================================================

	function configureAreaLighting():Void {
		staticLights.resize(0);
		switch (currentAreaId) {
			case AreaMechanics.AREA_DAY:
				nightArea = false;
				setRgba(baseAmbient, 1.0, 1.0, 1.0, 1.0);
				setRgba(bgLightColor, 1.0, 1.0, 1.0, 1.0);
			case AreaMechanics.AREA_HALLOWEEN:
				nightArea = true;
				if (currentPreset == "cloudy") {
					setRgba(baseAmbient, 0.36, 0.39, 0.50, 1.0);
					setRgba(bgLightColor, 0.86, 0.88, 0.96, 1.0);
				} else {
					setRgba(baseAmbient, 0.42, 0.44, 0.56, 1.0);
					setRgba(bgLightColor, 0.90, 0.92, 1.0, 1.0);
				}
			case AreaMechanics.AREA_DREAM, AreaMechanics.AREA_NIGHTMARE:
				if (nightmareActive) {
					nightArea = true;
					setRgba(baseAmbient, 0.48, 0.34, 0.50, 1.0);
					setRgba(bgLightColor, 0.86, 0.72, 0.88, 1.0);
				} else {
					nightArea = false;
					setRgba(baseAmbient, 1.0, 0.99, 0.97, 1.0);
					setRgba(bgLightColor, 1.0, 1.0, 1.0, 1.0);
				}
			case AreaMechanics.AREA_CASTLE:
				nightArea = true;
				setRgba(baseAmbient, 0.46, 0.43, 0.54, 1.0);
				setRgba(bgLightColor, 0.92, 0.88, 0.96, 1.0);
			case AreaMechanics.AREA_MAUSOLEUM, AreaMechanics.AREA_MAUSOLEUM_MINIGAME:
				nightArea = true;
				setRgba(baseAmbient, 0.40, 0.48, 0.54, 1.0);
				setRgba(bgLightColor, 0.86, 0.94, 0.96, 1.0);
			case AreaMechanics.AREA_SHIP:
				nightArea = false;
				if (currentPreset == "cloudy") {
					setRgba(baseAmbient, 0.64, 0.62, 0.70, 1.0);
					setRgba(bgLightColor, 0.90, 0.88, 0.94, 1.0);
				} else {
					setRgba(baseAmbient, 1.0, 1.0, 1.0, 1.0);
					setRgba(bgLightColor, 1.0, 1.0, 1.0, 1.0);
				}
			case AreaMechanics.AREA_PALACE:
				nightArea = true;
				setRgba(baseAmbient, 0.48, 0.42, 0.44, 1.0);
				setRgba(bgLightColor, 0.94, 0.86, 0.88, 1.0);
			case AreaMechanics.AREA_MOUNTAIN:
				nightArea = false;
				setRgba(baseAmbient, 1.0, 0.99, 0.96, 1.0);
				setRgba(bgLightColor, 1.0, 1.0, 1.0, 1.0);
			default:
				nightArea = false;
				setRgba(baseAmbient, 1.0, 1.0, 1.0, 1.0);
				setRgba(bgLightColor, 1.0, 1.0, 1.0, 1.0);
		}
	}

	function updateEffectiveAmbient():Void {
		var r = baseAmbient.r * (1.0 - 0.30 * eclipseBlend);
		var g = baseAmbient.g * (1.0 - 0.56 * eclipseBlend);
		var b = baseAmbient.b * (1.0 - 0.42 * eclipseBlend);
		setRgba(effectiveAmbient, clampF(r, 0.0, 1.0), clampF(g, 0.0, 1.0), clampF(b, 0.0, 1.0), baseAmbient.a);
	}

	function updateNightmareVisuals():Void {
		if (currentAreaId != AreaMechanics.AREA_DREAM && currentAreaId != AreaMechanics.AREA_NIGHTMARE) return;

		if (dreamSkyBm != null) dreamSkyBm.visible = !nightmareActive;
		if (nightmareSkyBm != null) nightmareSkyBm.visible = nightmareActive;
		if (dreamGroundBm != null) dreamGroundBm.visible = !nightmareActive || nightmareGroundBm == null;
		if (nightmareGroundBm != null) nightmareGroundBm.visible = nightmareActive;

		if (hasActivePool) {
			if (nightmareActive) {
				poolShader.setNightmareStyle();
				var nShade = loadLevelTile("shading/pool_shade_nightmare.png", true);
				poolShader.setShadeTexture(nShade != null ? nShade.getTexture() : null);
			} else {
				poolShader.setDreamStyle();
				var dShade = loadLevelTile("shading/pool_shade.png", true);
				poolShader.setShadeTexture(dShade != null ? dShade.getTexture() : null);
			}
		}
	}

	function syncPoolShaderLighting():Void {
		poolShader.setLightMap(lighting.lightTexture, lighting.lightFlipY);
		poolShader.lightEnabled = 1.0;
		poolShader.lightGlobal.set(
			bgLitShader.lightGlobal.x,
			bgLitShader.lightGlobal.y,
			bgLitShader.lightGlobal.z,
			bgLitShader.lightGlobal.w
		);
		poolShader.lightBackground.load(lighting.backgroundLight);
	}

	function addLitBg(tile:Tile, x:Float, y:Float):Bitmap {
		var bm = new Bitmap(tile, worldBgLayer);
		bm.setPosition(x, y);
		bm.addShader(bgLitShader);
		litBitmaps.push(bm);
		return bm;
	}

	function addLitFg(tile:Tile, x:Float, y:Float):Bitmap {
		var bm = new Bitmap(tile, worldFgLayer);
		bm.setPosition(x, y);
		bm.addShader(bgLitShader);
		litBitmaps.push(bm);
		return bm;
	}

	function syncReverseAttachment(wantAttached:Bool):Void {
		if (wantAttached == reverseAttached) return;
		reverseAttached = wantAttached;
		for (bm in litBitmaps) {
			if (wantAttached) {
				bm.addShader(reverseShader);
			} else {
				bm.removeShader(reverseShader);
			}
		}
	}

	function clearAreaLayers():Void {
		if (reverseAttached) {
			for (bm in litBitmaps) bm.removeShader(reverseShader);
			reverseAttached = false;
		}
		litBitmaps.resize(0);
		skyScrollLayer.removeChildren();
		worldBgLayer.removeChildren();
		worldFgLayer.removeChildren();

		dreamSkyBm = null;
		nightmareSkyBm = null;
		dreamGroundBm = null;
		nightmareGroundBm = null;
		poolBm = null;
		hasActivePool = false;
		castleTwilightBm = null;

		shipSkyTiles.resize(0);
		shipUpperClouds.resize(0);
		shipLowerClouds.resize(0);
		shipDeckBm = null;
		shipEndShipBm = null;

		waterSparkles.resize(0);
		waterfallMists.resize(0);
		autumnLeaves.resize(0);

		volumeLightEnabled = false;
		volumeLightBm.visible = false;
		eclipseBlend = 0.0;
		eclipseOverlayBm.visible = false;
		nightmareDiscActive = false;
		nightmareDarknessShader.setVignetteMode(0.58, 0.44, 0.35);
		nightmareDarknessBm.visible = false;
		nightmareGlassAlpha = 0.0;
		nightmareEyeAlpha = 0.0;
		if (nightmareGlassBm != null) nightmareGlassBm.visible = false;
		if (nightmareEyeBm != null) nightmareEyeBm.visible = false;
		shipDeckBroken = false;
		staticLights.resize(0);
	}

	function loadLevelTile(relUnderSprites:String, repeatWrap:Bool = false):Null<Tile> {
		if (tileCache.exists(relUnderSprites)) {
			return tileCache.get(relUnderSprites);
		}
		var loaded:Null<Tile> = null;
		try {
			loaded = hxd.Res.loader.load("sprites/" + relUnderSprites).toTile();
			if (loaded != null && repeatWrap) {
				var tex:Null<Texture> = loaded.getTexture();
				if (tex != null) tex.wrap = Repeat;
			}
		} catch (_:Dynamic) {
			loaded = null;
		}
		tileCache.set(relUnderSprites, loaded);
		return loaded;
	}

	function loadLevelTileOr(relUnderSprites:String, fallback:Tile):Tile {
		var t = loadLevelTile(relUnderSprites);
		return t != null ? t : fallback;
	}

	inline function nextRand():Float {
		// Deterministic xorshift32 in [0, 1)
		var x = rngState;
		x ^= (x << 13);
		x ^= (x >>> 17);
		x ^= (x << 5);
		rngState = x;
		return ((x & 0x7FFFFFFF) / 2147483647.0);
	}

	static function setUvRectFromTile(rect:h3d.Vector4, tile:Tile):Void {
		var tex = tile.getTexture();
		if (tex != null && tex.width > 0 && tex.height > 0) {
			rect.set(
				tile.x / tex.width,
				tile.y / tex.height,
				tile.width / tex.width,
				tile.height / tex.height
			);
		} else {
			rect.set(0.0, 0.0, 1.0, 1.0);
		}
	}

	static inline function setRgba(out:AreaColorRGBA, r:Float, g:Float, b:Float, a:Float):Void {
		out.r = r;
		out.g = g;
		out.b = b;
		out.a = a;
	}

	static inline function clampF(v:Float, lo:Float, hi:Float):Float {
		return v < lo ? lo : (v > hi ? hi : v);
	}

	static inline function wrapMod(v:Float, m:Float):Float {
		if (m <= 0.0) return 0.0;
		var r = v % m;
		return r < 0.0 ? r + m : r;
	}
}
