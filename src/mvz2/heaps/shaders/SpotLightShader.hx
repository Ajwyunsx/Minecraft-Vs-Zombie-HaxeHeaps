package mvz2.heaps.shaders;

/**
 * 1:1 HXSL port of Assets/Shaders/legacy/light.shader.
 * Renders smooth radial falloff point lights onto the offscreen 2D lightmap.
 */
class SpotLightShader extends hxsl.Shader {
	static var SRC = {
		var calculatedUV : Vec2;
		var pixelColor : Vec4;

		function fragment() {
			var d = length((calculatedUV - vec2(0.5, 0.5)) * 2.0);
			var falloff = clamp(1.0 - d, 0.0, 1.0);
			// Smooth quadratic radial falloff matching MVZ2 spotlight glow
			var atten = falloff * falloff * (3.0 - 2.0 * falloff);
			pixelColor = vec4(pixelColor.rgb * atten, atten * pixelColor.a);
		}
	};

	public function new() {
		super();
	}
}
