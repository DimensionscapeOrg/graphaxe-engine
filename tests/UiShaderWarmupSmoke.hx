package;

import gx.rendering.UiShaderVariant;
import gxe.assets.UiShaderWarmup;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import gxe.assets._internal.ShaderWarmupQueue;

/** Typed ticket lifecycle and shared scheduling. No native shader compilation. */
@:access(gxe.assets.UiShaderWarmup)
@:access(gxe.assets.BatchShaderWarmup)
@:access(gxe.assets._internal.ResidencyCoordinator)
class UiShaderWarmupSmoke
{
	static var checks = 0;
	static function check(ok:Bool, label:String):Void { checks++; if (!ok) throw label; }
	static function main():Void
	{
		var fixture = new UiPreparationFixture(), current:gx.rendering.IUiShaderPreparationContext = fixture;
		var a = UiShaderVariant.distanceField(MULTI_SAMPLER, 3), b = UiShaderVariant.distanceField(TEXTURE_ARRAY);
		var task = new UiShaderWarmup(function() return current, null, 2);
		check(task.add(a) && task.add(a) && task.variantCount == 1, "Exact UI requirements deduplicate");
		check(task.add(b) && !task.add(UiShaderVariant.distanceField(SINGLE)), "UI descriptions are bounded");
		check(!task.available && !task.ready && task.unsupported.length == 0 && fixture.calls == 0, "Uninitialized queries do not manufacture capabilities");
		check(task.prepare() == 1 && task.available && !task.ready && fixture.calls == 1, "Explicit loading can initialize and prepare one variant");
		check(task.prepare(2) == 1 && task.ready && task.prepare() == 0, "Readiness and repeated preparation use the current cache");
		fixture.invalidate(); check(!task.ready && task.hasColdShaders(null), "Context invalidation preserves descriptions but loses readiness");
		fixture.arrays = false;
		check(task.unsupported.length == 1 && task.prepare(2) == 1 && !task.ready, "Unsupported requirements stay unready while peers prepare");
		fixture.arrays = true; fixture.active = true; var rejected = false;
		try task.prepare() catch (_:gx.errors.StateError) rejected = true;
		check(rejected && task.lastError != null, "Rendering scopes reject preparation"); fixture.active = false;
		fixture.fail = true; rejected = false;
		try task.prepare() catch (_:Dynamic) rejected = true;
		check(rejected && !task.ready && task.lastError == "Fixture compile failure", "Failed preparation exposes error without readiness");
		fixture.fail = false; check(task.prepare() == 1 && task.ready && task.lastError == null, "Explicit retry can recover");
		var replacement = new UiPreparationFixture(); current = replacement;
		check(!task.ready && task.prepare(2) == 2 && task.ready, "Provider replacement cannot reuse the old cache");
		current = null; check(!task.available && !task.ready && !task.canWarmShaders(null) && task.prepare() == 0, "Missing capability remains unavailable");
		current = fixture; task.dispose(); rejected = false;
		try task.prepare() catch (_:gx.errors.StateError) rejected = true;
		check(rejected && !task.ready && task.variantCount == 0 && !task.canWarmShaders(null), "Disposal cancels work and releases descriptions");

		var clock = 0.0, options = new AssetResidencyOptions(), queue = new ShaderWarmupQueue(function() return clock);
		fixture = new UiPreparationFixture(); current = fixture;
		task = new UiShaderWarmup(function() return current, null, 2); task.add(a); task.add(b);
		queue.observe(task, 0, 0, 2, true);
		fixture.onPrepare = function() clock += .002;
		queue.advance(null, 0, .001, options, false); check(fixture.calls == 0, "Declared UI work respects discretionary denial");
		queue.advance(null, 0, .00001, options, true); check(fixture.calls == 0, "Declared UI work respects bootstrap headroom");
		// Real contexts discover capabilities through normal initialization, not queue polling.
		fixture.initialized = true;
		queue.advance(null, 0, .001, options, true); check(fixture.calls == 1, "Only one UI program is prepared per maintenance pass");
		queue.advance(null, 0, clock + .001, options, true); check(fixture.calls == 1 && queue.deferrals > 0, "Measured compiler cost gates further work");
		queue.advance(null, 0, clock + .003, options, true); check(fixture.calls == 2 && task.ready, "A sufficiently large boundary prepares the remaining variant");
		fixture.invalidate(); fixture.fail = true; queue.clear(); queue.observe(task, 0, 0, 2, true);
		queue.advance(null, 0, clock + .003, options, true); queue.advance(null, 0, clock + .003, options, true);
		check(queue.failures == 1 && !task.ready, "Automatic failures are not retried every frame"); task.dispose();

		var owner = new ResidencyCoordinator(options); owner.owners = 1; options.maxShaderWarmupTasks = 1;
		task = new UiShaderWarmup(function() return current, null, 2); task.add(a);
		owner.requestShaderWarmup(task);
		var standard = new gxe.assets.BatchShaderWarmup(function() return fixture, null, 2);
		standard.add(new gx.rendering.BatchShaderVariant(SINGLE)); owner.requestShaderWarmup(standard);
		check(task.backgroundScheduled && !standard.backgroundScheduled && owner.shaderRequests.length == 1, "UI and standard requests share the same registration bound");
		options.shaderWarmupEnabled = false; owner.shaderWarmup.clear(); owner.refreshShaderRequests();
		check(!task.backgroundScheduled && owner.shaderWarmup.length == 0, "Engine opt-out unschedules declared UI work");
		fixture.fail = false; check(task.prepare() == 1 && task.ready, "Explicit loading works with automatic policy disabled");
		options.shaderWarmupEnabled = true; owner.refreshShaderRequests(); check(task.backgroundScheduled, "Policy re-enable uses the existing queue");
		// With no runtime registry, remove directly as a fixture-only lifecycle step.
		owner.shaderWarmup.remove(task); owner.shaderRequests.remove(task); task.dispose(); standard.dispose(); owner.close();
		trace('UiShaderWarmupSmoke: $checks checks passed');
	}
}

private class UiPreparationFixture implements gx.rendering.IUiShaderPreparationContext implements gx.rendering.IBatchShaderPreparationContext
{
	public var batchShaderObserver:gx.rendering.IBatchShaderObserver;
	public var initialized = false;
	public var arrays = true;
	public var active = false;
	public var fail = false;
	public var calls = 0;
	public var onPrepare:Void->Void;
	var generation = 0;
	var ready = new haxe.ds.StringMap<Bool>();
	public function new() {}
	public function getTextureGeneration():Int return generation;
	public function invalidate():Void { generation++; ready = new haxe.ds.StringMap(); }
	public function isUiShaderPreparationAvailable():Bool return initialized;
	public function supportsUiShader(v:UiShaderVariant):Bool return initialized && v.samplers <= 8 && (arrays || v.mode != TEXTURE_ARRAY);
	public function isUiShaderReady(v:UiShaderVariant):Bool return supportsUiShader(v) && ready.exists(v.key);
	public function prepareUiShader(v:UiShaderVariant):Bool
	{
		if (active) throw new gx.errors.StateError("Fixture active scope");
		initialized = true;
		if (!supportsUiShader(v)) return false;
		if (fail) throw "Fixture compile failure";
		if (!ready.exists(v.key)) { calls++; ready.set(v.key, true); if (onPrepare != null) onPrepare(); }
		return true;
	}
	public function isBatchShaderPreparationAvailable():Bool return initialized;
	public function supportsBatchShader(v:gx.rendering.BatchShaderVariant):Bool return initialized;
	public function isBatchShaderReady(v:gx.rendering.BatchShaderVariant):Bool return ready.exists(Std.string(v.key));
	public function prepareBatchShader(v:gx.rendering.BatchShaderVariant):Bool { ready.set(Std.string(v.key), true); calls++; return true; }
}
