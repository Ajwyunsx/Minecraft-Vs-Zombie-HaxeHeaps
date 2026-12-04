package mvz2.heaps.shaders;

import h3d.Vector4;
import h3d.mat.Texture;

/**
 * 1:1 HXSL port of MVZ2's water surface shader:
 *   - Assets/Shaders/legacy/pool.shader
 *   - Assets/Scripts/Vanilla/GameContent/Models/Components/Area/PoolAnimator.cs
 *   - Assets/Materials/special/pool/pool.mat, pool_nightmare.mat, mountain_river.mat
 *
 * Renders animated water surface ripple distortion, dual-layer scrolling caustics,
 * surface shimmer, and optional 2D lightmap lighting for Ch2 Dream/Nightmare pools
 * and Ch7 Mountain water lanes.
 *
 * Works both with explicit Unity textures (shadeTex + causticTex + lightMapSpot)
 * and out-of-the-box procedurally when attached directly via `bitmap.addShader(new PoolShader())`.
 */
class PoolShader extends hxsl.Shader {
	static var SRC = {
		var absolutePosition : Vec4;
		var calculatedUV : Vec2;
		var pixelColor : Vec4;

		// Primary animation & appearance uniforms
		@param var time : Float;
		@param var intensity : Float;
		@param var color : Vec4;
		@param var causticColor : Vec3;
		@param var flipY : Float;
		@param var viewSize : Vec2;
		@param var uvRect : Vec4;

		// Exact Unity pool.shader / PoolAnimator uniforms
		@param var warpTile : Vec2;
		@param var warp : Float;
		@param var warpTime : Float;
		@param var warpSpeed : Float;
		@param var causticTime : Float;
		@param var causticAlpha : Float;
		@param var shimmerStrength : Float;

		// Texture scale/offset (xy = scale, zw = offset)
		@param var shadeTexST : Vec4;
		@param var causticTexST : Vec4;
		@param var causticTex1ST : Vec4;
		@param var causticTex2ST : Vec4;
		@param var caustic1Speed : Vec2;
		@param var caustic2Speed : Vec2;

		// Optional 1:1 Unity textures (stripped automatically when @const is false)
		@const var useShadeTex : Bool;
		@param var shadeTex : Sampler2D;

		@const var useCausticTex : Bool;
		@param var causticTex : Sampler2D;

		// Optional 2D Lightmap (Assets/Shaders/hlsl/lighting.hlsl ApplyLight)
		@const var useLightMap : Bool;
		@param var lightMapSpot : Sampler2D;
		@param var lightEnabled : Float;
		@param var lightGlobal : Vec4;
		@param var lightBackground : Vec4;

		var vLightUV : Vec2;

		// Exact pool.shader GetModifier(uv): -(pow(value - 1, 2)) + 1 (DX11-safe without pow on negative)
		function getModifier(uv : Vec2) : Float {
			var vx = 1.0 - abs(0.5 - uv.x) * 2.0;
			var vy = 1.0 - abs(0.5 - uv.y) * 2.0;
			var dx = vx - 1.0;
			var dy = vy - 1.0;
			return (1.0 - dx * dx) * (1.0 - dy * dy);
		}

		// Exact pool.shader GetCausticModifier(uv): -(pow(value - 1, 4)) + 1 (DX11-safe)
		function getCausticModifier(uv : Vec2) : Float {
			var vx = 1.0 - abs(0.5 - uv.x) * 2.0;
			var vy = 1.0 - abs(0.5 - uv.y) * 2.0;
			var dx = vx - 1.0;
			var dy = vy - 1.0;
			var dx2 = dx * dx;
			var dy2 = dy * dy;
			return (1.0 - dx2 * dx2) * (1.0 - dy2 * dy2);
		}

		// Exact pool.shader PoolModifyUV(uv, time)
		function poolModifyUV(uv : Vec2, phase : Float) : Vec2 {
			var twoPi = 6.2831853;
			var modifier = getModifier(uv);
			var ox = cos(uv.y * warpTile.x + phase * twoPi) * warp * modifier;
			var oy = sin(uv.x * warpTile.y + phase * twoPi) * warp * modifier;
			return uv + vec2(ox, oy);
		}

		// Exact pool.shader PoolBlend(poolColor, shadeColor, causticColor)
		function poolBlend(poolCol : Vec4, shadeCol : Vec4, causticRgb : Vec3) : Vec4 {
			var result = poolCol;
			var shadeRgb = shadeCol.a * shadeCol.rgb + vec3(1.0 - shadeCol.a);
			result.rgb = shadeCol.a * shadeRgb + (1.0 - shadeCol.a) * result.rgb;
			result.rgb += causticRgb;
			return result;
		}

		// Smooth procedural caustic ridge lattice for zero-texture fallback mode
		function procCaustic(p : Vec2, phase : Float) : Float {
			var w1 = sin(p.x + sin(p.y * 1.15 + phase));
			var w2 = cos(p.y * 1.05 - cos(p.x * 0.95 - phase * 0.8));
			var w3 = sin((p.x + p.y) * 0.72 + phase * 0.65);
			var ridge = 1.0 - abs(w1 + w2 + w3 * 0.5) * 0.42;
			return clamp(ridge, 0.0, 1.0);
		}

		function toLinear(c : Vec3) : Vec3 {
			return pow(max(c, vec3(0.0001)), vec3(2.2));
		}

		function toGamma(c : Vec3) : Vec3 {
			return pow(max(c, vec3(0.0001)), vec3(1.0 / 2.2));
		}

		function vertex() {
			if (useLightMap) {
				var screenUV = absolutePosition.xy / max(viewSize, vec2(1.0));
				vLightUV = vec2(screenUV.x, mix(screenUV.y, 1.0 - screenUV.y, flipY));
			}
		}

		function fragment() {
			var baseCol = pixelColor;
			var localUV = clamp((calculatedUV - uvRect.xy) / max(uvRect.zw, vec2(0.0001)), vec2(0.0), vec2(1.0));

			// Matches pool_warp.anim (4s loop -> 0.25/s) and pool_caustic.anim (20s loop -> 0.05/s)
			var effWarpTime = warpTime + time * warpSpeed * 0.25;
			var effCausticTime = causticTime + time * 0.05;
			var poolUv = poolModifyUV(localUV, effWarpTime);

			// 1. Surface Shade layer (exact _ShadeTex or soft procedural wave trough)
			var shadeCol = vec4(1.0, 1.0, 1.0, 0.0);
			if (useShadeTex) {
				var shadeUV = fract(poolUv * shadeTexST.xy + shadeTexST.zw);
				shadeCol = shadeTex.get(shadeUV);
				shadeCol.a *= clamp(intensity, 0.0, 1.0);
			} else {
				var ripple = sin(poolUv.x * 16.0 + effWarpTime * 6.2831853) * cos(poolUv.y * 12.0 - effWarpTime * 4.5);
				var rimMod = getModifier(localUV);
				shadeCol = vec4(0.75 + 0.25 * ripple, 0.90 + 0.10 * ripple, 1.0, 0.12 * rimMod * clamp(intensity, 0.0, 1.0));
			}

			// 2. Dual-layer Caustic layer (exact SampleCaustic or procedural caustic web + shimmer)
			var baseCausticUV = poolUv * causticTexST.xy + causticTexST.zw;
			var firstUV = baseCausticUV * causticTex1ST.xy + causticTex1ST.zw + caustic1Speed * effCausticTime;
			var secondUV = baseCausticUV * causticTex2ST.xy + causticTex2ST.zw + caustic2Speed * effCausticTime;
			var causticMod = getCausticModifier(localUV);

			var causticRgb = vec3(0.0);
			if (useCausticTex) {
				var c1 = causticTex.get(fract(firstUV)).rgb;
				var c2 = causticTex.get(fract(secondUV)).rgb;
				var rawCaustic = min(c1, c2) * causticMod - vec3(causticAlpha);
				causticRgb = rawCaustic * causticColor * intensity;
			} else {
				var p1 = procCaustic(firstUV * vec2(7.5, 5.5), effWarpTime * 6.2831853);
				var p2 = procCaustic(secondUV * vec2(7.5, 5.5) + vec2(1.7, 2.3), -effWarpTime * 6.2831853);
				var web = min(p1, p2);
				var crest = smoothstep(0.48, 0.92, web);
				var shimmerWave = sin(poolUv.x * 20.0 + poolUv.y * 11.0 + time * 4.0) * 0.5 + 0.5;
				var s2 = shimmerWave * shimmerWave;
				var shimmer = s2 * s2 * shimmerStrength;
				var rawVal = (web * 0.45 + crest * 0.60 + shimmer) * causticMod - causticAlpha * 0.35;
				causticRgb = vec3(rawVal) * causticColor * intensity;
			}

			// 3. Exact PoolBlend + tint color
			var blended = poolBlend(baseCol, shadeCol, causticRgb) * color;
			blended = clamp(blended, vec4(0.0), vec4(1.0));
			blended.a = clamp(baseCol.a * color.a, 0.0, 1.0);

			// 4. Optional 2D Lightmap (lighting.hlsl ApplyLight)
			if (useLightMap && lightEnabled > 0.5) {
				var spot = lightMapSpot.get(clamp(vLightUV, vec2(0.0), vec2(1.0)));
				var light = clamp(lightGlobal * lightBackground + spot, vec4(0.0), vec4(1.0));
				var colLin = toLinear(blended.rgb);
				var lightLin = toLinear(light.rgb);
				colLin = clamp(colLin * lightLin * clamp(light.a, 0.0, 1.0), vec3(0.0), vec3(1.0));
				blended.rgb = toGamma(colLin);
			}

			pixelColor = blended;
		}
	};

	public function new(?shadeTex:Texture, ?causticTex:Texture, ?lightMapTex:Texture, viewW:Float = 1024.0, viewH:Float = 600.0) {
		super();
		this.time = 0.0;
		this.intensity = 1.0;
		this.color = new Vector4(1.0, 1.0, 1.0, 1.0);
		this.causticColor.set(1.0, 1.0, 1.0);
		this.flipY = 0.0;
		this.viewSize.set(viewW, viewH);
		this.uvRect = new Vector4(0.0, 0.0, 1.0, 1.0);

		// Exact pool.mat & Pool.prefab defaults
		this.warpTile.set(1.0, 1.0);
		this.warp = 0.01;
		this.warpTime = 0.0;
		this.warpSpeed = 1.0;
		this.causticTime = 0.0;
		this.causticAlpha = 0.3;
		this.shimmerStrength = 0.18;

		this.shadeTexST = new Vector4(1.0, 1.0, 0.0, 0.0);
		this.causticTexST = new Vector4(1.0, 1.0, 0.0, 0.0);
		this.causticTex1ST = new Vector4(0.5, 1.0, 0.0, 0.0);
		this.causticTex2ST = new Vector4(1.0, 1.0, 0.0, 0.0);
		this.caustic1Speed.set(0.0, -1.0);
		this.caustic2Speed.set(0.0, 1.0);

		this.useShadeTex = shadeTex != null;
		if (shadeTex != null) this.shadeTex = shadeTex;

		this.useCausticTex = causticTex != null;
		if (causticTex != null) this.causticTex = causticTex;

		this.useLightMap = lightMapTex != null;
		if (lightMapTex != null) this.lightMapSpot = lightMapTex;
		this.lightEnabled = 1.0;
		this.lightGlobal = new Vector4(1.0, 1.0, 1.0, 1.0);
		this.lightBackground = new Vector4(1.0, 1.0, 1.0, 1.0);
	}

	public function setShadeTexture(tex:Null<Texture>):Void {
		this.useShadeTex = tex != null;
		if (tex != null) this.shadeTex = tex;
	}

	public function setCausticTexture(tex:Null<Texture>):Void {
		this.useCausticTex = tex != null;
		if (tex != null) this.causticTex = tex;
	}

	public function setLightMap(tex:Null<Texture>, flipY:Float = 0.0):Void {
		this.useLightMap = tex != null;
		if (tex != null) this.lightMapSpot = tex;
		this.flipY = flipY;
	}

	/** Configures Ch2 Dream pool defaults (Assets/Materials/special/pool/pool.mat). */
	public function setDreamStyle():Void {
		this.color.set(1.0, 1.0, 1.0, 1.0);
		this.causticColor.set(0.85, 0.96, 1.0);
		this.causticTexST.set(1.0, 1.0, 0.0, 0.0);
		this.causticTex1ST.set(0.5, 1.0, 0.0, 0.0);
		this.causticTex2ST.set(1.0, 1.0, 0.0, 0.0);
		this.caustic1Speed.set(0.0, -1.0);
		this.caustic2Speed.set(0.0, 1.0);
		this.warp = 0.01;
		this.causticAlpha = 0.3;
	}

	/** Configures Ch2 Nightmare pool defaults (Assets/Materials/special/pool/pool_nightmare.mat). */
	public function setNightmareStyle():Void {
		this.color.set(0.92, 0.72, 0.85, 1.0);
		this.causticColor.set(0.95, 0.30, 0.45);
		this.causticTexST.set(0.5, 0.5, 0.0, 0.0);
		this.causticTex1ST.set(0.5, 1.0, 0.0, 0.0);
		this.causticTex2ST.set(1.0, 1.0, 0.0, 0.0);
		this.caustic1Speed.set(0.0, -1.0);
		this.caustic2Speed.set(0.0, 1.0);
		this.warp = 0.012;
		this.causticAlpha = 0.3;
	}

	/** Configures Ch7 Mountain river defaults (Assets/Materials/special/pool/mountain_river.mat). */
	public function setMountainRiverStyle():Void {
		this.color.set(0.90, 0.96, 1.0, 1.0);
		this.causticColor.set(0.88, 0.98, 1.0);
		this.causticTexST.set(1.0, 1.0, 0.0, 0.0);
		this.causticTex1ST.set(0.64, 1.0, 0.0717, 0.0928);
		this.causticTex2ST.set(1.0, 1.0, 0.9583, 0.9958);
		this.caustic1Speed.set(-1.2, -0.35);
		this.caustic2Speed.set(-0.7, 0.35);
		this.warp = 0.014;
		this.causticAlpha = 0.3;
	}
}
