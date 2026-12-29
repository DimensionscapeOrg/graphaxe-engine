package;

import gx.display.BitmapData;
import gx.display.Image;
import gx.display.BlendMode;
import gx.rendering.BatchProcessor;
import gx.rendering.BatchTextureInfo;
import gx.rendering.Material;
import gx.rendering.SDFMaterial;
import gx.rendering.SamplerState;
import gx.math.Matrix;
import gx.runtime.Viewport;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;

/** Immutable retained packet through prepared array/tree publication and release. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets._internal.ResidencyCoordinator)
class SourceLocalPacketGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var checks = 0, errors:Array<String> = [], submissions:Array<Dynamic> = [];
		function check(ok:Bool,label:String):Void { checks++; if (!ok && errors.length < 15) errors.push(label); }
		for (arrays in [true,false]) for (canonical in [true,false]) for (linear in [true,false])
		for (mode in ["standard", SDFMaterial.MODE_BASIC, SDFMaterial.MODE_OUTLINE, SDFMaterial.MODE_GLOW, SDFMaterial.MODE_SHADOW]) {
			var context = runtime.context, target = runtime.createRenderTexture(96,64,true,false,1), viewport = new Viewport();
			viewport.width = 96; viewport.height = 64; viewport.pixelRatio = 1;
			var opts = new AssetResidencyOptions(); opts.minimumAgeSeconds = 0; opts.minimumUsedFrames = 1;
			opts.requireBatchBenefitEvidence = false; opts.promotionMode = Immediate; opts.maintenanceMilliseconds = 100;
			var manager = new ResidencyCoordinator(opts), processor = new BatchProcessor(); processor.textureUsageObserver = manager;
			var sources:Array<Texture> = [], families:Array<TextureArrayFamily> = [];
			for (i in 0...2) {
				var width = arrays ? 16 : (i == 0 ? 17 : 10), height = arrays ? 16 : (i == 0 ? 10 : 17);
				var pixels = haxe.io.Bytes.alloc(width * height * 4);
				for (y in 0...height) for (x in 0...width) {
					var value = Std.int(Math.max(0,Math.min(255,128+(3-Math.sqrt(Math.pow(x-(width-1)*.5,2)+Math.pow(y-(height-1)*.5,2)))*30)));
					for (c in 0...3) pixels.set((y*width+x)*4+c,value);
					pixels.set((y*width+x)*4+3,255);
				}
				var texture = Texture.fromPixels(width,height,pixels,new TextureOptions(2,false,false)); sources.push(texture);
				var family = new TextureArrayFamily("retained-source-"+i); family.addTexture(texture); families.push(family);
				texture.data.allowFamilyPlacement = true;
			}
			var vertices = new Float32Array(128), indices = new UInt16Array(24), selectors = new Float32Array(16);
			for (quad in 0...4) {
				var image = new Image(sources[quad%2]);
				for (v in 0...4) {
					selectors[quad*4+v] = quad%2;
					for (a in 0...8) vertices[(quad*4+v)*8+a] = image.vertexData.rawData[v*8+a];
					vertices[(quad*4+v)*8] = vertices[(quad*4+v)*8]*2.3+8+(quad%2)*40+.25;
					vertices[(quad*4+v)*8+1] = vertices[(quad*4+v)*8+1]*2.1+4.5+Std.int(quad/2)*32;
				}
				for (i in 0...6) indices[quad*6+i] = quad*4+image.indexData.rawData[i];
				image.dispose();
			}
			var original = [for (i in 0...vertices.length) vertices[i]], info = BatchTextureInfo.sourceLocal(sources,selectors,16);
			var material:Material = new Material(sources[0]), sdf = new SDFMaterial(); sdf.texture = sources[0];
			switch (mode) {
				case SDFMaterial.MODE_OUTLINE: sdf.setupOutline(.2,0xEE8822,.8);
				case SDFMaterial.MODE_GLOW: sdf.setupGlow(.15,0x2266EE,.7);
				case SDFMaterial.MODE_SHADOW: sdf.setupDropShadow(.15,3,-2,0x2266EE,.7);
				default: sdf.setupBasic();
			}
			if (mode != "standard") material = sdf;
			material.samplerState.smoothing = linear ? gx.textures.TextureSmoothing.BILINEAR : gx.textures.TextureSmoothing.NONE;
			function draw():Int {
				context.beginFrame(viewport,new Matrix(),0x102030,1,true,target.renderTarget);
				processor.reset();
				processor.addRawBatch(vertices,16,indices,24,BlendMode.NORMAL,info,4,canonical,context,null,material,2.2);
				processor.finish(context); context.endFrame();
				check(lime.graphics.opengl.GL.getError() == lime.graphics.opengl.GL.NO_ERROR,"Retained packet GL error");
				return context.getDrawCallCount();
			}
			function compare(reference:BitmapData,label:String,packed:Bool = false):Void {
				var actual = context.captureRenderTarget(target.renderTarget);
				for (y in 0...64) for (x in 0...96) check(packed ? PixelCheck.near(reference,actual,x,y,1,true) : actual.getPixel32(x,y) == reference.getPixel32(x,y),label+" "+mode+" "+arrays+" "+linear+" "+canonical+PixelCheck.colors(reference,actual,x,y));
				actual.dispose();
				for (i in 0...original.length) check(vertices[i] == original[i],"Retained vertices remain immutable");
				for (v in 0...16) check(selectors[v] == Std.int(v/4)%2,"Retained source selectors remain immutable");
			}
			var reference:BitmapData = null;
			try {
				manager.advance(0,arrays,4096,cast context,cast context,cast context); var before = draw(); reference = context.captureRenderTarget(target.renderTarget);
				for (step in 1...7) { manager.advance(step*.1,arrays,4096,cast context,cast context,cast context); draw(); }
				check(manager.stats.promoted == 2,"Both retained sources published"); var after = draw();
				submissions.push({mode:mode,arrays:arrays,canonical:canonical,linear:linear,before:before,after:after});
				compare(reference,"Published packet pixels",true);
				manager.close(); draw(); compare(reference,"Released packet pixels");
			} catch (error:Dynamic) errors.push(Std.string(error));
			manager.close(); processor.textureUsageObserver = null;
			if (reference != null) reference.dispose(); target.dispose();
			for (texture in sources) texture.dispose(); for (family in families) family.dispose(); runtime.invalidateRenderStateCache();
		}
		return {success:errors.length == 0,assertions:checks,errors:errors,submissions:submissions};
	}
}
