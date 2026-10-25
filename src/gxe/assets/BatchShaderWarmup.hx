package gxe.assets;

import gx.rendering.BatchShaderVariant;
import gx.rendering.IBatchShaderPreparationContext;
import gx.runtime.GraphaxeRuntime;
import haxe.ds.IntMap;

/** Non-owning readiness ticket for standard 2D shader requirements. No textures or draw work.
 * Backends can share compatible program capacities across requested sampler counts.
 * Request before revealing a scene; use prepare() at a controlled loading boundary
 * when driver compile time cannot fit the background budget. Dispose cancels the job,
 * never deletes context-owned programs. Unsupported variants keep ready=false.
 */
@:access(gx.runtime.GraphaxeRuntime)
class BatchShaderWarmup implements gxe.assets._internal.IShaderWarmupTask {
	@:allow(gxe.assets._internal.ResidencyCoordinator)
	public var backgroundScheduled(default,null):Bool=false;
	public var ready(get,never):Bool;
	public var available(get,never):Bool;
	public var unsupported(get,never):Array<BatchShaderVariant>;
	public var variantCount(get,never):Int;
	public var lastError(default,null):String;
	private var provider:Void->IBatchShaderPreparationContext;
	private var owner:GraphaxeRuntime;
	private var variants:Array<BatchShaderVariant>=[];
	private var keys=new IntMap<Bool>();
	private var limit:Int;
	private var disposed=false;
	@:allow(gxe.assets.AssetResidency)
	@:allow(gxe.assets._internal.ResidencyCoordinator)
	private function new(provider:Void->IBatchShaderPreparationContext,owner:GraphaxeRuntime,limit:Int) {
		this.provider=provider;this.owner=owner;this.limit=limit;
	}
	@:allow(gxe.assets.AssetResidency)
	@:allow(gxe.assets._internal.ResidencyCoordinator)
	private function add(variant:BatchShaderVariant):Bool {
		if(variant==null)throw new gx.errors.ArgumentError("Shader requests cannot contain null variants.");
		if(keys.exists(variant.key))return true;
		if(variants.length>=limit)return false;
		keys.set(variant.key,true);variants.push(variant);return true;
	}
	@:allow(gxe.assets._internal.ResidencyCoordinator)
	private function contains(key:Int):Bool return keys.exists(key);
	private function get_variantCount():Int return variants.length;
	private function get_available():Bool {
		if(disposed || (owner!=null && (owner.disposed || owner.faulted)))return false;
		var context=provider();return context!=null && context.isBatchShaderPreparationAvailable();
	}
	private function get_ready():Bool {
		if(disposed || (owner!=null && (owner.disposed || owner.faulted)))return false;
		if(variants.length==0)return true;
		var context=provider();if(context==null)return false;
		for(variant in variants)if(!context.isBatchShaderReady(variant))return false;
		return true;
	}
	private function get_unsupported():Array<BatchShaderVariant> {
		var result:Array<BatchShaderVariant>=[];if(disposed)return result;
		var context=provider();
		if(context!=null && context.isBatchShaderPreparationAvailable())
			for(variant in variants)if(!context.supportsBatchShader(variant))result.push(variant);
		return result;
	}
	@:dox(hide)
	public function canWarmShaders(runtime:GraphaxeRuntime):Bool return !disposed && runtime==owner && (owner==null || !owner.disposed) && provider()!=null;
	@:dox(hide)
	public function hasColdShaders(runtime:GraphaxeRuntime):Bool {
		if(!canWarmShaders(runtime))return false;
		var context=provider();
		for(variant in variants)if(context.supportsBatchShader(variant) && !context.isBatchShaderReady(variant))return true;
		return false;
	}
	@:dox(hide)
	public function warmShader(runtime:GraphaxeRuntime):Void {prepare(1);}
	/** Explicit loading path: bypasses pacing, not capability or render-scope safety.
	 * Returns the number of previously cold requests prepared; compatible requests
	 * already made ready by that work are skipped. Not driver work remaining.
	 */
	public function prepare(maxPrograms:Int=1):Int {
		if(disposed)throw new gx.errors.StateError("Cannot prepare a disposed shader request.");
		if(maxPrograms<1)throw new gx.errors.ArgumentError("Shader preparation needs a positive program limit.");
		if(owner!=null) {
			if(owner.disposed || owner.faulted)throw new gx.errors.StateError("Cannot prepare shaders for an unavailable runtime.");
			if(owner.isRenderScopeActive() || (GraphaxeRuntime.current!=null && GraphaxeRuntime.current.isRenderScopeActive()))
				throw new gx.errors.StateError("Prepare shaders outside all rendering scopes.");
			if(owner.window!=null)owner.window.activate();
		}
		lastError=null;
		var context=provider();if(context==null)return 0;
		var prepared=0,start=gx.utils.TimeTools.nowSeconds();
		try {
			for(variant in variants) {
				if(prepared>=maxPrograms)break;
				if(!context.isBatchShaderReady(variant) && context.prepareBatchShader(variant))prepared++;
			}
		} catch(error:Dynamic) {
			lastError=Std.string(error);
			gxe.assets._internal.ResidencyCoordinator.recordShaderCompilation(owner,(gx.utils.TimeTools.nowSeconds()-start)*1000);throw error;
		}
		if(prepared>0)gxe.assets._internal.ResidencyCoordinator.recordShaderCompilation(owner,(gx.utils.TimeTools.nowSeconds()-start)*1000);
		return prepared;
	}
	public function dispose():Void {
		if(disposed)return;
		gxe.assets._internal.ResidencyCoordinator.forgetShaders(owner,this);
		disposed=true;variants.resize(0);keys=new IntMap();owner=null;provider=null;
		backgroundScheduled=false;
	}
}
