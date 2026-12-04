package mvz2.heaps;

import h2d.Bitmap;
import h2d.Scene;
import h2d.Tile;
import h3d.Vector4;
import h3d.mat.Texture;
import mvz2.heaps.shaders.EntityShader;
import mvz2.heaps.shaders.EntityShadowShader;
import mvz2.heaps.shaders.ParticleLightShader;

/**
 * 1:1 Offscreen 2D Lightmap renderer matching MVZ2's Light.prefab + light.shader + lighting.hlsl.
 *
 * Uses ScaleMode.Stretch(VIEW_WIDTH, VIEW_HEIGHT) so light positions in 1024x600 screen coordinates
 * map PIXEL-PERFECTLY across the full 256x150 RenderTarget (fixing the top-left 1/4 offset bug!),
 * and automatically handles DirectX vs OpenGL BottomLeftCoords UV orientation!
 */
class LightingPass {
	public static inline final MAP_W:Int = 256;
	public static inline final MAP_H:Int = 150;

	public final lightTexture:Texture;
	public final sharedShadowShader:EntityShadowShader;
	public var nightMode:Bool = false;
	public var nightBlend:Float = 0.0;
	public var lightFlipY:Float = 0.0;
	public final globalLight:Vector4 = new Vector4(1, 1, 1, 1);
	public final backgroundLight:Vector4 = new Vector4(1, 1, 1, 1);

	final lightScene:Scene;
	final lightPool:Array<Bitmap> = [];
	final lightCircleTile:Tile;
	var activeCount:Int = 0;

	public function new(?circleTile:Tile) {
		lightTexture = new Texture(MAP_W, MAP_H, [Target]);
		lightTexture.filter = Linear;
		sharedShadowShader = new EntityShadowShader(lightTexture, LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		sharedShadowShader.shadowStrength = 1.0;
		sharedShadowShader.lightFactor = 0.0;
		lightScene = new Scene();
		// CRITICAL: Stretch(1024, 600) maps full 1024x600 screen space 1:1 onto the 256x150 RenderTarget!
		lightScene.scaleMode = Stretch(LevelRenderer.VIEW_WIDTH, LevelRenderer.VIEW_HEIGHT);
		if (circleTile != null) {
			lightCircleTile = circleTile.clone();
		} else {
			lightCircleTile = Tile.fromColor(0xFFFFFF, 16, 16);
		}
		lightCircleTile.setCenterRatio(0.5, 0.5);
	}

	public function setNightMode(isNight:Bool, instant:Bool = false):Void {
		nightMode = isNight;
		if (instant) {
			nightBlend = isNight ? 1.0 : 0.0;
			updateColors();
		}
	}

	public function toggleNightMode():Bool {
		nightMode = !nightMode;
		return nightMode;
	}

	function updateColors():Void {
		// Exact areas.xml Halloween lighting: background #7F7F7F (~0.50) with soft nocturnal moonlight tint
		globalLight.set(
			1.0 + (0.42 - 1.0) * nightBlend,
			1.0 + (0.44 - 1.0) * nightBlend,
			1.0 + (0.56 - 1.0) * nightBlend,
			1.0
		);
		backgroundLight.set(
			1.0 + (0.90 - 1.0) * nightBlend,
			1.0 + (0.92 - 1.0) * nightBlend,
			1.0,
			1.0
		);
	}

	public function update(dt:Float):Void {
		var target = nightMode ? 1.0 : 0.0;
		var step = Math.min(1.0, dt * 3.5);
		nightBlend += (target - nightBlend) * step;
		updateColors();
	}

	public function beginFrame():Void {
		activeCount = 0;
		for (bm in lightPool) bm.visible = false;
	}

	/**
	 * Places an elliptical/circular additive point light directly in 1024x600 screen coordinates!
	 */
	public function addPointLight(screenX:Float, screenY:Float, radiusX:Float, radiusY:Float, r:Float, g:Float, b:Float, intensity:Float = 1.0):Void {
		var bm:Bitmap;
		if (activeCount < lightPool.length) {
			bm = lightPool[activeCount];
		} else {
			bm = new Bitmap(lightCircleTile, lightScene);
			bm.blendMode = Add; // Exact light.shader: Blend SrcAlpha One
			lightPool.push(bm);
		}
		activeCount++;

		var texW = Math.max(1.0, lightCircleTile.width);
		var texH = Math.max(1.0, lightCircleTile.height);

		bm.visible = true;
		bm.x = screenX;
		bm.y = screenY;
		bm.scaleX = (radiusX * 2.0) / texW;
		bm.scaleY = (radiusY * 2.0) / texH;
		bm.color.set(r * intensity, g * intensity, b * intensity, 1.0);
	}

	public function render(engine3d:h3d.Engine):Void {
		// Automatically handle DirectX (top-left RT) vs OpenGL (bottom-left RT) UV convention
		lightFlipY = engine3d.driver.hasFeature(BottomLeftCoords) ? 1.0 : 0.0;
		sharedShadowShader.lightFlipY = lightFlipY;
		sharedShadowShader.lightFactor = 0.35 * nightBlend;
		sharedShadowShader.shadowStrength = 1.0;
		engine3d.pushTarget(lightTexture);
		engine3d.clear(0x000000, 0.0);
		lightScene.checkResize();
		lightScene.render(engine3d);
		engine3d.popTarget();
	}

	public function applyToShader(shader:EntityShader, isBackground:Bool = false):Void {
		shader.lightMapSpot = lightTexture;
		shader.lightEnabled = 1.0;
		shader.lightFlipY = lightFlipY;
		shader.lightGlobal.load(globalLight);
		if (isBackground) {
			shader.lightBackground.load(backgroundLight);
		} else {
			shader.lightBackground.set(1, 1, 1, 1);
		}
	}

	public function applyToShadow(shader:EntityShadowShader, strength:Float):Void {
		shader.lightMapSpot = lightTexture;
		shader.lightFlipY = lightFlipY;
		shader.shadowStrength = strength;
		shader.lightFactor = 0.35 * nightBlend;
	}

	public function applyToParticle(shader:ParticleLightShader):Void {
		shader.lightMapSpot = lightTexture;
		shader.lightFlipY = lightFlipY;
		shader.lightGlobal.load(globalLight);
		shader.lightEnabled = 1.0;
	}

	public static function parseHexColor(hex:String):{r:Float, g:Float, b:Float} {
		if (hex == null || hex.length < 7) return {r: 1.0, g: 1.0, b: 1.0};
		var s = StringTools.startsWith(hex, "#") ? hex.substr(1) : hex;
		var val = Std.parseInt("0x" + s.substr(0, 6));
		if (val == null) return {r: 1.0, g: 1.0, b: 1.0};
		return {
			r: ((val >> 16) & 0xFF) / 255.0,
			g: ((val >> 8) & 0xFF) / 255.0,
			b: (val & 0xFF) / 255.0
		};
	}
}
