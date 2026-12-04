package mvz2.heaps.shaders;

import h3d.Vector4;
import h3d.mat.Texture;

/**
 * 1:1 HXSL port of MVZ2's Nightmare Darkness shader:
 *   - Assets/Shaders/legacy/nightmare_darkness.shader
 *   - Assets/Materials/special/nightmare_darkness.mat
 *   - Assets/Scripts/Vanilla/GameContent/Models/Components/Effects/NightmareDarknessModel.cs
 *
 * Supports two seamlessly switchable modes:
 *   - `vignetteMode = 1.0` (default): Ch2 Nightmare / Nightmareaper ambient radial vignette
 *     with pulsing dark fog creeping inward from screen edges and optional blinking nightmare eyes.
 *   - `vignetteMode = 0.0`: Exact 1:1 Unity `nightmare_darkness.shader` blackout disc
 *     (`col.a = saturate(col.a - max(1 - radius, noise) * (1 - diff))`) used by Nightmareaper's
 *     expanding/shrinking darkness attack.
 */
class NightmareDarknessShader extends hxsl.Shader {
	static var SRC = {
		var calculatedUV : Vec2;
		var pixelColor : Vec4;

		// Core uniforms
		@param var time : Float;
		@param var intensity : Float;
		@param var color : Vec4;
		@param var fogColor : Vec3;
		@param var fogTint : Float;
		@param var eyeColor : Vec3;
		@param var eyeIntensity : Float;
		@param var flipY : Float;
		@param var uvRect : Vec4;

		// Exact Unity nightmare_darkness.shader uniforms
		@param var center : Vec2;
		@param var radius : Float;
		@param var edge : Float;
		@param var vignetteMode : Float;
		@param var pulseSpeed : Float;
		@param var pulseAmount : Float;
		@param var noiseScale : Vec2;
		@param var noiseOffset : Vec2;
		@param var noiseScroll : Vec2;

		// Optional 1:1 _NoiseTex (falls back to smooth procedural value noise if null)
		@const var useNoiseTex : Bool;
		@param var noiseTex : Sampler2D;

		function hash21(p : Vec2) : Float {
			var q = fract(p * vec2(123.34, 456.21));
			q += vec2(dot(q, q + vec2(45.32)));
			return fract(q.x * q.y);
		}

		function valueNoise(p : Vec2) : Float {
			var i = floor(p);
			var f = fract(p);
			var u = f * f * (vec2(3.0) - 2.0 * f);
			var a = hash21(i);
			var b = hash21(i + vec2(1.0, 0.0));
			var c = hash21(i + vec2(0.0, 1.0));
			var d = hash21(i + vec2(1.0, 1.0));
			return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
		}

		function evalNightmareEyes(uv : Vec2, t : Float) : Float {
			var grid = uv * vec2(5.0, 3.0);
			var cell = floor(grid);
			var local = fract(grid) - vec2(0.5);

			var seed = hash21(cell + vec2(7.13, 19.47));
			// Only ~55% of peripheral cells host an eerie watching eye
			var present = step(0.45, seed);
			var jitter = vec2(hash21(cell + vec2(3.1, 1.7)) - 0.5, hash21(cell + vec2(9.2, 4.3)) - 0.5) * 0.35;
			var p = local - jitter;

			// Blink cycle (slow open/close pulse unique per eye)
			var blinkWave = sin(t * (1.1 + seed * 0.9) + seed * 6.2831853);
			var openness = smoothstep(0.15, 0.72, blinkWave);

			// Almond eye silhouette with dark vertical slit pupil
			var ex = p.x * 5.2;
			var ey = p.y * (11.5 / max(openness, 0.08));
			var eyeDist = length(vec2(ex, ey));
			var sclera = smoothstep(0.52, 0.22, eyeDist);
			var pupil = smoothstep(0.09, 0.18, abs(p.x) * 5.2 + abs(p.y) * 1.4);
			return present * openness * sclera * pupil;
		}

		function fragment() {
			var uv = clamp((calculatedUV - uvRect.xy) / max(uvRect.zw, vec2(0.0001)), vec2(0.0), vec2(1.0));
			uv.y = mix(uv.y, 1.0 - uv.y, flipY);

			var col = pixelColor * color;
			var baseAlpha = col.a;

			// Exact nightmare_darkness.shader line 71: dis = distance(center, uv) * 2
			var dis = distance(center, uv) * 2.0;
			var safeEdge = max(edge, 0.001);
			var pulse = sin(time * pulseSpeed) * pulseAmount;
			var effRadius = clamp(radius + pulse, 0.0, 1.5);

			// Exact nightmare_darkness.shader lines 74-78 dual-layer noise
			var nUV = uv * noiseScale + noiseOffset;
			var noise1UV = nUV + noiseScroll * time;
			var noise2UV = nUV * 0.4 + vec2(0.1, 0.1) - noiseScroll * time * 0.65;
			var noise = 0.0;
			if (useNoiseTex) {
				var n1 = noiseTex.get(fract(noise1UV)).r;
				var n2 = noiseTex.get(fract(noise2UV)).r;
				noise = n1 + n2;
			} else {
				var p1 = valueNoise(noise1UV * 3.0);
				var p2 = valueNoise(noise2UV * 3.0);
				noise = p1 + p2;
			}

			var darkAlpha = 0.0;
			if (vignetteMode < 0.5) {
				// Exact 1:1 Unity nightmare_darkness.shader lines 72 & 80
				var diff = (effRadius + safeEdge - dis) / safeEdge;
				darkAlpha = clamp(baseAlpha - max(1.0 - effRadius, noise) * (1.0 - diff), 0.0, 1.0);
			} else {
				// Ambient Ch2 Nightmare radial vignette: clear center, ragged pulsing dark fog at perimeter
				var vigDiff = (dis - effRadius) / safeEdge;
				var fogWave = mix(0.60, 1.40, clamp(noise * 0.5, 0.0, 1.0));
				darkAlpha = clamp(vigDiff * fogWave * baseAlpha, 0.0, 1.0);
			}

			// Subtle smoky nightmare mist tint along the transition rim
			var rim = darkAlpha * (1.0 - darkAlpha) * 4.0;
			col.rgb = clamp(col.rgb + fogColor * rim * fogTint, vec3(0.0), vec3(1.0));

			// Optional pulsing watching eyes embedded in the deep nightmare fog
			if (eyeIntensity > 0.001) {
				var eyeMask = evalNightmareEyes(uv, time) * smoothstep(0.35, 0.82, darkAlpha);
				col.rgb = mix(col.rgb, eyeColor, clamp(eyeMask * eyeIntensity, 0.0, 1.0));
			}

			col.a = clamp(darkAlpha * clamp(intensity, 0.0, 1.0), 0.0, 1.0);
			pixelColor = col;
		}
	};

	public function new(?noiseTex:Texture) {
		super();
		this.time = 0.0;
		this.intensity = 0.9;
		// Deep nightmare void tint works on both white and black Bitmap tiles
		this.color = new Vector4(0.03, 0.01, 0.05, 1.0);
		this.fogColor.set(0.16, 0.03, 0.24);
		this.fogTint = 0.45;
		this.eyeColor.set(0.95, 0.12, 0.24);
		this.eyeIntensity = 0.35;
		this.flipY = 0.0;
		this.uvRect = new Vector4(0.0, 0.0, 1.0, 1.0);

		this.center.set(0.5, 0.5);
		this.radius = 0.55;
		this.edge = 0.45;
		this.vignetteMode = 1.0;
		this.pulseSpeed = 1.6;
		this.pulseAmount = 0.06;
		// Exact nightmare_darkness.mat _NoiseTex_ST = (3, 3, 0, 0)
		this.noiseScale.set(3.0, 3.0);
		this.noiseOffset.set(0.0, 0.0);
		this.noiseScroll.set(0.035, 0.02);

		this.useNoiseTex = noiseTex != null;
		if (noiseTex != null) this.noiseTex = noiseTex;
	}

	public function setNoiseTexture(tex:Null<Texture>):Void {
		this.useNoiseTex = tex != null;
		if (tex != null) this.noiseTex = tex;
	}

	/**
	 * Switches to exact 1:1 Unity `nightmare_darkness.shader` blackout disc mode
	 * (matches `NightmareDarknessModel.cs`: `radius` 1.0 = full blackout, shrinking to 0.0).
	 */
	public function setUnityDiscMode(discRadius:Float = 1.0, edgeWidth:Float = 0.2):Void {
		this.vignetteMode = 0.0;
		this.radius = discRadius;
		this.edge = edgeWidth;
		this.color.set(0.0, 0.0, 0.0, 1.0);
		this.fogTint = 0.0;
		this.eyeIntensity = 0.0;
		this.pulseAmount = 0.0;
	}

	/**
	 * Switches to Ch2 Nightmare ambient / Nightmareaper radial vignette mode
	 * (clear center around the lawn, pulsing dark nightmare fog & optional eyes at edges).
	 */
	public function setVignetteMode(innerRadius:Float = 0.55, edgeWidth:Float = 0.45, eyes:Float = 0.35):Void {
		this.vignetteMode = 1.0;
		this.radius = innerRadius;
		this.edge = edgeWidth;
		this.color.set(0.03, 0.01, 0.05, 1.0);
		this.fogTint = 0.45;
		this.eyeIntensity = eyes;
		this.pulseAmount = 0.06;
	}
}
