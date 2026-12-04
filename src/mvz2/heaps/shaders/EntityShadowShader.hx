package mvz2.heaps.shaders;

import h3d.mat.Texture;

/**
 * 1:1 HXSL port of Assets/Shaders/hlsl/entity_shadow.hlsl & Assets/Shaders/legacy/entity_shadow.shader.
 *
 * Used with BlendMode.Multiply (Blend DstColor Zero):
 *   - Where shadow alpha == 0, outputs (1, 1, 1) (leaves ground untouched)
 *   - Where shadow alpha > 0, darkens toward main.rgb
 *   - Samples _LightMapSpot: when point lights (Furnace, Explosion, etc.) illuminate the shadow,
 *     the shadow smoothly dissolves toward white (1, 1, 1) weighted by lightFactor!
 */
class EntityShadowShader extends hxsl.Shader {
	static var SRC = {
		var absolutePosition : Vec4;
		var pixelColor : Vec4;

		@param var viewSize : Vec2;
		@param var lightMapSpot : Sampler2D;
		@param var lightFlipY : Float;
		@param var lightFactor : Float;
		@param var shadowStrength : Float;

		var vLightUV : Vec2;

		function vertex() {
			var uv = absolutePosition.xy / max(viewSize, vec2(1.0));
			vLightUV = vec2(uv.x, mix(uv.y, 1.0 - uv.y, lightFlipY));
		}

		function fragment() {
			var shadowCol = pixelColor;
			var lightValue = lightMapSpot.get(clamp(vLightUV, vec2(0.0), vec2(1.0)));
			var alpha = clamp(shadowCol.a * shadowStrength, 0.0, 1.0);

			// Exact entity_shadow.hlsl lines 53-55:
			var r = mix(1.0, mix(shadowCol.r, 1.0, clamp(lightValue.r * lightFactor, 0.0, 1.0)), alpha);
			var g = mix(1.0, mix(shadowCol.g, 1.0, clamp(lightValue.g * lightFactor, 0.0, 1.0)), alpha);
			var b = mix(1.0, mix(shadowCol.b, 1.0, clamp(lightValue.b * lightFactor, 0.0, 1.0)), alpha);
			pixelColor = vec4(r, g, b, alpha);
		}
	};

	public function new(lightMapTex:Texture, viewW:Float = 1024.0, viewH:Float = 600.0) {
		super();
		this.viewSize.set(viewW, viewH);
		this.lightMapSpot = lightMapTex;
		this.lightFlipY = 0.0;
		this.lightFactor = 0.75;
		this.shadowStrength = 0.65;
	}
}
