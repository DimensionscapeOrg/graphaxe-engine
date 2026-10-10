package gxe.assets._internal;

import gxe.assets._internal.ResidencyModelShaders.ModelShaderRequirement;
import gx.runtime.GraphaxeRuntime;
import gxe.rendering.ModelShaderVariant;

/** Non-owning exact 3D dependencies for one texture replacement. */
class ModelShaderWarmup implements IShaderWarmupTask {
	static var variants:Array<ModelShaderVariant>=[new ModelShaderVariant(false,false),new ModelShaderVariant(false,true),
		new ModelShaderVariant(true,false),new ModelShaderVariant(true,true),null,null,new ModelShaderVariant(true,false,true),new ModelShaderVariant(true,true,true)];
	var needs:Array<ModelShaderRequirement>;
	var backend:Dynamic;
	var generation:Int;
	public function new(needs:Array<ModelShaderRequirement>,backend:Dynamic,generation:Int){this.needs=needs;this.backend=backend;this.generation=generation;}
	public function matches(next:Array<ModelShaderRequirement>,backend:Dynamic,generation:Int):Bool {
		if(this.backend!=backend || this.generation!=generation || next.length!=needs.length)return false;
		for(need in next){var found=false;for(old in needs)if(old.renderer==need.renderer && old.mask==need.mask){found=true;break;}if(!found)return false;}return true;
	}
	public function canWarmShaders(runtime:GraphaxeRuntime):Bool {for(need in needs)if(need.renderer.canPrepareModelShaders(runtime))return true;return false;}
	public function hasColdShaders(runtime:GraphaxeRuntime):Bool {
		for(need in needs)if(need.renderer.canPrepareModelShaders(runtime))for(key in 0...8)if(need.mask&(1<<key)!=0)
			if(!need.renderer.isModelShaderReady(runtime,variant(key)))return true;
		return false;
	}
	public function warmShader(runtime:GraphaxeRuntime):Void {
		for(need in needs)if(need.renderer.canPrepareModelShaders(runtime))for(key in 0...8)if(need.mask&(1<<key)!=0) {
			var requested=variant(key);
			if(!need.renderer.isModelShaderReady(runtime,requested)) {
				if(!need.renderer.prepareModelShader(runtime,requested))throw new gx.errors.StateError("Model shader dependency became unavailable.");
				return;
			}
		}
	}
	static function variant(key:Int):ModelShaderVariant return variants[key];
	public function dispose():Void needs.resize(0);
}
