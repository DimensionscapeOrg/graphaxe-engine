package;

import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import gxe.rendering.IView3DRenderer;
import gxe.rendering.IView3DRendererLifecycle;

class RendererLifecycleSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var view=new View3D(),first:Basic3DRenderer=cast view.renderer;
		view.renderer=first;view.dispose();view.dispose();
		check(first.disposed && view.renderer==null,"Idempotent view disposal releases its default renderer");
		view=new View3D();first=cast view.renderer;var shared=new LifecycleRenderer();
		view.renderer=shared;check(first.disposed,"Replacing the default renderer disposes it");
		var second=new View3D(32,32,shared);view.dispose();second.dispose();
		check(shared.disposals==0,"Shared custom renderers remain caller-owned");
		shared.dispose();check(shared.disposals==1,"Caller controls shared renderer lifetime");
		view=new View3D();var owned=new LifecycleRenderer();view.setRenderer(owned,true);
		view.renderer=owned;view.dispose();view.dispose();
		check(owned.disposals==1,"Explicit ownership survives no-op property assignment and releases once");
		view=new View3D();owned=new LifecycleRenderer();view.setRenderer(owned,true);view.renderer=null;
		check(owned.disposals==1 && Std.isOfType(view.renderer,Basic3DRenderer),"Replacing an owned override releases it and restores a default");
		var rejected=false;try view.setRenderer(new StatelessRenderer(),true)catch(_:gx.errors.ArgumentError)rejected=true;
		check(rejected,"Stateless renderers cannot receive unsupported lifecycle ownership");
		view.dispose();rejected=false;try view.renderer=shared catch(_:gx.errors.StateError)rejected=true;
		check(rejected,"Disposed views cannot retain newly assigned renderers");
		first=new Basic3DRenderer();
		check(!first.modelBatchingCapabilityKnown && !first.modelBatchingAvailable,"Instancing capability remains unknown until a GL context is inspected");
		first.dispose();
		check(!first.modelBatchingCapabilityKnown && !first.modelBatchingAvailable,"Disposal clears the cached instancing capability");
		rejected=false;
		try first.warmup(null)catch(_:gx.errors.StateError)rejected=true;
		check(rejected && first.shaderCompilationCount==0,"Disposed renderers cannot warm up or resurrect resources");
		trace('RendererLifecycleSmoke: $checks checks passed');
	}
}
private class StatelessRenderer implements IView3DRenderer {
	public function new(){}
	public function render(view:View3D,context:gx.gpu.GPUContext):Void {}
}
private class LifecycleRenderer extends StatelessRenderer implements IView3DRendererLifecycle {
	public var disposals=0;
	public function new()super();
	public function dispose():Void disposals++;
}
