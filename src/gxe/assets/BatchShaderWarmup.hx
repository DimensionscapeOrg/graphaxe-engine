package gxe.assets;

import gx.rendering.BatchShaderVariant;
import gx.rendering.IBatchShaderPreparationContext;
import gx.runtime.GraphaxeRuntime;

/** Non-owning standard 2D readiness ticket. Request before scene reveal; use
 * prepare() at a controlled loading boundary when compile/link cannot fit pacing.
 * Disposal cancels scheduling, never deletes context-owned programs.
 */
class BatchShaderWarmup extends gxe.assets._internal.ShaderWarmupRequest<BatchShaderVariant, IBatchShaderPreparationContext>
{
	@:allow(gxe.assets.AssetResidency)
	@:allow(gxe.assets._internal.ResidencyCoordinator)
	private function new(provider:Void->IBatchShaderPreparationContext, owner:GraphaxeRuntime, limit:Int)
	{
		super(provider, owner, limit, function(v) return Std.string(v.key),
			function(c) return c.isBatchShaderPreparationAvailable(),
			function(c, v) return c.supportsBatchShader(v), function(c, v) return c.isBatchShaderReady(v),
			function(c, v) return c.prepareBatchShader(v));
	}
	@:allow(gxe.assets.AssetResidency)
	@:allow(gxe.assets._internal.ResidencyCoordinator)
	private function add(variant:BatchShaderVariant):Bool return addVariant(variant);
	@:allow(gxe.assets._internal.ResidencyCoordinator)
	private function contains(key:Int):Bool return containsKey(Std.string(key));
}
