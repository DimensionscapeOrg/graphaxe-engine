package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.rendering.ITextureArrayPreparationContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

/** Real pixels across staged owned-family compaction and cross-cohort array/tree replacement. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetMigrationGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var compact=compaction(runtime),arrays=merge(runtime,true),trees=merge(runtime,false);
		return {success:compact.success && arrays.success && trees.success,assertions:compact.assertions+arrays.assertions+trees.assertions,
			errors:compact.errors.concat(arrays.errors).concat(trees.errors),compaction:compact,arrays:arrays,trees:trees};
	}
	static function compaction(runtime:GraphaxeRuntime):Dynamic {
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void { checks++;if(!ok && errors.length<12)errors.push(label); }
		var context=runtime.context,preparer:ITextureArrayPreparationContext=cast context,painter=new Painter(),root=new Sprite();
		var target=runtime.createRenderTexture(64,64,true,false,1),opts=new AssetResidencyOptions();
		opts.minimumAgeSeconds=0;opts.minimumUsedFrames=1;opts.maintenanceMilliseconds=100;opts.requireBatchBenefitEvidence=false;
		opts.migrationEnabled=false;opts.minimumMigrationAgeSeconds=0;opts.migrationIntervalSeconds=.01;opts.maxPromotionBytesPerFrame=1048576;
		opts.promotionMode=Immediate;
		var manager=new ResidencyCoordinator(opts);painter.textureUsageObserver=manager;
		var sources=[for(i in 0...64)Texture.fromColor(64,64,(i*352971+0x123456)&0xFFFFFF,.8)],images:Array<Image>=[];
		for(i in 0...64) { var image=new Image(sources[i]);image.x=i%8*8;image.y=Std.int(i/8)*8;image.width=image.height=8;image.textureSmoothing=TextureSmoothing.NONE;root.addChild(image);images.push(image); }
		function draw():Int return painter.renderToTarget(root,context,target.renderTarget,64,64,new Matrix(),1,0x101010,1,true).drawCalls;
		var oldBytes=0,newBytes=0;
		try {
			manager.advance(0,true,4096,preparer,cast context,cast context);draw();manager.advance(.1,true,4096,preparer,cast context,cast context);draw();
			check(manager.stats.promoted==64,"Complete owned-family baseline");oldBytes=manager.stats.residentBytes;
			var original=sources[0].data.placement;
			for(i in 16...64) { sources[i].data.automaticBatching=false;images[i].visible=false; }
			manager.advance(.2,true,4096,preparer,cast context,cast context);draw();var reference=context.captureRenderTarget(target.renderTarget);
			opts.promotionMode=Paced;opts.migrationEnabled=true;opts.maxPromotionBytesPerFrame=65536;manager.advance(.3,true,4096,preparer,cast context,cast context);
			check(manager.stats.pendingMigrationBytes==262144 && manager.stats.residentBytes==1310720,"Reserve old plus replacement allocation");
			for(step in 0...6) {
				manager.advance(.4+step*.1,true,4096,preparer,cast context,cast context);draw();
				check(manager.stats.lastPreparedUploadBytes<=65536,"Compaction upload bounded by configured bytes");
				if(step<5)check(sources[0].data.placement==original && original.valid,"Unfinished replacement keeps original prepared placement");
				var actual=context.captureRenderTarget(target.renderTarget);
				for(y in 0...64)for(x in 0...64)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Compaction pixel step "+step);actual.dispose();
			}
			newBytes=manager.stats.residentBytes;
			check(manager.stats.migrations==1 && manager.stats.promoted==16 && newBytes==262144 && manager.stats.lastMigrationReclaimedBytes==786432,"Release sparse old generation after readiness");
			check(!sources[0].data.allowFamilyPlacement && sources[0].data.arrayFamily==null && sources[0].data.placement.valid,"Owned source references and permissions survive compaction");
			manager.close();draw();var actual=context.captureRenderTarget(target.renderTarget);
			for(y in 0...64)for(x in 0...64)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Compaction release pixel");actual.dispose();reference.dispose();
		} catch(error:Dynamic)errors.push(Std.string(error));
		manager.close();root.dispose();for(source in sources)source.dispose();target.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,oldBytes:oldBytes,newBytes:newBytes};
	}
	static function merge(runtime:GraphaxeRuntime,array:Bool):Dynamic {
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void { checks++;if(!ok && errors.length<12)errors.push(label); }
		var context=runtime.context,preparer:ITextureArrayPreparationContext=array ? cast context : null,painter=new Painter(),root=new Sprite();
		var target=runtime.createRenderTexture(128,64,true,false,1),opts=new AssetResidencyOptions();
		opts.minimumAgeSeconds=0;opts.minimumUsedFrames=1;opts.maintenanceMilliseconds=100;opts.requireBatchBenefitEvidence=false;
		opts.migrationEnabled=false;opts.minimumMigrationAgeSeconds=0;opts.migrationIntervalSeconds=.01;
		opts.promotionMode=Immediate;
		opts.maxLayersPerFamily=2;opts.maxTreePageSize=32;opts.minimumTreeOccupancy=.01;
		var manager=new ResidencyCoordinator(opts);painter.textureUsageObserver=manager;
		var sources=[for(i in 0...128)Texture.fromColor(array ? 8 : 3+i%2,array ? 8 : 3+i%2,(i*352971+0x123456)&0xFFFFFF,.8)];
		for(i in 0...128) { var image=new Image(sources[i]);image.x=i%16*8;image.y=Std.int(i/16)*8;image.width=image.height=8;image.textureSmoothing=TextureSmoothing.NONE;root.addChild(image); }
		function draw():Int return painter.renderToTarget(root,context,target.renderTarget,128,64,new Matrix(),1,0x101010,1,true).drawCalls;
		var before=0,after=0,oldBytes=0,newBytes=0;
		try {
			// Build separate generations before showing them together; then learn real co-use.
			var now=0.0;
			for(group in 0...64) {
				manager.advance(now,array,4096,preparer,cast context,cast context);manager.observeTexture(sources[group*2]);manager.observeTexture(sources[group*2+1]);
				manager.advance(now+.001,array,4096,preparer,cast context,cast context);manager.advance(now+.002,array,4096,preparer,cast context,cast context);now+=.01;
			}
			check(manager.stats.promoted==128 && (array ? manager.stats.families==64 : manager.stats.treePages==64),"Separate frozen cohorts built");oldBytes=manager.stats.residentBytes;
			opts.requireBatchBenefitEvidence=true;opts.maxLayersPerFamily=256;opts.maxTreePageSize=256;
			manager.advance(1,array,4096,preparer,cast context,cast context);before=draw();var reference=context.captureRenderTarget(target.renderTarget);
			manager.advance(1.1,array,4096,preparer,cast context,cast context);draw();opts.promotionMode=array ? Paced : Immediate;opts.migrationEnabled=true;opts.maxPromotionBytesPerFrame=array ? 4096 : 262144;
			manager.advance(1.2,array,4096,preparer,cast context,cast context);
			if(array) {
				check(manager.stats.pendingMigrationBytes==32768 && manager.stats.families==64,"Cross-array replacement reserves a new complete generation");
				for(step in 0...10) {
					manager.advance(1.3+step*.1,array,4096,preparer,cast context,cast context);draw();
					check(manager.stats.lastPreparedUploadBytes<=4096,"Cross-cohort bounded preparation");
					if(step<9)check(manager.stats.families==64 && sources[0].data.placement!=null && sources[0].data.placement.valid,"Original cohorts remain published until final acknowledgement");
				}
			}
			// The page's draws may want a shader that hasn't been made. It's made between frames, and the pages stay as they were until it is.
			else for(pass in 1...8) {
				if(manager.stats.migrations>0)break;
				check(manager.stats.treePages==64 && draw()==before,"Original pages are drawn until the replacement's shader is ready");
				manager.advance(1.2+pass*.01,array,4096,preparer,cast context,cast context);
			}
			after=draw();newBytes=manager.stats.residentBytes;
			check(manager.stats.migrations==1 && manager.stats.promoted==128 && (array ? manager.stats.families==1 : manager.stats.treePages==1),"Whole managed cohorts replaced without duplicate promotion counts");
			check(before==Math.ceil(64/context.getMaxBatchTextureSlots()) && before>1 && after==1,"Cross-cohort submissions decrease: "+before+" to "+after);
			var actual=context.captureRenderTarget(target.renderTarget);
			for(y in 0...64)for(x in 0...128)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Cross-cohort pixel");actual.dispose();
			manager.close();draw();actual=context.captureRenderTarget(target.renderTarget);
			for(y in 0...64)for(x in 0...128)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Cross-cohort release pixel");actual.dispose();reference.dispose();
		} catch(error:Dynamic)errors.push(Std.string(error));
		manager.close();root.dispose();for(source in sources)source.dispose();target.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,beforeDraws:before,afterDraws:after,oldBytes:oldBytes,newBytes:newBytes};
	}
}
