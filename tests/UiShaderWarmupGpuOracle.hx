package;

import gx.filters.BlurFilter;
import gx.filters.ColorMatrixFilter;
import gx.filters.CompositeFilter;
import gx.filters.DropShadowFilter;
import gx.filters.FilterChain;
import gx.filters.FilterSettings;
import gx.filters.FragmentFilter;
import gx.filters.FXAAFilter;
import gx.filters.GlowFilter;
import gx.filters.SMAAFilter;
import gx.rendering.UiShaderVariant;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gxe.assets.AssetResidency;
import lime.graphics.opengl.GL;

/** Full built-in filter paths and actual engine-queue checks, outside rendering. */
@:access(gxe.assets.AssetResidency)
@:access(gxe.assets._internal.ResidencyCoordinator)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
class UiShaderWarmupGpuOracle
{
	public static function run(runtime:GraphaxeRuntime):Dynamic
	{
		if (runtime.isRenderScopeActive()) throw "UI shader oracle requires a safe boundary";
		var checks = 0, errors:Array<String> = [], cases:Array<String> = [], facade = new AssetResidency(); facade.attach(runtime);
		var gl:gx._internal.lime.rendering.GLRenderContext = cast runtime.context;
		var source = Texture.fromColor(32, 32, 0x3377BB, .7), second = Texture.fromColor(32, 32, 0xBB7733, .4);
		var scopeTarget = runtime.createRenderTexture(32, 32, true, false, 1);
		source.data.automaticBatching = false; second.data.automaticBatching = false;
		var savedMode = FilterSettings.useMultiPass, tickets:Array<gxe.assets.UiShaderWarmup> = [];
		var filters:Array<FragmentFilter> = [new BlurFilter(), new GlowFilter(), new DropShadowFilter(), new ColorMatrixFilter(), new FXAAFilter(), new SMAAFilter(),
			new FilterChain([new BlurFilter(), new GlowFilter()]), new FilterChain()];
		var composite = new CompositeFilter(2); composite.setTextureAt(1, second); filters.push(composite);
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 16) errors.push(label); }
		function pixels(filter:FragmentFilter):gx.display.BitmapData
		{
			var result = filter.process(gl, runtime, source, 32, 32), target:gx.textures.RenderTexture = Std.downcast(result, gx.textures.RenderTexture);
			var captured = target != null ? gl.captureRenderTarget(target.renderTarget) : source.toBitmapData();
			filter.releaseCacheTexture(); return captured;
		}
		try
		{
			for (multiPass in [false, true])
			{
				FilterSettings.useMultiPass = multiPass;
				for (filter in filters)
				{
					var label = Type.getClassName(Type.getClass(filter)) + "/" + multiPass; cases.push(label);
					var reference = pixels(filter);
					var variants = filter.getShaderVariants(), ticket = facade.requestUiShaders(variants); tickets.push(ticket);
					gl.invalidate(); gl.getMaxBatchTextureSlots();
					check(!ticket.ready, label + ": generation invalidation clears requested readiness");
					var before = gl.shaderProgramCompilations, uploads = gl.getTextureUploadCount(), draws = gl.getDrawCallCount();
					check(ticket.prepare(1) <= 1, label + ": loading work is bounded to one missing program");
					ticket.prepare(20); check(ticket.ready, label + ": exact passes are ready");
					check(gl.getTextureUploadCount() == uploads && gl.getDrawCallCount() == draws, label + ": preparation draws/uploads nothing");
					gl.beginFrame(new gx.runtime.Viewport(0, 0, 32, 32), new gx.math.Matrix(), 0, 1, true, scopeTarget.renderTarget);
					var rejected = false;
					try ticket.prepare() catch (_:gx.errors.StateError) rejected = true;
					gl.endFrame(); check(rejected, label + ": even ready tickets reject preparation inside rendering");
					before = gl.shaderProgramCompilations;
					var actual = pixels(filter), equal = true;
					check(gl.shaderProgramCompilations == before, label + ": prepared first draw links zero programs");
					for (y in 0...32) for (x in 0...32)
					{
						var a = actual.getPixel32(x, y), b = reference.getPixel32(x, y);
						for (shift in [0, 8, 16, 24]) if (Math.abs(((a >>> shift) & 255) - ((b >>> shift) & 255)) > 1) equal = false;
					}
					check(equal, label + ": prepared pixels match lazy controls"); actual.dispose(); reference.dispose();
					check(ticket.prepare(20) == 0, label + ": repeated preparation is idempotent");
					for (variant in variants) check(gl.isUiShaderReady(variant), label + ": each declared pass is independently ready");
					for (program in gl.filterPrograms) check(GL.getProgramParameter(program.program, GL.ATTACHED_SHADERS) == 0, "Linked filter releases compile-source shaders");
					ticket.dispose(); tickets.remove(ticket);
				}
			}
			queuedChecks(runtime, facade, gl, check);
			check(GL.getError() == GL.NO_ERROR, "UI loading, filter drawing and recovery leave no GL error");
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		FilterSettings.useMultiPass = savedMode;
		for (ticket in tickets) ticket.dispose(); for (filter in filters) filter.dispose();
		source.dispose(); second.dispose(); scopeTarget.dispose(); facade.detach(); runtime.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, cases:cases};
	}
	static function queuedChecks(runtime:GraphaxeRuntime, facade:AssetResidency, gl:gx._internal.lime.rendering.GLRenderContext, check:Bool->String->Void):Void
	{
		var owner = gxe.assets._internal.ResidencyCoordinator.runtimes.get(runtime), options = owner.options;
		var savedBudget = options.maintenanceMilliseconds, savedHeadroom = options.frameHeadroomBudget, savedEnabled = options.shaderWarmupEnabled;
		var savedPressure = owner.memoryPressureBytes, savedResume = owner.resumeAfter;
		options.maintenanceMilliseconds = Math.max(200, owner.shaderWarmup.estimatedMilliseconds * 2 + 1);
		options.frameHeadroomBudget = false; options.shaderWarmupEnabled = true;
		var variants = [UiShaderVariant.distanceField(MULTI_SAMPLER, 3, "outline", true, true), UiShaderVariant.distanceField(SINGLE, 1, "glow", true, true)];
		var ticket = facade.requestUiShaders(variants), blocked:gxe.assets.UiShaderWarmup = null;
		function advance():Void owner.advance(gx.utils.TimeTools.nowSeconds(), runtime.supportsTextureArrays(), gl.getMaxTextureSize(), gl, gl, gl);
		try
		{
			gl.invalidate(); gl.getMaxBatchTextureSlots();
			// Ready previously observed standard variants so the shared queue can choose
			// this request without assuming that the running host has no earlier evidence.
			if (owner.observedBatchShaders != null) owner.observedBatchShaders.prepare(options.maxBatchShaderVariants);
			var before = gl.shaderProgramCompilations; advance();
			check(ticket.backgroundScheduled && !ticket.ready && gl.shaderProgramCompilations == before + 1, "Shared maintenance prepares at most one UI variant per pass after recovery");
			options.maintenanceMilliseconds = Math.max(options.maintenanceMilliseconds, owner.shaderWarmup.estimatedMilliseconds * 2 + 1);
			before = gl.shaderProgramCompilations; advance();
			check(ticket.ready && gl.shaderProgramCompilations == before + 1, "Next safe maintenance boundary prepares the remaining UI variant");
			blocked = facade.requestUiShaders([UiShaderVariant.distanceField(SINGLE, 1, "outline", false, true)]);
			owner.memoryPressureBytes = 0; before = gl.shaderProgramCompilations; advance();
			check(!blocked.ready && gl.shaderProgramCompilations == before, "Declared UI work respects managed-memory pressure");
			owner.memoryPressureBytes = null; options.shaderWarmupEnabled = false; advance();
			check(!blocked.ready && !blocked.backgroundScheduled && gl.shaderProgramCompilations == before, "Automatic shader opt-out unschedules UI requests");
			check(blocked.prepare() == 1 && blocked.ready, "Explicit UI loading remains usable with warmup disabled");
			var kept = variants[0]; ticket.dispose();
			check(!ticket.ready && !ticket.backgroundScheduled && !owner.shaderRequests.contains(ticket) && gl.isUiShaderReady(kept), "Ticket disposal cancels registration without deleting context-owned programs");
		}
		catch (error:Dynamic)
		{
			ticket.dispose(); if (blocked != null) blocked.dispose();
			options.maintenanceMilliseconds = savedBudget; options.frameHeadroomBudget = savedHeadroom; options.shaderWarmupEnabled = savedEnabled;
			owner.memoryPressureBytes = savedPressure; owner.resumeAfter = savedResume; throw error;
		}
		ticket.dispose(); if (blocked != null) blocked.dispose();
		options.maintenanceMilliseconds = savedBudget; options.frameHeadroomBudget = savedHeadroom; options.shaderWarmupEnabled = savedEnabled;
		owner.memoryPressureBytes = savedPressure; owner.resumeAfter = savedResume;
	}
}
