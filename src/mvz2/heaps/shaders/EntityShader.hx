package mvz2.heaps.shaders;

import h3d.Vector4;
import h3d.mat.Texture;

/**
 * 1:1 HXSL port of MVZ2's core entity shader stack:
 *   - Assets/Shaders/hlsl/entity.hlsl
 *   - Assets/Shaders/hlsl/grayscale.hlsl
 *   - Assets/Shaders/hlsl/hsv.hlsl
 *   - Assets/Shaders/hlsl/burn.hlsl
 *   - Assets/Shaders/hlsl/lighting.hlsl
 */
class EntityShader extends hxsl.Shader {
	static var SRC = {
		var absolutePosition : Vec4;
		var calculatedUV : Vec2;
		var pixelColor : Vec4;

		@param var viewSize : Vec2;

		// _ColorOffset (hit flash, furnace pulse, tint highlight)
		@param var colorOffset : Vec4;

		// _HSVOffset (hue in degrees [-180..180], sat [-100..100], val [-100..100])
		@param var hsvOffset : Vec3;

		// _Grayscale & _GrayscaleFactor
		@param var grayscale : Float;
		@param var grayscaleFactor : Vec3;

		// Burn dissolve (_BurnNoise, _BurnValue, _BurnEdgeColor, _BurnFireColor, _BurnEdgeThreshold)
		@param var burnNoise : Sampler2D;
		@param var burnValue : Float;
		@param var burnEdgeColor : Vec4;
		@param var burnFireColor : Vec4;
		@param var burnEdgeThreshold : Float;
		@param var burnNoiseScale : Vec2;

		// 2D Lightmap (lighting.hlsl)
		@param var lightMapSpot : Sampler2D;
		@param var lightEnabled : Float;
		@param var lightFlipY : Float;
		@param var lightGlobal : Vec4;
		@param var lightBackground : Vec4;

		var vLightUV : Vec2;

		function rgb2hsv(rgb : Vec3) : Vec3 {
			var K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
			var p = mix(vec4(rgb.bg, K.wz), vec4(rgb.gb, K.xy), step(rgb.b, rgb.g));
			var q = mix(vec4(p.xyw, rgb.r), vec4(rgb.r, p.yzx), step(p.x, rgb.r));
			var d = q.x - min(q.w, q.y);
			var e = 1.0e-10;
			var h = abs(q.z + (q.w - q.y) / (6.0 * d + e));
			var s = d / (q.x + e);
			var v = q.x;
			return vec3(h, s, v);
		}

		function hsv2rgb(hsv : Vec3) : Vec3 {
			var modular = mod(hsv.x * 6.0 + vec3(0.0, 4.0, 2.0), 6.0);
			var absolute = abs(modular - 3.0);
			var rgb = clamp(absolute - 1.0, 0.0, 1.0);
			return hsv.z * mix(vec3(1.0, 1.0, 1.0), rgb, hsv.y);
		}

		function toLinear(c : Vec3) : Vec3 {
			return pow(max(c, vec3(0.0001)), vec3(2.2));
		}

		function toGamma(c : Vec3) : Vec3 {
			return pow(max(c, vec3(0.0001)), vec3(1.0 / 2.2));
		}

		function vertex() {
			var uv = absolutePosition.xy / max(viewSize, vec2(1.0));
			vLightUV = vec2(uv.x, mix(uv.y, 1.0 - uv.y, lightFlipY));
		}

		function fragment() {
			var col = pixelColor;

			// 1. Grayscale (grayscale.hlsl)
			if (grayscale > 0.5) {
				var g = dot(col.rgb, grayscaleFactor);
				col.rgb = vec3(g, g, g);
			}

			// 2. HSV Offset (hsv.hlsl)
			if (abs(hsvOffset.x) + abs(hsvOffset.y) + abs(hsvOffset.z) > 0.001) {
				var hsv = rgb2hsv(col.rgb);
				var hue = fract(hsv.x + hsvOffset.x / 360.0);
				var sat = clamp(hsv.y + hsvOffset.y / 100.0, 0.0, 1.0);
				var val = clamp(hsv.z + hsvOffset.z / 100.0, 0.0, 1.0);
				col.rgb = hsv2rgb(vec3(hue, sat, val));
			}

			// 3. Additive _ColorOffset (entity.hlsl line 124)
			col.rgb += colorOffset.rgb * colorOffset.a;

			// 4. Burn Dissolve (burn.hlsl)
			if (burnValue > 0.001) {
				var noiseUV = fract(calculatedUV * burnNoiseScale);
				var noise = burnNoise.get(noiseUV).r - burnValue;
				if (noise <= 0.0) {
					discard;
				}
				if (noise <= burnEdgeThreshold + calculatedUV.y * 0.15) {
					col.rgb = mix(burnEdgeColor.rgb, col.rgb, clamp(noise / max(burnEdgeThreshold, 0.001), 0.0, 1.0));
				}
				if (noise <= burnEdgeThreshold * 0.12) {
					col.rgb = burnFireColor.rgb;
				}
			}

			// 5. 2D Lightmap (lighting.hlsl ApplyLight: saturate(light) prevents daytime over-exposure!)
			if (lightEnabled > 0.5) {
				var spot = lightMapSpot.get(clamp(vLightUV, vec2(0.0), vec2(1.0)));
				var light = clamp(lightGlobal * lightBackground + spot, vec4(0.0), vec4(1.0));
				var colLin = toLinear(col.rgb);
				var lightLin = toLinear(light.rgb);
				colLin = clamp(colLin * lightLin * clamp(light.a, 0.0, 1.0), vec3(0.0), vec3(1.0));
				col.rgb = toGamma(colLin);
			}

			pixelColor = col;
		}
	};

	public function new(burnNoiseTex:Texture, lightMapTex:Texture, viewW:Float = 1024.0, viewH:Float = 600.0) {
		super();
		this.viewSize.set(viewW, viewH);
		this.colorOffset = new Vector4(0, 0, 0, 0);
		this.hsvOffset.set(0, 0, 0);
		this.grayscale = 0.0;
		this.grayscaleFactor.set(0.299, 0.587, 0.114);

		this.burnNoise = burnNoiseTex;
		this.burnValue = 0.0;
		this.burnEdgeColor = new Vector4(0.18, 0.08, 0.04, 1.0);
		this.burnFireColor = new Vector4(1.0, 0.55, 0.10, 1.0);
		this.burnEdgeThreshold = 0.18;
		this.burnNoiseScale.set(2.0, 2.0);

		this.lightMapSpot = lightMapTex;
		this.lightEnabled = 1.0;
		this.lightFlipY = 0.0;
		this.lightGlobal = new Vector4(1, 1, 1, 1);
		this.lightBackground = new Vector4(1, 1, 1, 1);
	}
}
