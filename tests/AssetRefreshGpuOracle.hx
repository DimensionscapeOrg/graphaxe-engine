package;

import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.ITextureArrayPreparationContext;
import gx.rendering.ITextureArrayRefreshContext;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import lime.graphics.opengl.GL;

/** Pixel-correct live layer refresh, including peer draws between each bounded step. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetRefreshGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var checks = 0, errors:Array<String> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 15) errors.push(label); }
		var context = runtime.context, gl:gx._internal.lime.rendering.GLRenderContext = cast context;
		var preparer:ITextureArrayPreparationContext = cast context, refresher:ITextureArrayRefreshContext = cast context;
		var painter = new Painter(), root = new Sprite(), target = runtime.createRenderTexture(128,64,true,false,1);
		var sources = [Texture.fromColor(512,512,0x314159), Texture.fromColor(512,512,0x271828)];
		var originals = [for (i in 0...2) new TextureArrayFamily("refresh-oracle-"+i)];
		var opts = new AssetResidencyOptions(); opts.minimumAgeSeconds = 0; opts.minimumUsedFrames = 1;
		opts.maintenanceMilliseconds = 100; opts.requireBatchBenefitEvidence = false;
		opts.promotionMode=Immediate;
		var manager = new ResidencyCoordinator(opts); painter.textureUsageObserver = manager;
		for (i in 0...2) {
			originals[i].addTexture(sources[i]); sources[i].data.allowFamilyPlacement = true;
			var image = new Image(sources[i]); image.scaleX = image.scaleY = .125; image.x = i*64;
			image.textureSmoothing = gx.textures.TextureSmoothing.NONE; root.addChild(image);
		}
		function draw():Void {
			painter.renderToTarget(root,context,target.renderTarget,128,64,new Matrix(),1,0,1,true);
			check(GL.getError() == GL.NO_ERROR,"Layer refresh GL error");
		}
		function compare(expected:BitmapData, label:String):Void {
			var actual = context.captureRenderTarget(target.renderTarget);
			for (y in 0...64) for (x in 0...128) check(actual.getPixel32(x,y) == expected.getPixel32(x,y),label+" "+x+","+y);
			actual.dispose();
		}
		function replace():Void {
			var pixels = haxe.io.Bytes.alloc(512*512*4);
			for (y in 0...512) for (x in 0...512) {
				var at = (y*512+x)*4; pixels.set(at,x%256); pixels.set(at+1,y%256); pixels.set(at+2,90); pixels.set(at+3,255);
			}
			@:privateAccess sources[0].data.__replacePixels(512,512,pixels,sources[0].data.premultipliedAlpha);
		}
		var totalRefreshBytes = 0;
		try {
			manager.advance(0,true,4096,preparer,refresher); draw();
			manager.advance(.1,true,4096,preparer,refresher); draw();
			for (step in 0...8) { manager.advance(.2+step*.05,true,4096,preparer,refresher); draw(); }
			check(manager.stats.promoted == 2,"Large update fixture actually has promoted aliases");
			opts.promotionMode=Paced;
			var family = sources[0].data.placement.backing.data.arrayFamily, handle = gl.textureArrayHandles.get(family);
			var bytes = manager.stats.residentBytes, originalUploads = handle.regionalUploadBytes;
			replace(); draw(); var expected = context.captureRenderTarget(target.renderTarget);
			for (step in 0...4) {
				manager.advance(.7+step*.1,true,4096,preparer,refresher);
				totalRefreshBytes += manager.stats.lastRefreshUploadBytes;
				check(manager.stats.lastRefreshUploadBytes == 262144,"Live large-layer step respects default 256 KiB payload budget");
				check(manager.stats.residentBytes == bytes && gl.textureArrayHandles.get(family) == handle,"Refresh retains storage without a second allocation");
				check(sources[0].data.placement.valid == (step == 3) && sources[1].data.placement.valid,"Only affected layer falls back until complete");
				draw(); compare(expected,"Partial refresh source fallback");
				check(handle.regionalUploadBytes == originalUploads+totalRefreshBytes,"Peer draw cannot secretly finish pending layer uploads");
			}
			check(totalRefreshBytes == 1048576 && manager.stats.pendingRefreshes == 0,"Exactly one complete large layer refreshed");
			// Modify after the first chunk; every subsequent draw must use the current source,
			// never a mixture of old/new GPU rows from the partially written layer.
			replace(); manager.advance(1.2,true,4096,preparer,refresher); draw();
			var previousPixel = expected.getPixel32(0,0);
			@:privateAccess sources[0].data.__updatePixelRegion(0,0,512,64,haxe.io.Bytes.alloc(512*64*4));
			draw(); expected.dispose(); expected = context.captureRenderTarget(target.renderTarget);
			check(expected.getPixel32(0,0) != previousPixel,"Mid-upload source edit is visible, not an unsampled texel");
			for (step in 0...4) {
				manager.advance(1.3+step*.1,true,4096,preparer,refresher); draw(); compare(expected,"Restart after live source edit");
				check(sources[0].data.placement.valid == (step == 3),"Edited layer must complete restarted plan before publication");
			}
			check(gl.textureArrayHandles.get(family) == handle && sources[0].data.arrayFamily == originals[0],"Mid-upload edit preserves allocation and producer membership");
			replace(); manager.advance(1.8,true,4096,preparer,refresher); draw();
			sources[0].data.automaticBatching = false; manager.advance(1.9,true,4096,preparer,refresher); draw();
			check(manager.stats.pendingRefreshes == 0 && sources[0].data.placement == null && sources[1].data.placement.valid,"Opt-out cancels work without removing peer ownership");
			check(!sources[0].data.disposed && sources[0].data.arrayFamily == originals[0],"Opt-out retains original producer texture");
			manager.close(); draw(); check(manager.stats.residentBytes == 0 && manager.stats.pendingRefreshes == 0,"Release clears managed refresh state");
			expected.dispose();
		} catch (error:Dynamic) errors.push(Std.string(error));
		manager.close(); painter.textureUsageObserver = null; root.dispose();
		for (source in sources) source.dispose(); for (family in originals) family.dispose();
		target.dispose(); runtime.invalidateRenderStateCache();
		return {success:errors.length == 0,assertions:checks,errors:errors,refreshBytes:totalRefreshBytes};
	}
}
