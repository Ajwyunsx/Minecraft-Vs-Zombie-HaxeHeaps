package mvz2.heaps.shaders;

import h3d.Vector4;
import h3d.mat.Texture;

/**
 * 1:1 HXSL port of ApplyLightParticle from Assets/Shaders/hlsl/lighting.hlsl (lines 113-126).
 * Applied to non-additive world particles (smoke, debris, fragments, gore, broken armor)
 * so particles respond identically to Day/Night global light and dynamic point lights.
 */
class ParticleLightShader extends hxsl.Shader {
	static var SRC = {
		var absolutePosition : Vec4;
		var pixelColor : Vec4;

		@param var viewSize : Vec2;
		@param var lightMapSpot : Sampler2D;
		@param var lightFlipY : Float;
		@param var lightGlobal : Vec4;
		@param var lightEnabled : Float;

		var vLightUV : Vec2;

		function vertex() {
			var uv = absolutePosition.xy / max(viewSize, vec2(1.0));
			vLightUV = vec2(uv.x, mix(uv.y, 1.0 - uv.y, lightFlipY));
		}

		function fragment() {
			var col = pixelColor;
			if (lightEnabled > 0.5) {
				var spot = lightMapSpot.get(clamp(vLightUV, vec2(0.0), vec2(1.0)));
				var light = clamp(lightGlobal + spot, vec4(0.0), vec4(1.0));
				col.rgb *= light.rgb * clamp(light.a, 0.0, 1.0);
			}
			pixelColor = col;
		}
	};

	public function new(lightMapTex:Texture, viewW:Float = 1024.0, viewH:Float = 600.0) {
		super();
		this.viewSize.set(viewW, viewH);
		this.lightMapSpot = lightMapTex;
		this.lightFlipY = 0.0;
		this.lightGlobal = new Vector4(1, 1, 1, 1);
		this.lightEnabled = 1.0;
	}
}
