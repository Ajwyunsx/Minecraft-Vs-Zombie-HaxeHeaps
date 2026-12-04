package mvz2.heaps.shaders;

import h3d.Vector4;
import h3d.mat.Texture;

/**
 * 1:1 HXSL port of MVZ2's Volumetric Light shader:
 *   - Assets/Shaders/legacy/volume_light.shader (Blend SrcAlpha One -> use `bitmap.blendMode = Add`)
 *   - Assets/Materials/light/volume_light.mat
 *   - Assets/Prefabs/Level/Level.prefab (`Volume` full-screen lightmap haze, alpha ~0.051)
 *
 * Designed to be attached directly to an additive `h2d.Bitmap` (`bitmap.blendMode = Add`):
 *   - Procedural volumetric light beams/shafts for Ch4 Mausoleum, Ch5 Ship, and Ch6 Palace
 *     (`beamIntensity > 0`, driven smoothly by `time`, `beamAngle`, `beamCount`, `beamSoftness`).
 *   - Exact 1:1 Unity `volume_light.shader` lightmap bloom pass (`setUnityLightmapMode(...)`).
 */
class VolumeLightShader extends hxsl.Shader {
	static var SRC = {
		var calculatedUV : Vec2;
		var pixelColor : Vec4;

		// Primary uniforms
		@param var time : Float;
		@param var intensity : Float;
		@param var color : Vec4;
		@param var flipY : Float;
		@param var uvRect : Vec4;

		// Volumetric beam/shaft parameters
		@param var beamIntensity : Float;
		@param var beamAngle : Float;
		@param var beamCount : Float;
		@param var beamSoftness : Float;
		@param var beamDriftSpeed : Float;
		@param var verticalFalloff : Float;
		@param var edgeFade : Float;

		// Optional 1:1 Unity _LightMapSpot bloom overlay (Level.prefab `Volume`)
		@const var useLightMap : Bool;
		@param var lightMapTex : Sampler2D;
		@param var lightMapStrength : Float;

		function fragment() {
			var uv = clamp((calculatedUV - uvRect.xy) / max(uvRect.zw, vec2(0.0001)), vec2(0.0), vec2(1.0));
			var sampleUV = vec2(uv.x, mix(uv.y, 1.0 - uv.y, flipY));

			var col = pixelColor * color;
			var outRgb = col.rgb;
			var outAlpha = col.a;

			// Optional 1:1 volumetric bloom from offscreen 2D lightmap
			var lmMask = 0.0;
			var lmRgb = vec3(0.0);
			if (useLightMap) {
				var lm = lightMapTex.get(sampleUV);
				lmRgb = lm.rgb * color.rgb;
				lmMask = lm.a * lightMapStrength;
			}

			if (beamIntensity > 0.001) {
				var twoPi = 6.2831853;
				var rayCoord = sampleUV.x + sampleUV.y * beamAngle;

				// Dual-frequency soft diagonal light shafts with slow atmospheric sway
				var wave1 = sin(rayCoord * beamCount * twoPi + time * beamDriftSpeed) * 0.5 + 0.5;
				var wave2 = sin(rayCoord * (beamCount * 0.57) * twoPi - time * beamDriftSpeed * 0.72 + 1.4) * 0.5 + 0.5;
				var thresh = clamp(1.0 - beamSoftness, 0.05, 0.92);
				var shaft1 = smoothstep(thresh * 0.55, 1.0, wave1);
				var shaft2 = smoothstep(thresh * 0.35, 1.0, wave2) * 0.65;

				// Subtle dust-mote / atmospheric shimmer along each beam
				var shimmer = 0.86 + 0.14 * sin(sampleUV.y * 14.0 - time * 1.25 + rayCoord * 9.0);

				// Smooth top-to-bottom attenuation + soft edge feathering (prevents hard quad seams)
				var vAtten = clamp(1.0 - sampleUV.y * verticalFalloff * 0.72, 0.0, 1.0);
				var vFade = vAtten * vAtten * smoothstep(0.0, 0.06, sampleUV.y);
				var hEdge = max(edgeFade, 0.001);
				var hFade = smoothstep(0.0, hEdge, sampleUV.x) * smoothstep(0.0, hEdge, 1.0 - sampleUV.x);

				var beamMask = clamp((shaft1 + shaft2) * shimmer * vFade * hFade * beamIntensity, 0.0, 1.0);

				if (useLightMap) {
					var combinedAlpha = clamp(beamMask * outAlpha + lmMask, 0.0, 1.0);
					var lmWeight = lmMask / max(combinedAlpha, 0.0001);
					outRgb = mix(outRgb, lmRgb, clamp(lmWeight, 0.0, 1.0));
					outAlpha = combinedAlpha;
				} else {
					outAlpha *= beamMask;
				}
			} else if (useLightMap) {
				// Pure 1:1 Level.prefab Volume lightmap pass
				outRgb = lmRgb;
				outAlpha = lmMask * color.a;
			}

			// Exact volume_light.shader outputs un-premultiplied RGB with Alpha for Blend SrcAlpha One (Add)
			pixelColor = vec4(outRgb, clamp(outAlpha * max(intensity, 0.0), 0.0, 1.0));
		}
	};

	public function new(?lightMapTex:Texture) {
		super();
		this.time = 0.0;
		this.intensity = 0.65;
		this.color = new Vector4(1.0, 0.94, 0.78, 1.0);
		this.flipY = 0.0;
		this.uvRect = new Vector4(0.0, 0.0, 1.0, 1.0);

		this.beamIntensity = 1.0;
		this.beamAngle = 0.35;
		this.beamCount = 5.0;
		this.beamSoftness = 0.55;
		this.beamDriftSpeed = 0.25;
		this.verticalFalloff = 1.35;
		this.edgeFade = 0.15;

		this.useLightMap = lightMapTex != null;
		if (lightMapTex != null) this.lightMapTex = lightMapTex;
		// Exact Level.prefab `Volume` RawImage alpha (13 / 255)
		this.lightMapStrength = 0.051;
	}

	public function setLightMapTexture(tex:Null<Texture>, flipY:Float = 0.0):Void {
		this.useLightMap = tex != null;
		if (tex != null) this.lightMapTex = tex;
		this.flipY = flipY;
	}

	/** Configures Ch4 Mausoleum cool spectral cyan-jade shafts. */
	public function setMausoleumStyle():Void {
		this.color.set(0.55, 0.92, 0.88, 0.55);
		this.intensity = 0.60;
		this.beamIntensity = 1.0;
		this.beamAngle = 0.28;
		this.beamCount = 4.0;
		this.beamSoftness = 0.52;
		this.beamDriftSpeed = 0.22;
		this.verticalFalloff = 1.35;
	}

	/** Configures Ch6 Palace warm golden-amber hall shafts. */
	public function setPalaceStyle():Void {
		this.color.set(1.0, 0.86, 0.52, 0.60);
		this.intensity = 0.68;
		this.beamIntensity = 1.0;
		this.beamAngle = 0.42;
		this.beamCount = 5.0;
		this.beamSoftness = 0.58;
		this.beamDriftSpeed = 0.20;
		this.verticalFalloff = 1.25;
	}

	/** Configures Ch5 Ship atmospheric twilight/moonlight deck beams. */
	public function setShipStyle():Void {
		this.color.set(0.72, 0.84, 1.0, 0.52);
		this.intensity = 0.58;
		this.beamIntensity = 1.0;
		this.beamAngle = -0.30;
		this.beamCount = 4.0;
		this.beamSoftness = 0.62;
		this.beamDriftSpeed = 0.30;
		this.verticalFalloff = 1.40;
	}

	/** Configures exact 1:1 Unity `Level.prefab` full-screen lightmap bloom overlay (`BlendMode.Add`). */
	public function setUnityLightmapMode(?lightMapTex:Texture, strength:Float = 0.051, flipY:Float = 0.0):Void {
		this.beamIntensity = 0.0;
		this.color.set(1.0, 1.0, 1.0, 1.0);
		this.intensity = 1.0;
		this.lightMapStrength = strength;
		this.flipY = flipY;
		if (lightMapTex != null) {
			this.useLightMap = true;
			this.lightMapTex = lightMapTex;
		}
	}
}
