package;

import gx.display.RenderView;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;

class ManagedRenderStateSmoke {
	static function main():Void {
		trace('ManagedRenderStateSmoke: ${run()} checks passed');
	}
	public static function run():Int {
		var checks = 0;
		function check(ok:Bool, message:String):Void { checks++; if (!ok) throw message; }
		var callback:gx.gpu.GPUContext->Void = function(_) {};
		var external = new RenderView(32,32,callback);
		check(!external.__usesManagedRenderState(),"Custom callbacks default to queried capture");
		external.managedRenderState = true;
		check(external.__usesManagedRenderState(),"Cooperating callbacks can explicitly opt in");
		external.renderCallback = callback;
		check(external.__usesManagedRenderState(),"Unchanged callback preserves opt-in");
		external.renderCallback = function(_) {};
		check(!external.__usesManagedRenderState(),"Replacement callback must opt in again");
		external.dispose();
		var view = new View3D();
		check(view.__usesManagedRenderState(),"Default built-in renderer participates");
		view.managedRenderState = false;
		check(!view.__usesManagedRenderState(),"Built-in view can opt out");
		view.managedRenderState = true;
		var custom = new CustomRenderer(); view.renderer = custom;
		check(!view.__usesManagedRenderState(),"Unknown renderer retains capture regardless of ownership");
		view.setRenderer(custom,true);
		check(!view.__usesManagedRenderState(),"Lifecycle ownership does not imply a state contract");
		view.renderer = null;
		check(view.__usesManagedRenderState(),"Restoring the built-in renderer restores eligibility");
		view.renderCallback = callback;
		view.managedRenderState = true;
		check(!view.__usesManagedRenderState(),"View3D replacement callback never inherits the built-in contract");
		view.dispose();
		check(!view.__usesManagedRenderState(),"Disposed views cannot use managed state");
		custom = new CustomRenderer(); view = new View3D(32,32,custom);
		check(!view.__usesManagedRenderState(),"Built-in subclasses do not inherit automatic trust");
		view.dispose(); custom.dispose();
		return checks;
	}
}
private class CustomRenderer extends Basic3DRenderer {
	public function new() super();
}
