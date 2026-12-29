package;

import gx.display.BitmapData;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.rendering.SDFMaterial;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureOptions;
import gx.textures.TextureSmoothing;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import lime.graphics.opengl.GL;

/** Real pixels for mixed producer/SDF transport, including retained MeshBatch geometry. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets._internal.ResidencyCoordinator)
class ProducerTreeGpuOracle {
	public static function run(runtime:GraphaxeRuntime, admission:Bool = false):Dynamic {
		var checks = 0, errors:Array<String> = [], reductions:Array<Dynamic> = [];
		function check(ok:Bool,label:String):Void { checks++; if (!ok && errors.length < 15) errors.push(label); }
		for (mode in [SDFMaterial.MODE_BASIC,SDFMaterial.MODE_OUTLINE,SDFMaterial.MODE_GLOW,SDFMaterial.MODE_SHADOW])
		for (smoothing in [TextureSmoothing.NONE,TextureSmoothing.BILINEAR]) {
			var context = runtime.context, painter = new Painter(), root = new Sprite(), packets = new MeshBatch();
			var target = runtime.createRenderTexture(96,64,true,false,1);
			var opts = new AssetResidencyOptions(); opts.minimumAgeSeconds = 0; opts.minimumUsedFrames = 1;
			opts.maintenanceMilliseconds = 100; opts.requireBatchBenefitEvidence = admission; opts.promotionMode = Immediate;
			var manager = new ResidencyCoordinator(opts); painter.textureUsageObserver = manager;
			var sources:Array<Texture> = [], families:Array<TextureArrayFamily> = [], images:Array<Image> = [];
			for (i in 0...2) {
				var width = i == 0 ? 17 : 10, height = i == 0 ? 10 : 17, pixels = haxe.io.Bytes.alloc(width*height*4);
				for (y in 0...height) for (x in 0...width) {
					var dx = x-(width-1)*.5, dy = y-(height-1)*.5;
					var distance = Std.int(Math.max(0,Math.min(255,128+(3-Math.sqrt(dx*dx+dy*dy))*30)));
					var at = (y*width+x)*4;
					for (c in 0...3) pixels.set(at+c,distance);
					pixels.set(at+3,255);
				}
				// Logical scale deliberately differs from the packed page's scale.
				var texture = Texture.fromPixels(width,height,pixels,new TextureOptions(2,false,false)); sources.push(texture);
				var family = new TextureArrayFamily("sdf-producer-"+i); family.addTexture(texture); families.push(family);
				texture.data.allowFamilyPlacement = true;
				for (cached in [false,true]) {
					var image = new Image(texture), material = new SDFMaterial(); material.texture = texture;
					switch (mode) {
						case SDFMaterial.MODE_OUTLINE: material.setupOutline(.2,0xEE8822,.8);
						case SDFMaterial.MODE_GLOW: material.setupGlow(.15,0x2266EE,.7);
						case SDFMaterial.MODE_SHADOW: material.setupDropShadow(.15,3,-2,0x2266EE,.7);
						default: material.setupBasic();
					}
					image.material = material; image.textureSmoothing = smoothing;
					image.x = 8+i*40+.25; image.y = cached ? 36.5 : 4.5; image.scaleX = 2.3; image.scaleY = 2.1;
					images.push(image);
					if (cached) packets.addMesh(image,image.transformationMatrix); else root.addChild(image);
				}
			}
			root.addChild(packets);
			function draw():Int {
				var stats = painter.renderToTarget(root,context,target.renderTarget,96,64,new Matrix(),1,0x102030,1,true);
				check(GL.getError() == GL.NO_ERROR,"SDF tree GL error"); return stats.drawCalls;
			}
			function compare(reference:BitmapData,label:String,packed:Bool = false):Void {
				var actual = context.captureRenderTarget(target.renderTarget);
				for (y in 0...64) for (x in 0...96) check(packed ? PixelCheck.near(reference,actual,x,y,1,true) : actual.getPixel32(x,y) == reference.getPixel32(x,y),label+" "+mode+" "+smoothing+PixelCheck.colors(reference,actual,x,y));
				actual.dispose();
			}
			var reference:BitmapData = null;
			try {
				manager.advance(0,false,4096,cast context,cast context,cast context); var before = draw(); reference = context.captureRenderTarget(target.renderTarget);
				for (step in 1...7) { manager.advance(step*.1,false,4096,cast context,cast context,cast context); draw(); }
				check(manager.stats.promoted == 2 && manager.stats.treePages == 1,"Native consenting producer tree published");
				var after = draw(); reductions.push({mode:mode,smoothing:smoothing,before:before,after:after});
				check(after < before,"Sampling-aware SDF modes reduce submissions");
				compare(reference,"Packed producer pixels",true);
				for (i in 0...2) check(sources[i].data.arrayFamily == families[i],"Native producer family preserved");
				manager.close(); draw(); compare(reference,"Released producer pixels");
			} catch (error:Dynamic) errors.push(Std.string(error));
			manager.close(); painter.textureUsageObserver = null; root.dispose(); for (image in images) image.dispose();
			for (texture in sources) texture.dispose(); for (family in families) family.dispose();
			if (reference != null) reference.dispose(); target.dispose(); runtime.invalidateRenderStateCache();
		}
		return {success:errors.length == 0,assertions:checks,errors:errors,submissions:reductions};
	}
}
