package;

import gxe.display3d.Stage3D;
import gxe.rendering.Basic3DRenderer;

/**
	How bright the 3D renderer makes a mesh. It lights some on the graphics card and others itself, when there are point
	or spot lights for example, so both have to come to the same. Run with
	`-cp tests -lib graphaxe-engine -main Lighting3DSmoke` on Neko; `Lighting3DGpuOracle` compares the pixels.
**/
@:access(gxe.rendering.Basic3DRenderer)
class Lighting3DSmoke
{
	public static function main():Void
	{
		check(lit(0.5, 0.0) == 0.5, "less than full light is itself: " + lit(0.5, 0.0));
		check(lit(1.5, 0.0) == 1.5, "and so is more, without a ceiling: " + lit(1.5, 0.0));
		check(lit(1.5, 1.25) == 1.25, "a ceiling caps it: " + lit(1.5, 1.25));
		check(lit(1.5, 0.75) == 0.75, "also below full light: " + lit(1.5, 0.75));
		check(lit(0.5, 0.75) == 0.5, "and leaves what is under it: " + lit(0.5, 0.75));

		// Models without normals have (0, 0, 0), whose direction is not a number to the graphics card
		var shader = Basic3DRenderer.GPU_VERTEX_SHADER_SOURCE;
		check(shader.indexOf("normalize(") < 0, "the shader only divides by a length that there is");
		Sys.println("Lighting3DSmoke: passed");
	}

	/** What ambient light of an intensity comes to on a vertex that faces no light. **/
	static function lit(intensity:Float, ceiling:Float):Float
	{
		var stage = new Stage3D();
		stage.ambientLightColor = 0xFFFFFF;
		stage.ambientLightIntensity = intensity;
		// The renderer keeps this class to itself
		var lighting:Dynamic = Type.createInstance(Type.resolveClass("gxe.rendering._Basic3DRenderer.LightingParameters"), []);
		lighting.configure(stage, [], [], []);
		return lighting.apply(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, ceiling).red;
	}

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}
