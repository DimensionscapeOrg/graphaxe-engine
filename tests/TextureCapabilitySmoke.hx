package;

import gx.display.BlendMode;
import gx.display.Image;
import gx.math.Matrix;
import gx.rendering.BatchProcessor;
import gx.rendering.BatchTextureInfo;
import gx.rendering.ITextureBatchCapabilityObserver;
import gx.rendering.Material;
import gx.rendering.Projection3D;
import gx.rendering.RenderContext;
import gx.rendering.SamplerState;
import gx.rendering.SDFMaterial;
import gx.rendering.TextureBatchCapabilities;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCostModel;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;

/** Real batcher pressure through optional rich and legacy observers, without a GPU. */
class TextureCapabilitySmoke {
	static var checks = 0;
	static function check(ok:Bool,label:String):Void { checks++; if(!ok)throw label; }
	static function main():Void {
		var context = new CapabilityContext(), observer = new CapabilityObserver(), processor = new BatchProcessor();
		processor.textureUsageObserver = observer;
		var textures = [for(i in 0...6)Texture.fromColor(8,8,i)], family = new TextureArrayFamily("shared");
		var images:Array<Image> = [], families:Array<TextureArrayFamily> = [];
		for(texture in textures) { family.addTexture(texture); texture.data.allowFamilyPlacement = true; images.push(new Image(texture)); }
		function draw():Void {
			context.draws = 0; observer.rich = observer.legacy = 0;
			for(image in images) processor.addMeshProjected(image,new Matrix(),1,new Projection3D(),context);
			processor.finish(context);
		}
		draw();
		check(context.draws == 3 && observer.rich == 1 && observer.legacy == 0,"Rich callback replaces legacy callback without duplicate events");
		check(observer.profile.textureSlots == 2 && observer.profile.arraySlots == 0 && observer.breaks == 2,"No-array profile describes actual standalone fallback");
		check(observer.profile.standardBatchShaders,"Exact standard Material evidence identifies its shader contract");
		var options = new AssetResidencyOptions(), model = new ResidencyCostModel(options), data = [for(t in textures)t.data];
		for(frame in 1...3) { model.beginFrame(frame,frame*.1); check(model.observe("actual",data,observer.capacity,observer.breaks,observer.profile),"Actual fallback pressure matches cost simulation"); }
		check(model.evaluate(data,4096,5632,false).savedDraws == 2,"Estimated page saving agrees with actual batcher baseline");
		family.dispose(); context.arrays = true; context.slots = 4; context.sampling = false;
		for(i in 0...6) {
			var f = new TextureArrayFamily("individual-"+i); families.push(f); f.addTexture(textures[i]);
			var sdf = new SDFMaterial(); sdf.texture = textures[i]; sdf.setupDropShadow(.2,2,2,0,1); images[i].material = sdf;
		}
		draw();
		check(context.draws == 6 && observer.rich == 1,"Unsupported region shadow still supplies identity evidence to a capable observer");
		check(observer.profile.textureSlots == 4 && observer.profile.arraySlots == 1 && !observer.profile.allowsRegions,"SDF profile distinguishes sampler capacity from region support");
		check(!observer.profile.standardBatchShaders,"SDF evidence cannot request an unrelated standard shader");
		model.clear();
		for(frame in 1...3) { model.beginFrame(frame,frame*.1); model.observe("identity",data,observer.capacity,observer.breaks,observer.profile); }
		check(!model.evaluate(data,4096,5632,false).accepted && model.evaluate(data,1536,1536,true).savedDraws == 5,"Only supported identity representation earns shadow savings");
		context.sampling = true; draw();
		check(observer.profile.allowsRegions,"Supported shadow sampling admits region estimates");
		for(image in images) (cast image.material:SDFMaterial).samplerState.repeat = true;
		draw(); check(!observer.profile.allowsRegions,"Repeating sampler cannot subsidize a page region");
		for(image in images) (cast image.material:SDFMaterial).samplerState.repeat = false;
		images[0].vertexData.rawData[2] = -.1;
		draw(); check(!observer.profile.allowsRegions,"Out-of-source UVs cannot subsidize region remapping");
		images[0].vertexData.rawData[2] = 0;
		var legacy = new LegacyCapabilityObserver(); processor.textureUsageObserver = legacy; context.sampling = false;
		draw(); check(legacy.events == 0,"Legacy observer remains protected from unsupported shadow regions");
		context.sampling = true; draw(); check(legacy.events == 1,"Legacy callback still works for supported transport");
		processor.textureUsageObserver = null; model.clear();
		for(image in images)image.dispose(); for(texture in textures)texture.dispose(); for(f in families)f.dispose();
		trace('TextureCapabilitySmoke: $checks checks passed');
	}
}
private class CapabilityContext extends gx._internal.lime.rendering.GLRenderContext {
	public var slots = 2;
	public var arrays = false;
	public var sampling = true;
	public var draws = 0;
	public function new()super();
	override public function getMaxBatchTextureSlots():Int return slots;
	override public function supportsTextureArrays():Bool return arrays;
	override public function supportsTextureSamplingData():Bool return sampling;
	override public function supportsOpaqueNormalAdditiveBatching():Bool return false;
	override public function drawMeshBatch(vertices:Float32Array,vertexCount:Int,indices:UInt16Array,indexCount:Int,blendMode:BlendMode,info:BatchTextureInfo,
		quadCount:Int,canonical:Bool=false,?sampler:SamplerState,?material:Material,scale:Float=1):Void draws++;
}
private class LegacyCapabilityObserver implements gx.rendering.ITextureUsageObserver implements gx.rendering.ITextureBatchPressureObserver {
	public var events = 0;
	public function new(){}
	public function beforeRender(context:RenderContext):Void {}
	public function observeTexture(texture:Texture):Void {}
	public function replayRetainedFrame():Void {}
	public function getTextureEvidenceLimit():Int return 128;
	public function textureCapacityReached(textures:Array<Texture>,capacity:Int,breaks:Int):Void events++;
}
private class CapabilityObserver extends LegacyCapabilityObserver implements ITextureBatchCapabilityObserver {
	public var profile:TextureBatchCapabilities;
	public var rich = 0;
	public var legacy = 0;
	public var capacity = 0;
	public var breaks = 0;
	public function new()super();
	override public function textureCapacityReached(textures:Array<Texture>,capacity:Int,breaks:Int):Void legacy++;
	public function textureCapacityReachedWithCapabilities(textures:Array<Texture>,capacity:Int,breaks:Int,profile:TextureBatchCapabilities):Void {
		rich++; this.profile = profile; this.capacity = capacity; this.breaks = breaks;
	}
}
