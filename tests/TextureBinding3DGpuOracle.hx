package;

import gx.display.BitmapData;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.TextureBinding;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureOptions;
import gx.textures.TexturePlacement;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import gxe.display3d.Image3D;
import gxe.display3d.BillboardMode;
import gxe.display3d.View3D;
import lime.graphics.opengl.GL;

/** Actual external GPU bindings and both default 3D geometry paths, not 3D draw batching. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets._internal.ResidencyCoordinator)
class TextureBinding3DGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "3D binding oracle requires a safe render boundary";
		var checks=0,errors:Array<String>=[],cases:Array<Dynamic>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<20)errors.push(label);}
		var previous=runtime.painter.textureUsageObserver,options=new AssetResidencyOptions();
		options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.maintenanceMilliseconds=100;
		options.requireBatchBenefitEvidence=false;options.promotionMode=Immediate;
		var manager=new ResidencyCoordinator(options),root=new Sprite(),view=new View3D(96,96),target=runtime.createRenderTexture(96,96,true,false,1);
		runtime.painter.textureUsageObserver=manager;root.addChild(view);var hud=new Quad(6,6,0x55BB88);root.addChild(hud);runtime.stage.addChild(root);
		var sources:Array<Texture>=[],arraySources:Array<Texture>=[],arrayBackings:Array<Texture>=[],arrayPlacements:Array<TexturePlacement>=[],images:Array<Image3D>=[],reference:BitmapData=null;
		for(i in 0...4) {
			var width=8+i,height=8,pixels=haxe.io.Bytes.alloc(width*height*4);
			for(y in 0...height)for(x in 0...width) {
				var at=(y*width+x)*4;pixels.set(at,50+i*35+x*7);pixels.set(at+1,40+y*17);pixels.set(at+2,190-i*25);pixels.set(at+3,128+x*10);
			}
			var texture=Texture.fromPixels(width,height,pixels,new TextureOptions(1,false,false));sources.push(texture);
			var image=new Image3D(texture,32,32);image.x=i%2==0 ? -18 : 18;image.y=i<2 ? -18 : 18;image.z=100;images.push(image);view.add3DChild(image);
		}
		function draw():BitmapData {
			view.invalidate();runtime.renderToTexture(target,root,new Matrix(),1,true,0x152030,1);
			check(GL.getError()==GL.NO_ERROR,"3D binding GL error");return runtime.context.captureRenderTarget(target.renderTarget);
		}
		function original():BitmapData {
			var originals=sources.concat(arraySources),flags=[for(source in originals)source.data.automaticBatching];
			var observer=runtime.painter.textureUsageObserver;runtime.painter.textureUsageObserver=null;
			var image:BitmapData=null;
			try {for(source in originals)source.data.automaticBatching=false;image=draw();}
			catch(error:Dynamic){for(i in 0...originals.length)originals[i].data.automaticBatching=flags[i];runtime.painter.textureUsageObserver=observer;throw error;}
			for(i in 0...originals.length)originals[i].data.automaticBatching=flags[i];runtime.painter.textureUsageObserver=observer;return image;
		}
		function compare(label:String):Void {
			var actual=draw(),expected=original();
			for(y in 0...96)for(x in 0...96) {
				var a=actual.getPixel32(x,y),b=expected.getPixel32(x,y),equal=true;
				for(shift in [0,8,16,24])if(Math.abs(((a>>>shift)&255)-((b>>>shift)&255))>1)equal=false;
				check(equal,label+" current-source pixel");
			}
			check(actual.getPixel32(2,2)==0xFF55BB88,label+" surrounding 2D sentinel");actual.dispose();expected.dispose();
		}
		function advance(now:Float):Void manager.advance(now,false,runtime.context.getMaxTextureSize(),cast runtime.context,cast runtime.context,cast runtime.context);
		var arraySource:Texture=null,arrayBacking:Texture=null,family:TextureArrayFamily=null,placement:TexturePlacement=null;
		try {
			advance(0);reference=draw();
			check(manager.stats.tracked==4,"External 3D submissions discover original source identities");
			check(manager.stats.texturePressureEvents==0,"Separate 3D draws do not invent 2D batching pressure");
			check(reference.getPixel32(33,33)!=0xFF152030,"3D textured geometry actually contributes pixels");reference.dispose();reference=null;
			for(i in 0...8){advance(.1+i*.1);var pixels=draw();pixels.dispose();}
			check(manager.stats.promoted==4 && manager.stats.treePages>0,"Controlled tree preparation publishes all test sources");
			var backing=sources[0].data.placement.backing.data;
			for(source in sources)check(source.data.placement.backing.data==backing,"3D sources share one prepared tree page");
			// Resolve only after observer callbacks, so even an opt-out during discovery
			// cannot leave a stale pre-callback packed handle in the external binding.
			runtime.painter.textureUsageObserver=new BindingMutationObserver(function(texture)texture.data.automaticBatching=false);
			var current=runtime.prepareTextureBinding(sources[0],null,false,true);
			check(!current.placed && current.backing==sources[0],"Observer mutation is validated before native binding");
			sources[0].data.automaticBatching=true;runtime.painter.textureUsageObserver=manager;
			for(cpu in [false,true]) {
				for(image in images)image.billboardMode=cpu ? BillboardMode.FULL : BillboardMode.NONE;
				compare(cpu ? "CPU geometry tree" : "GPU geometry tree");
				images[0].material.samplerState.repeat=true;compare("Repeat original fallback");images[0].material.samplerState.repeat=false;
			}
			var revision=@:privateAccess images[0].vertexData._revision;
			@:privateAccess sources[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("FF1122FF"));
			compare("Same-frame stale source fallback");advance(2);compare("Refreshed source");
			check((@:privateAccess images[0].vertexData._revision)==revision,"Packed placement never rewrites mesh UV buffers");
			sources[1].data.automaticBatching=false;compare("Immediate opt-out");
			manager.close();compare("Manager release original fallback");
			if(runtime.context.supportsTextureArrays()) {
				arraySource=Texture.fromColor(8,8,0x446688);arrayBacking=Texture.fromColor(8,8,0x446688);
				family=new TextureArrayFamily("3d-binding-native");family.addTexture(arrayBacking);
				var preparer:gx.rendering.ITextureArrayPreparationContext=cast runtime.context;
				var pending=preparer.prepareTextureArray(family,32),blocked=false;
				try runtime.prepareTextureBinding(arrayBacking,null,true) catch(_:Dynamic)blocked=true;
				check(!pending.complete && blocked,"External binding cannot implicitly finish unpublished array preparation");
				preparer.cancelTextureArrayPreparation(family);
				placement=new TexturePlacement(arraySource.data,arrayBacking,new Rectangle(0,0,8,8));arraySource.data.setPlacement(placement);
				var binding=new TextureBinding();runtime.prepareTextureBinding(arraySource,binding,true);
				check(binding.placed && binding.arrayLayer==0 && binding.handle.glTarget==GL.TEXTURE_2D_ARRAY,"Explicit external array binding has actual family storage/layer");
				var arrayHandle=binding.handle;runtime.prepareTextureBinding(arraySource,binding,true);
				check(binding.handle==arrayHandle,"External array binding reuses existing backend storage");
				runtime.prepareTextureBinding(arraySource,binding,false);
				check(binding.backing==arraySource && binding.arrayLayer==-1 && binding.handle.glTarget==GL.TEXTURE_2D,"Array-incapable shader retains original 2D fallback");
				check(runtime.prepareTexture(arraySource)==binding.handle,"Legacy raw preparation remains original 2D identity");
				arraySources.push(arraySource);
				images[0].texture=arraySource;compare("3D array shader identity");images[0].texture=sources[0];
				placement.retire();
				// Distinct layers and packed subregions must retain source-edge filtering.
				for(i in 0...2) {
					var src=haxe.io.Bytes.alloc(8*8*4),packed=haxe.io.Bytes.alloc(16*16*4);
					for(y in 0...16)for(x in 0...16) {
						var at=(y*16+x)*4;packed.set(at,255);packed.set(at+2,255);packed.set(at+3,255);
					}
					for(y in 0...8)for(x in 0...8) {
						var at=(y*8+x)*4;src.set(at,40+x*20);src.set(at+1,30+y*22);src.set(at+2,60+i*130);src.set(at+3,255);
						packed.blit(((y+3)*16+x+4)*4,src,at,4);
					}
					var source=Texture.fromPixels(8,8,src,new TextureOptions(1,false,false));arraySources.push(source);
					var backing=Texture.fromPixels(16,16,packed,new TextureOptions(1,false,false));arrayBackings.push(backing);
				}
				var regions=new TextureArrayFamily("3d-binding-regions");
				for(i in 0...2) {
					regions.addTexture(arrayBackings[i]);var p=new TexturePlacement(arraySources[i+1].data,arrayBackings[i],new Rectangle(4,3,8,8));
					arraySources[i+1].data.setPlacement(p);arrayPlacements.push(p);images[i].texture=arraySources[i+1];
				}
				for(cpu in [false,true]) {
					for(image in images)image.billboardMode=cpu ? BillboardMode.FULL : BillboardMode.NONE;
					images[3].texture=null;compare(cpu ? "CPU array layers, regions, 2D and untextured" : "GPU array layers, regions, 2D and untextured");
					var renderer:gxe.rendering.Basic3DRenderer=cast view.renderer;
					renderer.textureArraysEnabled=false;compare("Explicit array opt-out original fallback");renderer.textureArraysEnabled=true;
					images[3].texture=sources[3];images[0].material.samplerState.repeat=true;compare("Array placement repeating-source fallback");images[0].material.samplerState.repeat=false;
				}
				for(i in 0...2)images[i].texture=sources[i];
				for(p in arrayPlacements)p.retire();regions.dispose();
				var pixels=haxe.io.Bytes.alloc(8*8*4);for(i in 0...pixels.length)pixels.set(i,255);
				@:privateAccess arrayBacking.data.__updatePixelRegion(0,0,8,8,pixels);
				var refresher:gx.rendering.ITextureArrayRefreshContext=cast runtime.context;
				pending=refresher.refreshTextureArrayLayer(arrayBacking.data,32);blocked=false;
				try runtime.prepareTextureBinding(arrayBacking,null,true) catch(_:Dynamic)blocked=true;
				check(!pending.complete && blocked,"External binding cannot sample a partially refreshed layer");
				refresher.cancelTextureArrayLayerRefresh(arrayBacking.data);
			}
			cases.push({discoveredSources:4,pressureInvented:false,treeShared:true,cpuAndGpu:true,arrayShader:runtime.context.supportsTextureArrays(),pixelTolerance:1});
		} catch(error:Dynamic)errors.push(Std.string(error));
		manager.close();runtime.painter.textureUsageObserver=previous;root.removeFromParent(true);if(reference!=null)reference.dispose();
		if(placement!=null)placement.retire();if(family!=null)family.dispose();if(arrayBacking!=null)arrayBacking.dispose();if(arraySource!=null)arraySource.dispose();
		for(p in arrayPlacements)p.retire();for(backing in arrayBackings)backing.dispose();for(source in arraySources)if(source!=arraySource)source.dispose();
		for(source in sources)source.dispose();target.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
private class BindingMutationObserver implements gx.rendering.ITextureUsageObserver {
	var mutate:Texture->Void;
	public function new(mutate:Texture->Void)this.mutate=mutate;
	public function beforeRender(context:gx.rendering.RenderContext):Void {}
	public function observeTexture(texture:Texture):Void mutate(texture);
	public function replayRetainedFrame():Void {}
}
