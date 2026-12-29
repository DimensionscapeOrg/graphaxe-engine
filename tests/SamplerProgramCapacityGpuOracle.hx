package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.BatchShaderVariant;
import gx.rendering.TextureBatchMode;
import gx.rendering._internal.SamplerProgramCapacity;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureOptions;
import gxe.assets.AssetResidency;
import lime.graphics.opengl.GL;

/** Native cache cardinality, changing batch widths, sampler safety and pixel equivalence. */
@:access(gxe.assets.AssetResidency)
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
class SamplerProgramCapacityGpuOracle
{
	public static function run(runtime:GraphaxeRuntime, expectSharedCapacity:Bool = true):Dynamic
	{
		if (runtime.isRenderScopeActive()) throw "Sampler capacity oracle requires a safe boundary";
		var gl:gx._internal.lime.rendering.GLRenderContext = cast runtime.context;
		gl.invalidate(); gl.getMaxBatchTextureSlots();
		var savedSlots = gl.maxBatchTextureSlots, checks = 0, errors:Array<String> = [];
		function check(ok:Bool, message:String):Void { checks++; if (!ok && errors.length < 16) errors.push(message); }
		var facade = new AssetResidency(); facade.attach(runtime);
		var ticket:gxe.assets.BatchShaderWarmup = null;
		var target = runtime.createRenderTexture(144, 24, true, false, 1);
		var sources:Array<Texture> = [], families:Array<TextureArrayFamily> = [], timings:Array<Dynamic> = [];
		var before = gl.batchShaderCompilations, totalPrograms = 0;
		try
		{
			check(savedSlots >= 8 && gl.supportsTextureArrays(), "Native fixture supports eight slots and arrays");
			gl.maxBatchTextureSlots = 8;
			var variants:Array<BatchShaderVariant> = [];
			for (mode in [TextureBatchMode.MULTI_SAMPLER, TextureBatchMode.MULTI_ARRAY_SAMPLER])
				for (count in 2...9) variants.push(new BatchShaderVariant(mode, count));
			ticket = facade.requestBatchShaders(variants);
			var uploads = gl.getTextureUploadCount();
			check(gl.prepareBatchShader(new BatchShaderVariant(MULTI_SAMPLER, 3)), "Three-texture request prepares normally");
			check(gl.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 4)) == expectSharedCapacity,
				"Readiness agrees with the backend's compatible program cache");
			for (variant in variants)
			{
				var start = gx.utils.TimeTools.nowSeconds(), programs = gl.batchShaderCompilations;
				gl.prepareBatchShader(variant);
				timings.push({mode:Std.string(variant.mode), count:variant.samplers,
					programs:gl.batchShaderCompilations - programs, milliseconds:(gx.utils.TimeTools.nowSeconds() - start) * 1000});
			}
			totalPrograms = gl.batchShaderCompilations - before;
			check(totalPrograms == (expectSharedCapacity ? 6 : 14), "Eight-slot standard transports use the expected bounded program count");
			check(ticket.ready && ticket.prepare(1) == 0, "GXE tickets reuse all compatible ready programs");
			check(!gl.supportsBatchShader(new BatchShaderVariant(MULTI_SAMPLER, 9)), "Profile limits still reject unsupported requests");
			check(gl.getTextureUploadCount() == uploads, "Preparation uploads no source textures");

			for (arrayMode in [false, true])
			{
				var textures:Array<Texture> = [];
				for (i in 0...8)
				{
					var texture = Texture.fromColor(12, 12, 0x245381 + i * 0x10203, .65,
						new TextureOptions(1, false, i % 2 == 0));
					texture.data.automaticBatching = false; sources.push(texture);
					if (arrayMode)
					{
						var family = new TextureArrayFamily("sampler-capacity-" + i);
						family.addTexture(texture); families.push(family);
						var second = Texture.fromColor(12, 12, 0x718235 + i * 0x10203, .65,
							new TextureOptions(1, false, i % 2 == 0));
						second.data.automaticBatching = false; sources.push(second); family.addTexture(second);
						texture = second;
					}
					textures.push(texture);
				}
				// Exercise a smaller batch after larger programs have populated their uniforms.
				for (count in [4, 3, 8, 5, 7, 2, 3])
				{
					var root = new Sprite();
					for (i in 0...count) { var image = new Image(textures[i]); image.x = i * 16; root.addChild(image); }
					var programs = gl.batchShaderCompilations;
					runtime.renderToTexture(target, root, new Matrix(), 1, true, 0x112233, 1);
					check(gl.batchShaderCompilations == programs, "Changing batch width does not link prepared programs");
					var capacity = expectSharedCapacity ? SamplerProgramCapacity.resolve(count, 8) : count;
					var handle = arrayMode ? gl.multiArraySamplerPrograms.get(capacity) : gl.multiSamplerPrograms.get(capacity);
					check(handle != null, "Rendering uses the expected standard capacity cache");
					if (handle != null) for (i in count...handle.samplerLocations.length)
						check(#if js GL.getUniform #else GL.getUniformi #end (handle.program, handle.samplerLocations[i]) == 0, "Unused sampler uniforms alias valid unit zero");
					if (expectSharedCapacity && count == 3 && handle != null)
					{
						// Simulate a caller changing a context-owned uniform through GL,
						// then honoring the external-writer invalidation contract.
						GL.useProgram(handle.program);
						GL.uniform1i(handle.samplerLocations[3], 7);
						gl.invalidateRenderStateCache();
						runtime.renderToTexture(target, root, new Matrix(), 1, true, 0x112233, 1);
						check(#if js GL.getUniform #else GL.getUniformi #end (handle.program, handle.samplerLocations[3]) == 0,
							"External state invalidation restores unused sampler aliases too");
					}
					var actual = gl.captureRenderTarget(target.renderTarget);
					gl.maxBatchTextureSlots = 1;
					runtime.renderToTexture(target, root, new Matrix(), 1, true, 0x112233, 1);
					gl.maxBatchTextureSlots = 8;
					var reference = gl.captureRenderTarget(target.renderTarget);
					for (y in 0...24) for (x in 0...144)
						check(actual.getPixel32(x, y) == reference.getPixel32(x, y), "Capacity reuse preserves single-draw reference pixels and alpha");
					actual.dispose(); reference.dispose(); root.dispose();
				}
			}
			gl.maxBatchTextureSlots = 6;
			var odd = new BatchShaderVariant(MULTI_SAMPLER, 5);
			check(gl.prepareBatchShader(odd) && gl.isBatchShaderReady(odd), "Non-power-of-two profile supports its terminal capacity");
			if (expectSharedCapacity)
				check(gl.multiSamplerPrograms.get(6) != null && gl.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 6)),
					"Terminal bucket is capped at six, not eight");
			check(!gl.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 7)), "Old wider cached programs do not override a reduced profile limit");
			check(GL.getError() == GL.NO_ERROR, "Capacity reuse leaves no GL error");
			gl.invalidate(); gl.getMaxBatchTextureSlots(); gl.maxBatchTextureSlots = 8;
			check(!ticket.ready && !gl.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 3)), "Context invalidation clears compatible readiness");
			check(ticket.prepare(1) == 1 && !ticket.ready, "Recovery remains paced to one actual program per preparation");
			ticket.prepare(20); check(ticket.ready, "Existing GXE ticket recovers after context loss");
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		if (ticket != null) ticket.dispose(); facade.detach();
		for (texture in sources) texture.dispose(); for (family in families) family.dispose(); target.dispose();
		gl.maxBatchTextureSlots = savedSlots; runtime.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, programs:totalPrograms,
			sharedCapacity:expectSharedCapacity, timings:timings};
	}
}
