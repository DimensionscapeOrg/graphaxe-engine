package;

import gx.display.Sprite;
import gx.display.RenderView;
import gx.display.RenderViewMode;
import gx.events.Event;
import gx.rendering.AntialiasMode;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import gxe.rendering.RenderStats3D;
import gxe.rendering.StatsProvider3D;

/** Actual main-frame counts across preparation, presentation and explicit capture boundaries. */
@:access(gxe.rendering.RenderStats3D)
class RenderStats3DGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "Stats oracle requires a safe boundary";
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<20)errors.push(label);}
		var children=runtime.stage.getChildren(),root=new Sprite(),renderer=new StatsObservedRenderer();
		var provider=new StatsProvider3D(runtime),peer=new StatsProvider3D(runtime);
		var texture=Texture.fromColor(8,8,0x88AA55),template=new Image3D(texture,32,32);
		var views:Array<View3D>=[],target=runtime.createRenderTexture(192,96,true,true,1);
		var savedAA=runtime.antialiasMode;
		for(child in children)child.removeFromParent();
		runtime.stage.addChild(root);
		function invalidate():Void {for(view in views)view.invalidateScene();}
		function render():Void {invalidate();runtime.render(null,true,false);}
		function totals():String {
			var stats=RenderStats3D.collectors.get(runtime);
			return '${stats.frame}/${stats.draws}/${stats.meshes}/${stats.triangles}/${stats.uploadBytes}/${stats.cpuUs}';
		}
		function verify(label:String,expected:Int):Void {
			var rows=provider.getRows();
			check(rows[0].value==Std.string(expected),label+': expected $expected draws, got ${rows[0].value}');
			check(rows[1].value==Std.string(expected) && rows[2].value==Std.string(expected*2),label+': mesh/triangle totals ${rows[1].value}/${rows[2].value}');
			check(!runtime.__isMainRenderWorkActive() && !runtime.__isRenderFrameActive(),label+": completed boundaries");
		}
		var nested:Event->Void=null;
		try {
			runtime.antialiasMode=AntialiasMode.OFF;
			provider.setActive(true);peer.setActive(true);
			for(i in 0...2) {
				var view=new View3D(96,96,renderer);view.continuous=true;view.x=i*96;root.addChild(view);views.push(view);
				var material=new gx.rendering.Material();material.texture=texture;
				var mesh=new Mesh3D(template.vertexData,template.indexData,material);mesh.z=100;view.add3DChild(mesh);
			}
			render();verify("Cold offscreen preparation",2);
			check(renderer.preparationDraws==2 && renderer.presentationDraws==0,"Offscreen draws occur before GPU presentation activation");
			check(RenderStats3D.collectors.get(runtime).uploadBytes==204,"Cold shared source uploads counted once across views");
			render();verify("Warm offscreen preparation",2);
			check(RenderStats3D.collectors.get(runtime).uploadBytes==0,"Warm geometry does not report fictitious uploads");
			for(view in views)view.antialiasMode=AntialiasMode.MSAA(4);
			render();verify("View MSAA preparation",2);
			check(peer.getRows()[0].value=="2","Multiple stats providers share one aggregate");
			var before=totals(),excluded=renderer.excludedDraws;
			invalidate();runtime.renderToTexture(target,root);
			check(totals()==before && renderer.excludedDraws==excluded+2,"Explicit offscreen draw does not change main-frame counters");
			invalidate();runtime.renderToTextureInline(target,root);
			check(totals()==before && renderer.excludedDraws==excluded+4,"Inline offscreen draw is also excluded");
			var nestedChecks=0;
			nested=function(_) {
				var before=totals(),excluded=renderer.excludedDraws;
				invalidate();runtime.renderToTexture(target,root);
				check(totals()==before && renderer.excludedDraws==excluded+2,"Capture inside main preparation is excluded");
				check(runtime.__isMainRenderWorkActive(),"Accounting resumes after nested capture");
				invalidate();runtime.renderToTextureInline(target,root);
				check(totals()==before && renderer.excludedDraws==excluded+4,"Nested inline capture is excluded");
				// A failed explicit draw must restore the depth before main-frame work resumes.
				var bad=new RenderView(8,8,function(_)throw "Expected capture failure");root.addChild(bad);
				var rejected=false;try runtime.renderToTexture(target,bad)catch(_:Dynamic)rejected=true;
				check(rejected && runtime.__isMainRenderWorkActive(),"Failed capture restores accounting boundary");
				bad.invalidate();
				rejected=false;try runtime.renderToTextureInline(target,bad)catch(_:Dynamic)rejected=true;
				check(rejected && runtime.__isMainRenderWorkActive(),"Failed inline capture restores accounting boundary");
				bad.removeFromParent(true);nestedChecks++;
			};
			root.addEventListener(Event.RENDER,nested);render();verify("Nested captures",2);
			check(nestedChecks==1,"Nested fixture ran once during main preparation");root.removeEventListener(Event.RENDER,nested);nested=null;
			for(view in views){view.antialiasMode=AntialiasMode.OFF;view.renderViewMode=RenderViewMode.DIRECT;}
			var directBefore=renderer.presentationDraws;render();verify("Direct presentation",2);
			check(renderer.presentationDraws==directBefore+2,"Direct views count during presentation rather than preparation");
			views[0].renderViewMode=RenderViewMode.OFFSCREEN;render();verify("Mixed direct and offscreen",2);
			for(view in views){view.renderViewMode=RenderViewMode.OFFSCREEN;view.continuous=false;}
			render();verify("Cached view refresh",2);
			runtime.render(null,true,false);verify("Cached views without redraw",0);
			check(RenderStats3D.collectors.get(runtime).frame!=runtime.renderFrameIndex,"No-draw frame is not a stale collector replay");
			var fail:Event->Void=function(_)throw "Expected preparation failure";
			root.addEventListener(Event.RENDER,fail);
			var rejected=false;try runtime.render()catch(_:Dynamic)rejected=true;
			root.removeEventListener(Event.RENDER,fail);
			check(rejected && !runtime.__isMainRenderWorkActive() && !runtime.__isRenderFrameActive(),"Preparation failure cannot leak frame activity");
			render();verify("Recovery after failed preparation",2);
			provider.setActive(false);render();check(peer.getRows()[0].value=="2","Peer continues after first provider deactivation");
			peer.setActive(false);render();check(provider.getRows()[0].value=="-","Inactive provider has no misleading numeric sample");
		} catch(error:Dynamic)errors.push(Std.string(error));
		if(nested!=null)root.removeEventListener(Event.RENDER,nested);
		provider.setActive(false);peer.setActive(false);root.removeFromParent(true);renderer.dispose();template.dispose();texture.dispose();target.dispose();
		runtime.antialiasMode=savedAA;for(child in children)runtime.stage.addChild(child);runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,preparationDraws:renderer.preparationDraws,presentationDraws:renderer.presentationDraws,excludedDraws:renderer.excludedDraws};
	}
}

private class StatsObservedRenderer extends Basic3DRenderer {
	public var preparationDraws=0;
	public var presentationDraws=0;
	public var excludedDraws=0;
	public function new()super();
	override public function render(view:View3D,context:gx.gpu.GPUContext):Void {
		if(!context.runtime.__isMainRenderWorkActive())excludedDraws++;
		else if(context.runtime.__isRenderFrameActive())presentationDraws++;
		else preparationDraws++;
		super.render(view,context);
	}
}
