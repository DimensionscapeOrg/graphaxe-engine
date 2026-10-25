package;

import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Material;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.utils.TimeTools;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import gxe.rendering.ModelShaderVariant;
import lime.graphics.opengl.GL;

/** Real first draws, exact loading-time preparation and pixels; CPU timings are diagnostic only. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.rendering.Basic3DRenderer)
class FirstUseShaderGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "First-use oracle requires a safe boundary";
		var checks=0,errors:Array<String>=[],cases:Array<Dynamic>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<30)errors.push(label);}
		var previous=runtime.painter.textureUsageObserver;runtime.painter.textureUsageObserver=null;
		var target=runtime.createRenderTexture(96,96,true,false,1);
		for(array in [false,true])for(kind in ["empty","cpu","gpu","instanced"]) {
			if(array && kind=="empty")continue;
			var cold=new FirstUseGuardRenderer(),prepared=new Basic3DRenderer(),root=new Sprite(),view=new View3D(96,96,cold);
			var texture=Texture.fromColor(8,8,0x88AA55),family:TextureArrayFamily=null;
			var template=new Image3D(texture,24,24),reference:gx.display.BitmapData=null;
			var id=kind+(array ? "-array" : "-2d"),variant=new ModelShaderVariant(kind!="cpu",array,kind=="instanced");
			root.addChild(view);root.addChild(new gx.display.Quad(6,6,0x55BB88));runtime.stage.addChild(root);
			function draw():Float {
				view.invalidate();var start=TimeTools.nowSeconds();
				runtime.renderToTexture(target,root,new Matrix(),1,true,0x152030,1);
				return (TimeTools.nowSeconds()-start)*1000;
			}
			try {
				check(!array || runtime.supportsTextureArrays(),id+": native array capability");
				if(array){family=new TextureArrayFamily("first-use-"+id);family.addTexture(texture);}
				if(kind=="cpu") {
					var image=new Image3D(texture,24,24);image.billboardMode=gxe.display3d.BillboardMode.FULL;image.z=100;view.add3DChild(image);
				} else if(kind!="empty")for(i in 0...(kind=="instanced" ? 3 : 1)) {
					var material=new Material();material.texture=texture;
					var mesh=new Mesh3D(template.vertexData,template.indexData,material);mesh.x=(i-1)*18;mesh.z=100;view.add3DChild(mesh);
				}
				var coldMs=draw(),coldPrograms=cold.shaderCompilationCount;
				check(cold.rejected,id+": exact preparation rejects an active render scope");
				reference=runtime.context.captureRenderTarget(target.renderTarget);
				check(coldPrograms==(kind=="empty" ? 0 : 1),id+": lazy draw compiles only the used variant (actual "+coldPrograms+")");
				if(kind!="empty")check(cold.isModelShaderReady(runtime,variant),id+": drawn variant is cached");
				if(kind=="empty" || kind=="gpu" || kind=="instanced")
					check(cold.vertexBuffer==null && cold.indexBuffer==null,id+": non-CPU draw creates no CPU buffers");
				check(reference.getPixel32(2,2)==0xFF55BB88,id+": 2D sentinel survives mixed rendering");
				var loadingMs=0.;
				if(kind!="empty") {
					prepared.automaticShaderWarmup=false;
					var uploads=runtime.context.getTextureUploadCount(),start=TimeTools.nowSeconds();
					check(prepared.prepareModelShader(runtime,variant),id+": exact preparation initializes a fresh renderer");
					loadingMs=(TimeTools.nowSeconds()-start)*1000;
					check(prepared.shaderCompilationCount==1 && prepared.isModelShaderReady(runtime,variant),id+": loading prepares only the declared variant");
					check(prepared.prepareModelShader(runtime,variant) && prepared.shaderCompilationCount==1,id+": repeated exact preparation is idempotent");
					check(prepared.vertexBuffer==null && prepared.indexBuffer==null && prepared.instanceBuffer==null
						&& !prepared.gpuVertexHandles.iterator().hasNext(),id+": preparation creates no geometry buffers");
					check(!prepared.canPrepareModelShaders(runtime),id+": explicit preparation does not re-enable automatic warmup");
					check(runtime.context.getTextureUploadCount()==uploads,id+": preparation uploads no textures");
				}
				view.renderer=prepared;var before=prepared.shaderCompilationCount,preparedMs=draw();
				check(prepared.shaderCompilationCount==before,id+": first prepared draw needs no program compilation");
				var actual=runtime.context.captureRenderTarget(target.renderTarget),colored=0;
				for(y in 0...96)for(x in 0...96) {
					check(actual.getPixel32(x,y)==reference.getPixel32(x,y),id+": prepared pixels match lazy rendering");
					if(x>=6 && y>=6 && actual.getPixel32(x,y)!=0xFF152030)colored++;
				}
				check(kind=="empty" ? colored==0 : colored>0,id+": expected visible geometry");actual.dispose();
				cases.push({id:id,coldPrograms:coldPrograms,loadingPrograms:before,preparedDrawPrograms:prepared.shaderCompilationCount-before,
					coldDrawMilliseconds:coldMs,loadingMilliseconds:loadingMs,preparedDrawMilliseconds:preparedMs});
				check(GL.getError()==GL.NO_ERROR,id+": no GL errors");
			} catch(error:Dynamic)errors.push(id+": "+Std.string(error));
			root.removeFromParent(true);cold.dispose();prepared.dispose();template.dispose();
			if(reference!=null)reference.dispose();if(family!=null)family.dispose();texture.dispose();
		}
		var disabled=new Basic3DRenderer();disabled.textureArraysEnabled=false;disabled.modelBatchingEnabled=false;
		check(!disabled.prepareModelShader(runtime,new ModelShaderVariant(true,true)),"Disabled arrays cannot be explicitly prepared");
		check(!disabled.prepareModelShader(runtime,new ModelShaderVariant(true,false,true)),"Disabled instancing cannot be explicitly prepared");
		check(disabled.shaderCompilationCount==0 && disabled.vertexBuffer==null && disabled.instanceBuffer==null,"Unsupported exact requests create no programs or buffers");
		disabled.dispose();check(!disabled.prepareModelShader(runtime,new ModelShaderVariant(true,false)),"Disposed renderer cannot be resurrected by exact preparation");
		target.dispose();runtime.painter.textureUsageObserver=previous;runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases,gpuTiming:false};
	}
}

private class FirstUseGuardRenderer extends Basic3DRenderer {
	public var rejected=false;
	public function new()super();
	override public function render(view:View3D,context:gx.gpu.GPUContext):Void {
		try prepareModelShader(context.runtime,new ModelShaderVariant(true,false))catch(_:gx.errors.StateError)rejected=true;
		super.render(view,context);
	}
}
