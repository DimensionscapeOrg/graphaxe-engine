package;

import gx.display.BitmapData;
import gx.display.BlendMode;
import gx.display.Image;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.BatchProcessor;
import gx.rendering.BatchTextureInfo;
import gx.rendering.SDFMaterial;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Viewport;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureOptions;
import gx.textures.TexturePlacement;
import gx.textures.TextureSmoothing;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;

/** Packed shadow pixels against the legacy shader, with non-empty source edges,
 * unpadded poisoned neighbors, unequal dimensions/scales and immutable packets. */
@:access(gx.runtime.GraphaxeRuntime)
class SourceSamplingGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var checks = 0, errors:Array<String> = [], submissions:Array<Dynamic> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 15) errors.push(label); }
		for (transport in ["single","multi","array"])
		for (smoothing in [TextureSmoothing.NONE,TextureSmoothing.BILINEAR])
		for (offset in [0,1,2]) {
			var context = runtime.context, processor = new BatchProcessor(), target = runtime.createRenderTexture(128,64,true,false,1);
			var viewport = new Viewport(); viewport.width = 128; viewport.height = 64; viewport.pixelRatio = 1;
			var sources:Array<Texture> = [], pages:Array<Texture> = [], placements:Array<TexturePlacement> = [];
			var family = new TextureArrayFamily("sampling-oracle");
			var pagePixels = [haxe.io.Bytes.alloc(32*32*4),haxe.io.Bytes.alloc(32*32*4)];
			// Neighbors deliberately disagree with every source edge; there are no gutters.
			for (pixels in pagePixels) for (p in 0...32*32) {
				pixels.set(p*4,255); pixels.set(p*4+1,255); pixels.set(p*4+2,255); pixels.set(p*4+3,255);
			}
			var regions = [new Rectangle(1,2,9,13),new Rectangle(12,2,11,7)];
			for (i in 0...2) {
				var region = regions[i], width = Std.int(region.width), height = Std.int(region.height);
				var pixels = haxe.io.Bytes.alloc(width*height*4), packed = pagePixels[transport == "single" ? 0 : i];
				for (y in 0...height) for (x in 0...width) {
					var value = 55 + ((x*17+y*11+i*23)%140);
					for (c in 0...4) {
						var channel = c == 3 ? 255 : value;
						pixels.set((y*width+x)*4+c,channel);
						packed.set(((Std.int(region.y)+y)*32+Std.int(region.x)+x)*4+c,channel);
					}
				}
				sources.push(Texture.fromPixels(width,height,pixels,new TextureOptions(i+1,false,false)));
			}
			for (i in 0...(transport == "single" ? 1 : 2)) {
				var page = Texture.fromPixels(32,32,pagePixels[i],new TextureOptions(3,false,false)); pages.push(page);
				if (transport == "array") family.addTexture(page);
			}
			var vertices = new Float32Array(128), indices = new UInt16Array(24), selectors = new Float32Array(16);
			for (q in 0...4) {
				var image = new Image(sources[q%2]);
				for (v in 0...4) {
					for (a in 0...8) vertices[(q*4+v)*8+a] = image.vertexData.rawData[v*8+a];
					var u = vertices[(q*4+v)*8+2], w = vertices[(q*4+v)*8+3];
					vertices[(q*4+v)*8] = 4+(q%2)*64+u*52.3;
					vertices[(q*4+v)*8+1] = 2+Std.int(q/2)*32+w*26.1;
					selectors[q*4+v] = q%2;
				}
				for (i in 0...6) indices[q*6+i] = q*4+image.indexData.rawData[i];
				image.dispose();
			}
			var original = [for (i in 0...vertices.length) vertices[i]], info = BatchTextureInfo.sourceLocal(sources,selectors,16);
			var material = new SDFMaterial(); material.texture = sources[0];
			material.setupDropShadow(.18,offset == 0 ? 0 : offset == 1 ? 6 : -10,offset == 0 ? 0 : offset == 1 ? -5 : 9,0x2266EE,.8);
			material.samplerState.smoothing = smoothing;
			function draw(legacy:Bool):Int {
				context.beginFrame(viewport,new Matrix(),0x102030,1,true,target.renderTarget);
				processor.reset();
				if (legacy) {
					for (q in 0...4) {
						var quadVertices = new Float32Array(32), quadIndices = new UInt16Array(6);
						for (i in 0...32) quadVertices[i] = vertices[q*32+i];
						for (i in 0...6) quadIndices[i] = indices[q*6+i]-q*4;
						context.drawMeshBatch(quadVertices,4,quadIndices,6,BlendMode.NORMAL,BatchTextureInfo.single(sources[q%2]),1,true,material.samplerState,material,1);
					}
				} else {
					processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,info,4,true,context,null,material,1);
					processor.finish(context);
				}
				context.endFrame();
				check(lime.graphics.opengl.GL.getError() == lime.graphics.opengl.GL.NO_ERROR,"Sampling GL error");
				return context.getDrawCallCount();
			}
			function compare(reference:BitmapData,label:String,packed:Bool = false):Void {
				var actual = context.captureRenderTarget(target.renderTarget);
				for (y in 0...64) for (x in 0...128) check(packed ? PixelCheck.near(reference,actual,x,y,1,true) : actual.getPixel32(x,y) == reference.getPixel32(x,y),label+" "+transport+" "+smoothing+" "+offset+PixelCheck.colors(reference,actual,x,y));
				actual.dispose();
			}
			var reference:BitmapData = null;
			try {
				var before = draw(true); reference = context.captureRenderTarget(target.renderTarget);
				draw(false); compare(reference,"Unpacked versus legacy");
				for (i in 0...2) {
					var placement = new TexturePlacement(sources[i].data,pages[transport == "single" ? 0 : i],regions[i]);
					placements.push(placement); sources[i].data.setPlacement(placement);
				}
				var after = draw(false); compare(reference,"Packed versus legacy",true);
				check(after < before,"Mixed shadow batch reduces submissions");
				submissions.push({transport:transport,smoothing:smoothing,offset:offset,before:before,after:after});
				for (i in 0...original.length) check(vertices[i] == original[i],"Shadow packet remains immutable");
				for (placement in placements) placement.retire();
				draw(false); compare(reference,"Retired versus legacy");
			} catch (error:Dynamic) errors.push(Std.string(error));
			for (placement in placements) placement.retire();
			if (reference != null) reference.dispose(); target.dispose();
			for (texture in sources) texture.dispose(); for (texture in pages) texture.dispose(); family.dispose();
			runtime.invalidateRenderStateCache();
		}
		return {success:errors.length == 0,assertions:checks,errors:errors,submissions:submissions};
	}
}
