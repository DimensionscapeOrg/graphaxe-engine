package;

import gx.display.Image;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.BatchProcessor;
import gx.rendering.BatchTextureInfo;
import gx.display.BlendMode;
import gx.rendering.Material;
import gx.rendering.SamplerState;
import gx.textures.Texture;
import gx.textures.TexturePlacement;
import gx._internal.lime.rendering.GLRenderContext;

/** CPU transport oracle, independent of GPU/capture state. */
@:access(gx.rendering.BatchProcessor)
class TexturePlacementSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void { checks++; if(!ok)throw label; }
	static function main():Void {
		var source=Texture.fromColor(8,8,0),page=Texture.fromColor(32,32,0),region=new Rectangle(4,8,8,8);
		var notifications=0;
		var placement=new TexturePlacement(source.data,page,region,function()notifications++); source.data.setPlacement(placement);
		var image=new Image(source), processor=new BatchProcessor(), context=new PlacementContext(), identity=new Matrix();
		var original=[for(i in 0...32)image.vertexData.rawData[i]];
		function verify(label:String):Void {
			check(processor.currentTexture==page,label+" resolved page");
			for(i in 0...4) {
				check(processor.batchVertices[i*8+2]==.125+original[i*8+2]*.25,label+" U");
				check(processor.batchVertices[i*8+3]==.25+original[i*8+3]*.25,label+" V");
			}
			for(i in 0...32)check(image.vertexData.rawData[i]==original[i],label+" cached geometry unchanged");
		}
		processor.addMesh(image,identity,1,context); verify("Mesh"); processor.reset();
		processor.addMeshProjected(image,identity,1,new gx.rendering.Projection3D(),context); verify("Projected mesh"); processor.reset();
		processor.addTexturedQuad(source,identity,8,8,1,BlendMode.NORMAL,context); verify("Quad"); processor.reset();
		processor.addTexturedQuadProjected(source,identity,new gx.rendering.Projection3D(),8,8,1,BlendMode.NORMAL,context); verify("Projected quad"); processor.reset();
		processor.addRawBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(source),1,true,context);
		verify("Cached raw SINGLE"); processor.reset();
		var repeat=new SamplerState(); repeat.repeat=true;
		processor.addTexturedQuad(source,identity,8,8,1,BlendMode.NORMAL,context,repeat);
		check(processor.currentTexture==source && processor.batchVertices[2]==0,"Repeating sampler retains original backing/UVs"); processor.reset();
		var selectors=new lime.utils.Float32Array(4);
		processor.addRawBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.multiSampler([source],selectors,4),1,true,context);
		check(processor.currentTextures[0]==source && processor.batchVertices[2]==0,"Caller-authored multi-source packet remains source-local"); processor.reset();
		image.vertexData.rawData[2]=-1;
		processor.addMeshProjected(image,identity,1,new gx.rendering.Projection3D(),context);
		check(processor.currentTexture==source && processor.batchVertices[2]==-1,"Out-of-bounds UVs decline placement rather than changing clamping"); processor.reset();
		image.vertexData.rawData[2]=original[2];
		image.material=new CustomMaterial(source);
		processor.addMesh(image,identity,1,context);
		check(processor.currentTexture==source && processor.batchVertices[2]==0,"Custom material semantics unchanged"); processor.reset();
		image.material=new Material(source);
		@:privateAccess source.data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("12345678"));
		check(notifications==1 && !placement.valid,"Mutation invalidates retained submissions before budgeted refresh");
		processor.addMeshProjected(image,identity,1,new gx.rendering.Projection3D(),context);
		check(processor.currentTexture==source && processor.batchVertices[2]==0,"Stale packed copies immediately render the current source"); processor.reset();
		source.data.automaticBatching=false; check(notifications==2,"Permission changes invalidate retained submissions");
		placement.retire(); check(source.data.placement==null && !source.data.disposed,"Borrowed retirement");
		source.data.automaticBatching=true;
		var family=new gx.textures.TextureArrayFamily("producer"), peerFamily=new gx.textures.TextureArrayFamily("reassigned"); family.addTexture(source);
		var rejected=false;
		try new TexturePlacement(source.data,page,region) catch(_:Dynamic)rejected=true;
		check(rejected,"Authored family cannot acquire a placement without producer consent");
		source.data.allowFamilyPlacement=true;
		var replica=new gx.textures.TextureReplica(source.data);
		placement=new TexturePlacement(source.data,replica.texture,new Rectangle(0,0,8,8)); source.data.setPlacement(placement);
		var sdf=new gx.rendering.SDFMaterial();sdf.texture=source;image.material=sdf; processor.addMeshProjected(image,identity,1,new gx.rendering.Projection3D(),context);
		check(processor.currentTexture==replica.texture && processor.batchVertices[2]==0,"Identity SDF placement preserves texel metrics"); processor.reset();
		placement.retire(); placement=new TexturePlacement(source.data,page,region); source.data.setPlacement(placement);
		for(mode in [gx.rendering.SDFMaterial.MODE_BASIC,gx.rendering.SDFMaterial.MODE_OUTLINE,gx.rendering.SDFMaterial.MODE_GLOW]) {
			sdf.mode=mode;
			processor.addMesh(image,identity,1,context);verify("SDF "+mode);processor.reset();
			processor.addMeshProjected(image,identity,1,new gx.rendering.Projection3D(),context);verify("Projected SDF "+mode);processor.reset();
			processor.addRawBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(source),1,true,context,null,sdf);
			verify("Cached SDF "+mode);processor.reset();
		}
		sdf.setupDropShadow(.2,2,3,0x000000,1);
		processor.addMeshProjected(image,identity,1,new gx.rendering.Projection3D(),context);
		check(processor.currentTexture==page && processor.batchUsesSamplingData,"Mixed-page shadows carry source sampling boundaries");processor.reset();
		processor.addMesh(image,identity,1,context);
		for (v in 0...4) {
			var at = v*6;
			check(processor.batchSamplingData[at] == 4.5/32 && processor.batchSamplingData[at+1] == 8.5/32,"Source center minimum bounds");
			check(processor.batchSamplingData[at+2] == 11.5/32 && processor.batchSamplingData[at+3] == 15.5/32,"Source center maximum bounds");
			check(processor.batchSamplingData[at+4] == 1/32 && processor.batchSamplingData[at+5] == 1/32,"Source logical texel scale");
		}
		processor.reset();
		sdf.samplerState.repeat = true;
		processor.addMeshProjected(image,identity,1,new gx.rendering.Projection3D(),context);
		check(processor.currentTexture == source && !processor.batchUsesSamplingData,"Repeating shadows preserve hardware wrap");
		processor.reset(); sdf.samplerState.repeat = false;
		context.sampling = false;
		processor.addMeshProjected(image,identity,1,new gx.rendering.Projection3D(),context);
		check(processor.currentTexture==source && !processor.batchUsesSamplingData,"Unsupported backend keeps original shadow texture");processor.reset();
		context.sampling = true;
		placement.retire();placement=new TexturePlacement(source.data,replica.texture,new Rectangle(0,0,8,8));source.data.setPlacement(placement);
		processor.addMesh(image,identity,1,context);
		check(processor.currentTexture==replica.texture,"Identity shadow alias still preserves texel metrics");processor.reset();
		placement.retire();placement=new TexturePlacement(source.data,page,region);source.data.setPlacement(placement);
		peerFamily.addTexture(source);check(!placement.valid,"External producer reassignment invalidates alias without stealing ownership");placement.retire();
		replica.dispose();check(!source.data.disposed && source.data.arrayFamily==peerFamily,"Replica disposal never disposes producer");family.dispose();peerFamily.dispose();
		image.dispose(); source.dispose(); page.dispose(); trace('TexturePlacementSmoke: $checks checks passed');
	}
}
private class PlacementContext extends GLRenderContext {
	public var sampling = true;
	public function new(){super();}
	override public function supportsTextureSamplingData():Bool return sampling;
	override public function supportsTextureArrays():Bool return false;
	override public function supportsOpaqueNormalAdditiveBatching():Bool return false;
}
private class CustomMaterial extends Material { public function new(texture:Texture){super(texture);} }
