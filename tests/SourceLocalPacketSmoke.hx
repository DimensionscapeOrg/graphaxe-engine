package;

import gx.display.Image;
import gx.display.BlendMode;
import gx.rendering.BatchProcessor;
import gx.rendering.BatchTextureInfo;
import gx.rendering.Material;
import gx.rendering.SDFMaterial;
import gx.rendering.TextureBatchMode;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TexturePlacement;
import gx.math.Rectangle;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;

@:access(gx.rendering.BatchProcessor)
class SourceLocalPacketSmoke {
	static var checks = 0;
	static function check(value:Bool, message:String):Void { checks++; if (!value) throw message; }
	static function main():Void {
		var a = Texture.fromColor(8, 8, 0), b = Texture.fromColor(4, 8, 0), page = Texture.fromColor(32, 32, 0);
		var sources = [a, b], vertices = new Float32Array(16 * 8), indices = new UInt16Array(24), selectors = new Float32Array(16);
		for (quad in 0...4) {
			var image = new Image(sources[quad % 2]);
			for (v in 0...4) {
				selectors[quad * 4 + v] = quad % 2;
				for (attribute in 0...8) vertices[(quad * 4 + v) * 8 + attribute] = image.vertexData.rawData[v * 8 + attribute];
			}
			for (i in 0...6) indices[quad * 6 + i] = image.indexData.rawData[i] + quad * 4;
			image.dispose();
		}
		var original = [for (i in 0...vertices.length) vertices[i]], info = BatchTextureInfo.sourceLocal(sources, selectors, 16);
		var processor = new BatchProcessor(), context = new PacketContext();
		var placements = [new TexturePlacement(a.data, page, new Rectangle(4, 8, 8, 8)), new TexturePlacement(b.data, page, new Rectangle(16, 8, 4, 8))];
		for (i in 0...2) sources[i].data.setPlacement(placements[i]);
		for (canonical in [true, false]) {
			processor.addRawBatch(vertices, 16, indices, 24, BlendMode.NORMAL, info, 4, canonical, context);
			check(processor.currentTexture == page && processor.currentBatchMode == TextureBatchMode.SINGLE, "Mixed retained sources collapse to one page");
			check(processor.batchVertexCount == 16 && processor.batchIndexCount == 24, "Topology preserved");
			for (v in 0...16) {
				var placement = placements[Std.int(selectors[v])];
				for (attribute in 0...8) {
					var expected = original[v * 8 + attribute];
					if (attribute == 2) expected = placement.offsetU + expected * placement.scaleU;
					if (attribute == 3) expected = placement.offsetV + expected * placement.scaleV;
					check(processor.batchVertices[v * 8 + attribute] == expected, "Only outgoing source UVs remapped");
					check(vertices[v * 8 + attribute] == original[v * 8 + attribute], "Retained vertices immutable");
				}
			}
			if (!canonical) for (i in 0...24) check(processor.batchIndices[i] == indices[i], "Noncanonical indices preserved");
			processor.reset();
		}
		// An earlier arbitrary mesh forces canonical packet indices onto the real index path.
		processor.addRawBatch(vertices, 4, indices, 6, BlendMode.NORMAL, BatchTextureInfo.single(a), 1, false, context);
		processor.addRawBatch(vertices, 16, indices, 24, BlendMode.NORMAL, info, 4, true, context);
		for (i in 0...24) check(processor.batchIndices[i + 6] == indices[i] + 4, "Canonical packet joins explicit-index batch correctly");
		processor.reset();
		var sdf = new SDFMaterial(); sdf.texture = a;
		for (mode in [SDFMaterial.MODE_BASIC, SDFMaterial.MODE_OUTLINE, SDFMaterial.MODE_GLOW]) {
			sdf.mode = mode; processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,info,4,true,context,null,sdf);
			check(processor.currentTexture == page, "Source-local SDF uses safe region transport"); processor.reset();
		}
		processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,BatchTextureInfo.multiSampler(sources,selectors,16),4,true,context);
		check(processor.batchSamplingData == null,"Ordinary packets allocate no shadow sidecar");
		check(processor.currentTextures[0] == a && processor.currentTextures[1] == b, "Authored selectors are never inferred source-local"); processor.reset();
		sdf.setupDropShadow(.2,2,3,0,1);
		for (canonical in [true,false]) {
			processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,info,4,canonical,context,null,sdf);
			check(processor.currentTexture == page && processor.batchUsesSamplingData,"Source-local shadows carry mixed-page sampling");
			for (v in 0...16) {
				var at = v*6, second = Std.int(v/4)%2 == 1;
				check(processor.batchSamplingData[at] == (second ? 16.5 : 4.5)/32,"Per-source shadow minimum");
				check(processor.batchSamplingData[at+2] == (second ? 19.5 : 11.5)/32,"Per-source shadow maximum");
				check(processor.batchSamplingData[at+4] == 1/32,"Per-source shadow scale survives sidecar growth");
			}
			processor.reset();
		}
		processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,BatchTextureInfo.multiSampler(sources,selectors,16),4,true,context,null,sdf);
		check(!processor.batchUsesSamplingData,"Authored shadow selector contract stays unchanged"); processor.reset();
		processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,info,4,true,context,null,new PacketCustomMaterial(a));
		check(processor.currentTextures[0] == a && processor.currentTextures[1] == b, "Custom shader descriptor remains unchanged"); processor.reset();
		for (bad in [Math.NaN, -1.0, .5, 2.0]) {
			selectors[15] = bad; var rejected = false;
			try processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,info,4,true,context) catch (_:gx.errors.RenderError) rejected = true;
			check(rejected && processor.batchVertexCount == 0, "Invalid selector rejected before publication");
		}
		selectors[15] = 0; var rejected = false;
		try processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,info,4,true,context) catch (_:gx.errors.RenderError) rejected = true;
		check(rejected && processor.batchVertexCount == 0, "Cross-source triangle rejected atomically"); selectors[15] = 1;
		for (placement in placements) placement.retire();
		processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,info,4,true,context);
		check(processor.currentBatchMode == TextureBatchMode.MULTI_SAMPLER && processor.currentTextures.length == 2, "Released placement falls back to original sources"); processor.reset();
		var family = new TextureArrayFamily("packet-family"); family.addTexture(a);
		var replica = Texture.fromColor(8,8,0); family.addTexture(replica);
		placements[1] = new TexturePlacement(b.data, replica, new Rectangle(2,0,4,8)); b.data.setPlacement(placements[1]);
		context.arrays = true;
		processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,info,4,true,context);
		check(processor.currentBatchMode == TextureBatchMode.TEXTURE_ARRAY && processor.currentArrayFamily == family, "Stable sources resolve current array membership");
		for (v in 0...16) check(processor.batchSelectorData[v] == selectors[v], "Current array layer selectors written");
		processor.reset(); placements[1].retire(); family.dispose(); replica.dispose(); a.dispose(); b.dispose(); page.dispose();
		var observation = new PacketObserver(); processor.textureUsageObserver = observation;
		var left = Texture.fromColor(8,8,0), right = Texture.fromColor(10,8,0);
		processor.currentMaterial = new Material(left);
		processor.noteEvidenceTexture(left); processor.noteTexturePressure(right, context); processor.noteEvidenceTexture(right); processor.finishEvidence();
		check(observation.events == 1, "Supported transport reports capacity evidence");
		processor.currentMaterial = sdf; sdf.setupDropShadow(.2,2,2,0,1);
		processor.noteEvidenceTexture(left); processor.noteTexturePressure(right, context); processor.noteEvidenceTexture(right); processor.finishEvidence();
		check(observation.events == 2, "Sampling-aware shadow pressure reports usable evidence");
		context.sampling = false;
		processor.noteEvidenceTexture(left); processor.noteTexturePressure(right, context); processor.noteEvidenceTexture(right); processor.finishEvidence();
		check(observation.events == 2, "Unsupported shadow transport cannot fund region packing");
		processor.textureUsageObserver = null; processor.reset(); left.dispose(); right.dispose();
		trace('SourceLocalPacketSmoke: $checks checks passed');
	}
}
private class PacketContext extends gx._internal.lime.rendering.GLRenderContext {
	public var arrays = false;
	public var sampling = true;
	public function new() { super(); }
	override public function supportsTextureSamplingData():Bool return sampling;
	override public function supportsTextureArrays():Bool return arrays;
	override public function getMaxBatchTextureSlots():Int return 32;
	override public function supportsOpaqueNormalAdditiveBatching():Bool return false;
}
private class PacketCustomMaterial extends Material {
	public function new(texture:Texture) { super(texture); }
}
private class PacketObserver implements gx.rendering.ITextureUsageObserver implements gx.rendering.ITextureBatchPressureObserver {
	public var events = 0;
	public function new() {}
	public function beforeRender(context:gx.rendering.RenderContext):Void {}
	public function observeTexture(texture:Texture):Void {}
	public function replayRetainedFrame():Void {}
	public function getTextureEvidenceLimit():Int return 32;
	public function textureCapacityReached(textures:Array<Texture>, capacity:Int, breaks:Int):Void events++;
}
