package;

import gx.display.BitmapData;
import gx.display.Quad;
import gx.display.RenderView;
import gx.display.RenderViewMode;
import gx.display.Sprite;
import gx.display._internal.GPUViewGLState;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.AntialiasMode;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gxe.display3d.BillboardMode;
import gxe.display3d.Image3D;
import gxe.display3d.Surface;
import gxe.display3d.View3D;
import lime.graphics.opengl.GL;

/** Compare queried and tracked handoffs on the real GPU, including nested target scopes. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.display._internal.GPUViewGLState)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.display.RenderView)
@:access(gxe.assets._internal.ResidencyCoordinator)
class ManagedRenderStateGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if (runtime.isRenderScopeActive()) throw "Managed state oracle requires a safe boundary";
		var checks=0, errors:Array<String>=[], cases:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++; if (!ok && errors.length<24) errors.push(label);}
		var context:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		var owner=gxe.assets._internal.ResidencyCoordinator.runtimes.get(runtime),workObserver=runtime.workObserver;
		var hostChildren=runtime.stage.getChildren();
		var observer=runtime.painter.textureUsageObserver; runtime.painter.textureUsageObserver=null;
		var root=new Sprite(), clipped=new Sprite(), view=new View3D(96,96);
		var target=runtime.createRenderTexture(128,128,true,false,1);
		var texture=Texture.fromColor(8,8,0xEE6633), image=new Image3D(texture,40,40);
		var source=new Sprite(), inner=new View3D(20,20), innerImage=new Image3D(texture,20,20);
		var reference:BitmapData=null;
		root.addChild(new Quad(128,128,0x152030));
		root.addChild(clipped); clipped.x=16; clipped.y=16; clipped.addChild(view);
		image.x=-14; image.z=100; view.add3DChild(image);
		source.addChild(new Quad(20,20,0x33BB77)); source.addChild(inner);
		innerImage.z=100; inner.add3DChild(innerImage);
		var surface=new Surface(source,20,20); surface.x=20; surface.z=100; surface.continuous=true; view.add3DChild(surface);
		var sentinel=new Quad(8,8,0x55CCAA); sentinel.x=4; sentinel.y=4; root.addChild(sentinel);
		runtime.stage.addChild(root);
		function draw(managed:Bool):BitmapData {
			view.managedRenderState=inner.managedRenderState=managed;
			view.invalidateScene(); inner.invalidateScene();
			runtime.renderToTexture(target,root,new Matrix(),1,true,0,0);
			check(GL.getError()==GL.NO_ERROR,"Draw GL error");
			check(context.managedDrawDepth==0 && GPUViewGLState.depth==0,"No leaked state scope");
			return context.captureRenderTarget(target.renderTarget);
		}
		function compare(label:String):Void {
			reference=draw(false);
			for (repeat in 0...2) {
				var actual=draw(true);
				for(y in 0...128)for(x in 0...128)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),label+" pixels");
				check(actual.getPixel32(6,6)==0xFF55CCAA,label+" 2D sentinel: "+StringTools.hex(actual.getPixel32(6,6),8)
					+" reference: "+StringTools.hex(reference.getPixel32(6,6),8));
				check(actual.getPixel32(126,126)==0xFF152030,label+" enclosing target");
				actual.dispose();
			}
			reference.dispose(); reference=null; cases.push(label);
		}
		try {
			checks += ManagedRenderStateSmoke.run();
			var managed=runtime.getGLManagedDrawContext();
			check(managed==runtime.getGLManagedDrawContext(),"Stable adapter identity");
			var rejected=false; try managed.beginManagedDraw() catch(_:gx.errors.StateError)rejected=true;
			check(rejected && context.managedDrawDepth==0,"No target, no managed scope");
			rejected=false; try managed.endManagedDraw() catch(_:gx.errors.StateError)rejected=true;
			check(rejected,"Unbalanced end is rejected");
			// Switching away must submit queued parent geometry before resetting batches.
			var nestedTarget=runtime.createRenderTexture(16,16,true,false,1), fill=new Quad(128,128,0x33BB77);
			runtime.beginRenderTextureBundle(target,true,0x152030,1);
			runtime.drawToRenderTextureBundle(target,fill);
			runtime.beginRenderTextureBundle(nestedTarget,true,0xEE6633,1);
			runtime.endRenderTextureBundle(nestedTarget);runtime.endRenderTextureBundle(target);
			var bundled=context.captureRenderTarget(target.renderTarget);
			check(bundled.getPixel32(64,64)==0xFF33BB77,"Nested bundle preserves queued parent geometry");
			bundled.dispose(); nestedTarget.dispose(); fill.dispose();
			view.remove3DChild(surface); compare("Plain built-in view"); view.add3DChild(surface);
			inner.removeFromParent(); compare("Ordinary 2D surface"); source.addChild(inner);
			for(mode in [AntialiasMode.OFF,AntialiasMode.MSAA(2),AntialiasMode.MSAA(4),AntialiasMode.MSAA(8),AntialiasMode.MSAA(16)]) {
				view.antialiasMode=mode;
				for(cpu in [false,true]) {
					image.billboardMode=cpu ? BillboardMode.FULL : BillboardMode.NONE;
					compare('Nested surfaces ${mode}, CPU=$cpu');
				}
			}
			view.antialiasMode=AntialiasMode.OFF;
			clipped.clipRect=new Rectangle(8,8,64,64); compare("Inherited scissor"); clipped.clipRect=null;
			var mask=new Quad(48,64,0xFFFFFF); mask.x=16; mask.y=16; root.addChild(mask); clipped.mask=mask;
			compare("Inherited stencil mask"); clipped.mask=null; mask.removeFromParent(true);
			view.renderViewMode=RenderViewMode.DIRECT; compare("Requested direct texture fallback");
			view.renderViewMode=RenderViewMode.OFFSCREEN;
			// Nested queried callbacks must not overwrite the outer snapshot.
			var saved=GPUViewGLState.capture();
			GL.viewport(7,9,40,42); var outer=GPUViewGLState.capture();
			GL.viewport(13,15,20,22); var nested=GPUViewGLState.capture();
			check(outer!=nested,"Nested external callbacks use distinct snapshots");
			GL.viewport(1,2,3,4); GPUViewGLState.restore(nested);
			var vp:lime.utils.Int32Array=cast GL.getParameter(GL.VIEWPORT);
			check(vp[0]==13 && vp[1]==15 && vp[2]==20 && vp[3]==22,"Inner external snapshot restores its caller");
			GPUViewGLState.restore(outer); vp=cast GL.getParameter(GL.VIEWPORT);
			check(vp[0]==7 && vp[1]==9 && vp[2]==40 && vp[3]==42,"Outer external snapshot survives nesting");
			GPUViewGLState.restore(saved); runtime.invalidateRenderStateCache();
			// A failed callback must unwind managed state and leave the next 2D/3D draw intact.
			var bad=new RenderView(16,16,function(_) {GL.enable(GL.DEPTH_TEST);GL.depthMask(false);throw "Expected managed callback failure";});
			bad.managedRenderState=true; root.addChild(bad);
			for(mode in [RenderViewMode.OFFSCREEN,RenderViewMode.DIRECT]) {
				bad.renderViewMode=mode; bad.invalidate(); rejected=false;
				try runtime.renderToTexture(target,root) catch(_:Dynamic)rejected=true;
				check(rejected && context.managedDrawDepth==0 && GPUViewGLState.depth==0,"Failed callback restores scopes");
				check(!GL.isEnabled(GL.DEPTH_TEST),"Failed callback restores 2D depth state");
			}
			bad.removeFromParent(true); compare("Recovery after failure");
			var allocated=context.managedDrawStates.length;
			var warm=draw(true); warm.dispose();
			check(context.managedDrawStates.length==allocated,"Warm state scopes reuse storage");
			for(state in context.managedDrawStates)check(state.framebuffer==null && state.target==null,"Released scope drops target references");
			// Explicit texture captures cannot exercise direct presentation. Use a real main frame.
			var children=runtime.stage.getChildren(),visibility=[for(child in children)child.visible],savedAA=runtime.antialiasMode;
			// Hide host roots without unmounting their applications or replacing engine owners.
			for(child in children)if(child!=root)child.visible=false;
			try {
				runtime.antialiasMode=AntialiasMode.OFF;
				view.renderViewMode=RenderViewMode.DIRECT; view.continuous=true; view.invalidateScene();
				runtime.render(null,true,false);
				check(view.gpuContext.renderViewMode==RenderViewMode.DIRECT,"Main frame uses actual managed direct rendering");
				check(context.managedDrawDepth==0 && context.frameStateStack.length==0,"Direct target scopes balance");
				check(GL.getError()==GL.NO_ERROR,"Direct rendering GL error");
				bad=new RenderView(16,16,function(_) {GL.enable(GL.DEPTH_TEST);throw "Expected direct failure";});
				bad.managedRenderState=true; bad.renderViewMode=RenderViewMode.DIRECT; root.addChild(bad);
				rejected=false; try runtime.render(null,true,false) catch(_:Dynamic)rejected=true;
				check(rejected && bad.gpuContext.renderViewMode==RenderViewMode.DIRECT,"Actual direct failure exercised");
				check(context.managedDrawDepth==0,"Direct failure unwinds managed state");
				bad.removeFromParent(true); runtime.render(null,true,false);
				check(GL.getError()==GL.NO_ERROR,"Direct recovery GL error"); cases.push("Main-frame direct rendering and failure recovery");
			} catch(error:Dynamic)errors.push(Std.string(error));
			runtime.antialiasMode=savedAA;for(i in 0...children.length)children[i].visible=visibility[i];
		} catch(error:Dynamic)errors.push(Std.string(error));
		if(reference!=null)reference.dispose(); root.removeFromParent(true); source.dispose(); texture.dispose(); target.dispose();
		if(runtime.painter.textureUsageObserver==null)runtime.painter.textureUsageObserver=observer;
		check(gxe.assets._internal.ResidencyCoordinator.runtimes.get(runtime)==owner,"Managed-state validation preserves the live engine registration");
		check(runtime.painter.textureUsageObserver==observer && runtime.workObserver==workObserver,"Managed-state validation restores caller observer hooks");
		if(owner!=null)check(!owner.closed && owner.owners>0,"Managed-state validation does not close the host engine owner");
		var restored=runtime.stage.getChildren();check(restored.length==hostChildren.length,"Host roots remain mounted");
		for(i in 0...hostChildren.length)check(restored[i]==hostChildren[i],"Host stage order is preserved");
		runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
