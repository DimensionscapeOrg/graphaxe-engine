package gxe.rendering;

/** Optional CPU-only observation, separate from draw-saving evidence. A candidate
 * means the renderer supplies compatible opaque ordering through its model observer.
 */
interface IModelShaderUsageObserver {
	function observeModelShaderTexture(renderer:IModelShaderPreparation,texture:gx.textures.Texture,gpu:Bool,instancingCandidate:Bool):Void;
}
