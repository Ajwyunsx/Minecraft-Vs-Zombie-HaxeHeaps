package mvz2.heaps.shaders;

import h3d.Vector4;

/**
 * 1:1 HXSL port of MVZ2's Seija inversion shader:
 *   - Assets/Shaders/legacy/entity_reverse.shader
 *   - Assets/Materials/special/reverse.mat
 *   - Assets/GameContent/Assets/mvz2/models/effect/seija_faint_effect.prefab
 *
 * In Unity, `entity_reverse.shader` uses `Blend OneMinusDstColor OneMinusSrcAlpha` with
 * premultiplied RGB (`main.rgb *= main.a`) to color-invert everything behind Seija's spell fields.
 * Because Heaps `h2d.BlendMode` does not expose `OneMinusDstColor`, this HXSL shader supports:
 *   1. Direct color + spatial inversion (`premulMaskMode = 0.0`, default) on any `h2d.Bitmap`
 *      or RenderTarget: inverts RGB (`1.0 - rgb`) weighted by `intensity`, flips UVs spatially
 *      via `flipX` / `flipY` (atlas-safe via `uvRect`), and optionally restricts inversion to
 *      an expanding Seija shockwave circle (`radius > 0`) with a glowing crimson/cyan rim.
 *   2. Exact 1:1 Unity premultiplied output (`premulMaskMode = 1.0`) when paired with a custom
 *      `h3d.mat.Pass` configured for `OneMinusDstColor / OneMinusSrcAlpha`.
 */
class ReverseShader extends hxsl.Shader {
	static var SRC = {
		var calculatedUV : Vec2;
		var pixelColor : Vec4;

		// Primary uniforms
		@param var time : Float;
		@param var intensity : Float;
		@param var color : Vec4;
		@param var flipX : Float;
		@param var flipY : Float;
		@param var uvRect : Vec4;

		// Optional expanding Seija inversion circle (radius <= 0 inverts the whole sprite/quad)
		@param var center : Vec2;
		@param var radius : Float;
		@param var edgeWidth : Float;

		// Seija crimson/cyan inverted aura shimmer & Unity premultiplied pass toggle
		@param var accentAmount : Float;
		@param var premulMaskMode : Float;

		var vLocalUV : Vec2;

		function vertex() {
			var localUV = clamp((calculatedUV - uvRect.xy) / max(uvRect.zw, vec2(0.0001)), vec2(0.0), vec2(1.0));
			vLocalUV = localUV;
			// Clean binary spatial flip (avoids mid-lerp UV collapse to 0.5)
			var fx = step(0.5, flipX);
			var fy = step(0.5, flipY);
			var flipped = vec2(
				mix(localUV.x, 1.0 - localUV.x, fx),
				mix(localUV.y, 1.0 - localUV.y, fy)
			);
			calculatedUV = uvRect.xy + flipped * uvRect.zw;
		}

		function fragment() {
			var col = pixelColor * color;

			if (premulMaskMode > 0.5) {
				// Exact 1:1 Assets/Shaders/legacy/entity_reverse.shader lines 64-66
				col.rgb *= col.a;
				pixelColor = col;
			} else {
				var invMask = 1.0;
				var ringGlow = 0.0;
				if (radius > 0.001) {
					var dist = distance(vLocalUV, center);
					var w = max(edgeWidth, 0.005);
					invMask = 1.0 - smoothstep(radius - w, radius + w, dist);
					var ringInner = smoothstep(radius - w * 2.0, radius, dist);
					var ringOuter = 1.0 - smoothstep(radius, radius + w * 1.5, dist);
					ringGlow = ringInner * ringOuter;
				}

				var effInvert = clamp(intensity * invMask, 0.0, 1.0);
				var wave = 0.5 + 0.5 * sin(vLocalUV.y * 18.0 - time * 5.0 + vLocalUV.x * 6.0);
				var invertedRgb = vec3(1.0, 1.0, 1.0) - col.rgb;

				if (accentAmount > 0.001) {
					var seijaShift = mix(vec3(1.0, 0.86, 0.92), vec3(0.84, 0.96, 1.0), wave);
					invertedRgb = clamp(invertedRgb * mix(vec3(1.0), seijaShift, clamp(accentAmount, 0.0, 1.0)), vec3(0.0), vec3(1.0));
				}

				col.rgb = mix(col.rgb, invertedRgb, effInvert);

				if (ringGlow > 0.001) {
					var ringCol = mix(vec3(1.0, 0.16, 0.32), vec3(0.16, 0.86, 1.0), wave);
					col.rgb = clamp(col.rgb + ringCol * ringGlow * clamp(intensity, 0.0, 1.0), vec3(0.0), vec3(1.0));
				}

				pixelColor = col;
			}
		}
	};

	public function new(intensity:Float = 1.0, flipX:Float = 0.0, flipY:Float = 0.0) {
		super();
		this.time = 0.0;
		this.intensity = intensity;
		this.color = new Vector4(1.0, 1.0, 1.0, 1.0);
		this.flipX = flipX;
		this.flipY = flipY;
		this.uvRect = new Vector4(0.0, 0.0, 1.0, 1.0);

		this.center.set(0.5, 0.5);
		this.radius = 0.0;
		this.edgeWidth = 0.03;

		this.accentAmount = 0.25;
		this.premulMaskMode = 0.0;
	}

	/** Sets both horizontal and vertical spatial inversion flags cleanly. */
	public function setFlip(horizontal:Bool, vertical:Bool):Void {
		this.flipX = horizontal ? 1.0 : 0.0;
		this.flipY = vertical ? 1.0 : 0.0;
	}

	/** Configures an expanding Seija radial inversion shockwave centered at normalized `(cx, cy)`. */
	public function setShockwave(cx:Float, cy:Float, radius:Float, edgeWidth:Float = 0.03):Void {
		this.premulMaskMode = 0.0;
		this.center.set(cx, cy);
		this.radius = radius;
		this.edgeWidth = edgeWidth;
	}

	/** Switches to exact 1:1 Unity `entity_reverse.shader` premultiplied blend mask output. */
	public function setUnityPremulMaskMode():Void {
		this.premulMaskMode = 1.0;
		this.flipX = 0.0;
		this.flipY = 0.0;
	}
}
