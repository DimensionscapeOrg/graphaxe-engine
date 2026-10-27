package gxe.assets;

import gx.rendering.UiShaderVariant;
import gx.rendering.IUiShaderPreparationContext;
import gx.runtime.GraphaxeRuntime;

/** Non-owning SDF/filter readiness ticket. Uses the same bounded maintenance
 * queue, loading path, cancellation and recovery rules as standard batch requests.
 * Descriptions snapshot shader contracts, not live filters, glyphs or textures.
 */
class UiShaderWarmup extends gxe.assets._internal.ShaderWarmupRequest<UiShaderVariant, IUiShaderPreparationContext>
{
	@:allow(gxe.assets.AssetResidency)
	private function new(provider:Void->IUiShaderPreparationContext, owner:GraphaxeRuntime, limit:Int)
	{
		super(provider, owner, limit, function(v) return v.key, function(c) return c.isUiShaderPreparationAvailable(),
			function(c, v) return c.supportsUiShader(v), function(c, v) return c.isUiShaderReady(v),
			function(c, v) return c.prepareUiShader(v));
	}
	@:allow(gxe.assets.AssetResidency)
	private function add(variant:UiShaderVariant):Bool return addVariant(variant);
}
