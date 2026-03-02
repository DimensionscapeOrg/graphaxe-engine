package;

import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.text.FontAtlas;
import gx.text.FontAtlas.AtlasObject;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureTreeOptions;
import gx.ui.Theme;
import gx.ui.ThemeSkinSource;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import lime.graphics.opengl.GL;

/** Synthetic small glyph pages exercise real cache producers, not glyph-raster performance. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.ui.Theme)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
@:access(gxe.assets._internal.ResidencyCoordinator)
@:access(gx._internal.lime.rendering.GLRenderContext)
class ProducerResidencyGpuOracle {
	public static function run(runtime:GraphaxeRuntime,staged:Bool=false):Dynamic {
		var checks=0, errors:Array<String>=[];
		function check(ok:Bool,label:String):Void { checks++; if(!ok && errors.length<15)errors.push(label); }
		var context=runtime.context,painter=new Painter(),root=new Sprite(),target=runtime.createRenderTexture(128,128,true,false,1);
		var opts=new AssetResidencyOptions();opts.minimumAgeSeconds=0;opts.minimumUsedFrames=2;opts.maintenanceMilliseconds=100;
		opts.promotionMode=staged ? Paced : Immediate;
		if(staged)opts.maxAllocationBytes=16777216; // Deliberate large-driver-allocation test, not the interactive default.
		var manager=new ResidencyCoordinator(opts);painter.textureUsageObserver=manager;
		var fields:Array<GraphaxeTextRenderer>=[],pages:Array<AtlasObject>=[],themes:Array<Theme>=[],sources:Array<Texture>=[];
		var oldIdle=FontAtlas.maxIdleSharedGlyphBytes;FontAtlas.clearIdleSharedGlyphTextures();FontAtlas.maxIdleSharedGlyphBytes=0;
		for(i in 0...64) {
			var view:gx.display.DisplayObject;
			if(i%2==0) {
				var bitmap=new BitmapData(staged ? 256 : 32,staged ? 256 : 32,true,0x8065DDB0),family=new TextureArrayFamily("oracle-font-"+i);
				var page=new AtlasObject(bitmap,null,family,0);page.addRect(new Rectangle(3,4,8,8));pages.push(page);
				var field=new GraphaxeTextRenderer(16,16);fields.push(field);
				var glyph=field._getTextureForTile(page,0);sources.push(glyph);
				field._textMeshLayer.addGlyph(glyph,0,0);view=field._textMeshLayer;
			} else {
				var theme=new OracleTheme(staged ? 256 : 32);themes.push(theme);var skin=theme.getSkinTexture("specimen",runtime);sources.push(skin);
				var image=new Image(skin);image.textureSmoothing=gx.textures.TextureSmoothing.NONE;view=image;
			}
			view.x=i%8*16;view.y=Std.int(i/8)*16;root.addChild(view);
		}
		function draw():Int {
			var stats=painter.renderToTarget(root,context,target.renderTarget,128,128,new Matrix(),1,0x152030,1,true);
			check(GL.getError()==GL.NO_ERROR,"Producer GL error");return stats.drawCalls;
		}
		function compare(reference:BitmapData,label:String):Void {
			var actual=context.captureRenderTarget(target.renderTarget);
			for(y in 0...128)for(x in 0...128)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),label+" "+x+","+y);
			actual.dispose();
		}
		var before=0,after=0,bytes=0;
		try {
			var preparer:gx.rendering.ITextureArrayPreparationContext=cast context;
			var families=[for(source in sources)source.data.arrayFamily];
			for(source in sources)check(source.data.allowFamilyPlacement,"Real font/theme cache producer opts in");
			manager.advance(0,true,4096,preparer,cast context,cast context);before=draw();var reference=context.captureRenderTarget(target.renderTarget);
			manager.advance(.1,true,4096,preparer,cast context,cast context);draw();manager.advance(.2,true,4096,preparer,cast context,cast context);
			if(staged) {
				check(manager.pending!=null && manager.stats.pendingPreparationBytes==16777216,"Large producer cohort reserves full raw allocation");
				check(manager.stats.promoted==0 && sources[0].data.placement==null,"GPU preparation keeps sources active");
				var partialHandle:gx.rendering.TextureHandle=null;
				for(step in 0...66) {
					manager.advance(.3+step*.05,true,4096,preparer,cast context,cast context);
					check(manager.stats.lastPreparedUploadBytes<=262144,"Native prepared payload respects default 256 KiB budget");
					if(step==1) {
						var gl:gx._internal.lime.rendering.GLRenderContext=cast context;
						partialHandle=gl.textureArrayHandles.get(manager.pending.family);
						check(partialHandle!=null && partialHandle.preparation!=null,"Native storage allocated once before publication");
					}
					if(step<65)check(manager.stats.promoted==0 && sources[0].data.placement==null,"No partial native family visible");
					draw();
				}
				var gl:gx._internal.lime.rendering.GLRenderContext=cast context;
				check(manager.stats.promoted==64 && gl.textureArrayHandles.get(sources[0].data.placement.backing.data.arrayFamily)==partialHandle,"Atomic publication reuses prepared allocation");
			}
			after=draw();bytes=manager.stats.residentBytes;
			check(manager.stats.promoted==64,"All producer cache pages discovered and share borrowed backing");
			check(after<before,"Producer submissions decrease: "+before+" to "+after);compare(reference,"Producer promotion");
			for(i in 0...64)check(sources[i].data.arrayFamily==families[i],"Original producer membership retained");
			var glContext:gx._internal.lime.rendering.GLRenderContext=cast context;
			var aliasFamily=sources[0].data.placement.backing.data.arrayFamily, handle=glContext.textureArrayHandles.get(aliasFamily);
			var regionalBytes=handle.regionalUploadBytes;
			var page=pages[0];page.bitmapData.setPixel32(3,4,0xFF112233);page.markGlyphPixelsChanged(new Rectangle(3,4,1,1));
			fields[0]._getTextureForTile(page,0);check(!sources[0].data.placement.valid,"Real glyph revision invalidates borrowed placement");
			draw();var updated=context.captureRenderTarget(target.renderTarget);
			check(updated.getPixel32(0,0)!=reference.getPixel32(0,0),"Glyph mutation is visible before refresh");
			manager.advance(staged ? 3.6 : .3,true,4096,preparer,cast context,cast context);draw();compare(updated,"Producer glyph refresh");
			check(sources[0].data.placement.valid,"Glyph alias republished after refresh");
			check(glContext.textureArrayHandles.get(aliasFamily)==handle && handle.regionalUploadBytes==regionalBytes+4,"Glyph alias refresh patches four bytes without replacing the array allocation");
			sources[1].data.allowFamilyPlacement=false;manager.advance(staged ? 3.7 : .4,true,4096,preparer,cast context,cast context);draw();compare(updated,"Theme opt-out");
			check(sources[1].data.placement==null && sources[1].data.arrayFamily==families[1],"Theme opt-out keeps cache backing");
			manager.memoryPressureBytes=0;manager.advance(staged ? 3.8 : .5,true,4096,preparer,cast context,cast context);draw();compare(updated,"Producer pressure fallback");
			check(manager.stats.residentBytes==0 && manager.stats.promoted==0,"Producer pressure releases only borrowed backing");
			for(source in sources)check(source.data.arrayFamily!=null && source.data.placement==null && !source.data.disposed,"Producer ownership survives pressure");
			manager.close();draw();compare(updated,"Producer release");
			for(i in 0...64)check(!sources[i].data.disposed && sources[i].data.placement==null && sources[i].data.arrayFamily==families[i],"Release preserves cache ownership");
			updated.dispose();reference.dispose();
		} catch(error:Dynamic)errors.push(Std.string(error));
		manager.close();painter.textureUsageObserver=null;root.dispose();for(field in fields)field.disposeOwnedResources();
		for(theme in themes)theme.__getTextureCache().invalidate();for(page in pages){page.dispose();page.arrayFamily.dispose();}
		FontAtlas.maxIdleSharedGlyphBytes=oldIdle;target.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,beforeDraws:before,afterDraws:after,managedBytes:bytes};
	}
}
private class OracleTheme extends Theme {
	public function new(size:Int=32) {
		super();textureMode=PAGED_ATLAS;textureTreeOptions=new TextureTreeOptions(size,size,2,1,null,CPU,ADVANCED);
	}
	override public function buildTextureSkinSources():Array<ThemeSkinSource> return [ThemeSkinSource.fromBitmapData("specimen",function()return new BitmapData(8,8,true,0x80FFD090))];
}
