package;

import gx.display.BitmapData;
import gx.math.Matrix;
import gx.runtime.GraphaxeRuntime;
import gxe.display3d.Mesh3D;
import gxe.display3d.View3D;
import gxe.display3d.light.DirectionalLight;
import gxe.display3d.light.PointLight;
import gxe.display3d.primitives.Plane;

/** The same light gives the same pixels, whether the graphics card works it out or the renderer does. */
@:access(gx.runtime.GraphaxeRuntime)
class Lighting3DGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "Lighting oracle requires a safe render boundary";
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<20)errors.push(label);}
		var view=new View3D(32,32),target=runtime.createRenderTexture(32,32,true,true,1);
		var mesh:Mesh3D=new Plane(400,400),sun=new DirectionalLight(0xFFFFFF,1),far=new PointLight(0xFFFFFF,1);
		runtime.stage.addChild(view);
		view.camera.z=-200;mesh.x=mesh.y=-200;view.add3DChild(mesh);
		// Lights nothing, but the graphics card isn't asked while there is a point light
		far.x=far.y=far.z=100000;far.range=1;
		function pixel(point:Bool):String {
			if(point)view.add3DChild(far);
			view.invalidateScene();runtime.renderToTexture(target,view,new Matrix(),1,true,0x102030,1);
			var pixels:BitmapData=runtime.context.captureRenderTarget(target.renderTarget),color=pixels.getPixel32(16,16);
			pixels.dispose();if(point)far.removeFromParent();
			return [for(shift in [16,8,0])(color>>>shift)&255].join(",");
		}
		function same(expected:String,label:String):Void {
			var card=pixel(false),own=pixel(true);
			check(card==expected,label+" on the graphics card: "+card+", not "+expected);
			check(own==expected,label+" in the renderer: "+own+", not "+expected);
		}
		function color(value:Int):Void {
			for(vertex in 0...4)mesh.vertexData.setColor(vertex,value);
			mesh.setVertexDataChanged();
		}
		var error:Dynamic=null;
		try {
			var stage=view.stage3D;
			stage.ambientLightColor=0xFFFFFF;
			color(0x404040);
			mesh.lightCeiling=0.5;
			check(pixel(false)=="64,64,64","Without any light a mesh has its colour, and a ceiling no part in it: "+pixel(false));
			mesh.receivesLight=false;same("64,64,64","A mesh that takes no light");mesh.receivesLight=true;mesh.lightCeiling=0;
			stage.ambientLightIntensity=0.5;same("32,32,32","Half light");
			stage.ambientLightIntensity=2;same("128,128,128","Twice the light");
			mesh.lightCeiling=1;same("64,64,64","with a ceiling");mesh.lightCeiling=0;

			stage.ambientLightIntensity=0.5;
			for(vertex in 0...4)mesh.vertexData.setFloat3(vertex,Mesh3D.NORMAL_OFFSET,0,0,0);
			mesh.setVertexDataChanged();view.add3DChild(sun);
			same("32,32,32","Without normals there is only ambient light");

		} catch(caught:Dynamic) error=caught;
		view.dispose();target.dispose();
		if(error!=null)throw error;
		return {checks:checks,errors:errors};
	}
}
