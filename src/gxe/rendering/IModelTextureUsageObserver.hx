package gxe.rendering;

import gx.textures.Texture;

/** Optional engine observation of ordered, geometry-compatible opaque draws.
 * Sequences are borrowed for the callback. This is not GX's 2D sampler-slot model.
 */
interface IModelTextureUsageObserver {
	function getModelEvidenceLimit():Int;
	/** Calling with enabled=false retires evidence for this renderer immediately. */
	function beginModelEvidence(domain:String,enabled:Bool,arrays:Bool,maxInstances:Int):Void;
	function observeModelTextureRun(domain:String,textures:Array<Texture>,draws:Int,arrays:Bool,maxInstances:Int):Void;
}
