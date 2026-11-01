package gxe.assets._internal;

import gx.runtime.GraphaxeRuntime;
import haxe.ds.StringMap;

/** Shared ticket lifecycle for typed backend capabilities. No second scheduler. */
@:dox(hide)
@:access(gx.runtime.GraphaxeRuntime)
class ShaderWarmupRequest<T, C> implements IShaderWarmupRequest
{
	public var backgroundScheduled(default, null):Bool = false;
	public var ready(get, never):Bool;
	public var available(get, never):Bool;
	public var unsupported(get, never):Array<T>;
	public var variantCount(get, never):Int;
	public var lastError(default, null):String;
	private var provider:Void->C;
	private var owner:GraphaxeRuntime;
	private var variants:Array<T> = [];
	private var keys = new StringMap<Bool>();
	private var limit:Int;
	private var disposed = false;
	private var keyOf:T->String;
	private var contextAvailable:C->Bool;
	private var supports:C->T->Bool;
	private var isReady:C->T->Bool;
	private var prepareVariant:C->T->Bool;

	private function new(provider:Void->C, owner:GraphaxeRuntime, limit:Int, keyOf:T->String,
		contextAvailable:C->Bool, supports:C->T->Bool, isReady:C->T->Bool, prepareVariant:C->T->Bool)
	{
		this.provider = provider; this.owner = owner; this.limit = limit; this.keyOf = keyOf;
		this.contextAvailable = contextAvailable; this.supports = supports;
		this.isReady = isReady; this.prepareVariant = prepareVariant;
	}
	private function addVariant(variant:T):Bool
	{
		if (disposed) throw new gx.errors.StateError("Cannot add to a disposed shader request.");
		if (variant == null) throw new gx.errors.ArgumentError("Shader requests cannot contain null variants.");
		var key = keyOf(variant);
		if (keys.exists(key)) return true;
		if (variants.length >= limit) return false;
		keys.set(key, true); variants.push(variant); return true;
	}
	private function containsKey(key:String):Bool return keys.exists(key);
	private function get_variantCount():Int return variants.length;
	private function ownerAvailable():Bool return !disposed && (owner == null || (!owner.disposed && !owner.faulted && !owner.contextLost));
	private function get_available():Bool
	{
		if (!ownerAvailable()) return false;
		var context = provider(); return context != null && contextAvailable(context);
	}
	private function get_ready():Bool
	{
		if (!ownerAvailable()) return false;
		if (variants.length == 0) return true;
		var context = provider(); if (context == null) return false;
		for (variant in variants) if (!isReady(context, variant)) return false;
		return true;
	}
	private function get_unsupported():Array<T>
	{
		var result:Array<T> = []; if (!ownerAvailable()) return result;
		var context = provider();
		if (context != null && contextAvailable(context))
			for (variant in variants) if (!supports(context, variant)) result.push(variant);
		return result;
	}
	@:dox(hide)
	public function setBackgroundScheduled(value:Bool):Void backgroundScheduled = !disposed && value;
	@:dox(hide)
	public function canWarmShaders(runtime:GraphaxeRuntime):Bool return ownerAvailable() && runtime == owner && provider() != null;
	@:dox(hide)
	public function hasColdShaders(runtime:GraphaxeRuntime):Bool
	{
		if (!canWarmShaders(runtime)) return false;
		var context = provider();
		for (variant in variants) if (supports(context, variant) && !isReady(context, variant)) return true;
		return false;
	}
	@:dox(hide)
	public function warmShader(runtime:GraphaxeRuntime):Void { prepare(1); }
	/** Explicit loading path. Bypasses pacing, not capability or render-scope safety.
	 * Returns cold requests prepared, skipping peers made ready by a shared program.
	 */
	public function prepare(maxPrograms:Int = 1):Int
	{
		if (!ownerAvailable()) throw new gx.errors.StateError("Cannot prepare an unavailable shader request.");
		if (maxPrograms < 1) throw new gx.errors.ArgumentError("Shader preparation needs a positive program limit.");
		if (owner != null)
		{
			if (owner.isRenderScopeActive() || (GraphaxeRuntime.current != null && GraphaxeRuntime.current.isRenderScopeActive()))
				throw new gx.errors.StateError("Prepare shaders outside all rendering scopes.");
			if (owner.window != null) owner.window.activate();
		}
		lastError = null;
		var context = provider(); if (context == null) return 0;
		var prepared = 0, start = gx.utils.TimeTools.nowSeconds();
		try
		{
			for (variant in variants)
			{
				if (prepared >= maxPrograms) break;
				if (!isReady(context, variant) && prepareVariant(context, variant)) prepared++;
			}
		}
		catch (error:Dynamic)
		{
			lastError = Std.string(error);
			ResidencyCoordinator.recordShaderCompilation(owner, (gx.utils.TimeTools.nowSeconds() - start) * 1000);
			throw error;
		}
		if (prepared > 0) ResidencyCoordinator.recordShaderCompilation(owner, (gx.utils.TimeTools.nowSeconds() - start) * 1000);
		return prepared;
	}
	public function dispose():Void
	{
		if (disposed) return;
		ResidencyCoordinator.forgetShaders(owner, this);
		disposed = true; variants.resize(0); keys = new StringMap(); owner = null; provider = null;
		keyOf = null; contextAvailable = null; supports = null; isReady = null; prepareVariant = null;
		backgroundScheduled = false;
	}
}
