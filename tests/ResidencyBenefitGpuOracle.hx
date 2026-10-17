package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

/** Identical size/age does not justify packing across real sampler barriers. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets._internal.ResidencyCoordinator)
class ResidencyBenefitGpuOracle {
	/** A capped partial array would add calls; let an economical CPU page win instead. */
	public static function runCost(runtime:GraphaxeRuntime):Dynamic {
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void { checks++; if(!ok && errors.length<10)errors.push(label); }
		var context=runtime.context,painter=new Painter(),root=new Sprite(),target=runtime.createRenderTexture(64,64,true,false,1);
		var gl:gx._internal.lime.rendering.GLRenderContext=cast context;
		var opts=new AssetResidencyOptions(); opts.minimumAgeSeconds=0;opts.minimumUsedFrames=2;opts.maintenanceMilliseconds=100;opts.maxLayersPerFamily=16;opts.promotionMode=Immediate;
		var textures=[for(i in 0...64)Texture.fromColor(8,8,(i*352971+0x123456)&0xFFFFFF,.8)],outsider=Texture.fromColor(8,8,0);
		for(i in 0...64) { var image=new Image(textures[i]);image.x=i%8*8;image.y=Std.int(i/8)*8;image.textureSmoothing=TextureSmoothing.NONE;root.addChild(image); }
		function draw():Int return painter.renderToTarget(root,context,target.renderTarget,64,64,new Matrix(),1,0x101010,1,true).drawCalls;
		var before=0,after=0,rejected=0,promoted=0,waitedForShader=false,publicationPasses=0;
		var manager=new ResidencyCoordinator(opts);painter.textureUsageObserver=manager;
		try {
			manager.advance(0,true,4096,cast context,cast context,cast context);manager.observeTexture(outsider);before=draw();var reference=context.captureRenderTarget(target.renderTarget);
			manager.advance(.1,true,4096,cast context,cast context,cast context);manager.observeTexture(outsider);draw();manager.advance(.2,true,4096,cast context,cast context,cast context);
			var initialPrograms=gl.shaderProgramCompilations;after=draw();
			check(gl.shaderProgramCompilations==initialPrograms,"Cost fallback never moves shader compilation into drawing");
			// Immediate drains texture work, not the separately paced shader queue. A tree
			// admitted after that lane ran may still need a cold post-replacement variant.
			if(manager.pendingTree!=null) {
				waitedForShader=true;
				check(manager.stats.promoted==0 && manager.shaderWarmup.length>0 && manager.stats.shaderPublicationDeferrals>0,
					"Cost-selected tree waits for its exact cold shader, not another admission");
				check(after==before,"Shader-waiting tree keeps the original draw path");
				for(texture in textures)check(texture.data.placement==null,"No partial tree placement while shaders are cold");
				var waiting=context.captureRenderTarget(target.renderTarget);
				for(y in 0...64)for(x in 0...64)check(reference.getPixel32(x,y)==waiting.getPixel32(x,y),"Shader-waiting original pixel");waiting.dispose();
			}
			// Bounded ordinary maintenance, never a sleep or a shader-readiness bypass.
			for(pass in 3...11) {
				if(manager.stats.treePages>0)break;
				manager.advance(pass*.1,true,4096,cast context,cast context,cast context);publicationPasses++;
				var programs=gl.shaderProgramCompilations;after=draw();
				check(gl.shaderProgramCompilations==programs,"First cost-selected draw reuses prepared shaders");
				if(manager.stats.treePages==0)check(after==before,"Pending fallback never changes original submissions");
			}
			check(manager.stats.preparationFailures==0 && manager.stats.shaderWarmupFailures==0,"Cost-selected preparation completes without failures");
			promoted=manager.stats.promoted;rejected=manager.stats.costRejected;
			check(before==2 && after==1,"Cost-selected fallback decreases actual submissions: "+before+" to "+after);
			check(manager.stats.treePages==1 && manager.stats.families==0 && promoted>=33,"Profitable tree replaces harmful partial-array proposal");
			check(rejected>0 && manager.stats.lastCandidateBytes>0,"Actual pressure produces a cost estimate, not size-only admission");
			check(outsider.data.placement==null && outsider.data.arrayFamily==null,"Unrelated warm same-size payload has no evidence");
			var actual=context.captureRenderTarget(target.renderTarget);
			for(y in 0...64)for(x in 0...64)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Cost-selected page pixel");actual.dispose();
			manager.close();opts.benefitHorizonFrames=1;opts.benefitBytesPerDraw=1;
			manager=new ResidencyCoordinator(opts);painter.textureUsageObserver=manager;
			manager.advance(0,true,4096,cast context,cast context,cast context);draw();manager.advance(.1,true,4096,cast context,cast context,cast context);draw();manager.advance(.2,true,4096,cast context,cast context,cast context);var expensive=draw();
			check(manager.stats.costRejected>0 && manager.stats.promoted==0 && manager.stats.residentBytes==0,"Insufficient estimated payback avoids allocation despite real pressure");
			check(expensive==before,"Cost-declined originals keep normal batching");
			actual=context.captureRenderTarget(target.renderTarget);
			for(y in 0...64)for(x in 0...64)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Cost-declined pixel");actual.dispose();reference.dispose();
		} catch(error:Dynamic)errors.push(Std.string(error));
		manager.close();root.dispose();for(texture in textures)texture.dispose();outsider.dispose();target.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,beforeDraws:before,afterDraws:after,promoted:promoted,costRejected:rejected,
			waitedForShader:waitedForShader,publicationPasses:publicationPasses};
	}
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void{checks++;if(!ok && errors.length<10)errors.push(label);}
		var context=runtime.context,painter=new Painter(),root=new Sprite(),target=runtime.createRenderTexture(64,64,true,false,1);
		var opts=new AssetResidencyOptions();opts.minimumAgeSeconds=0;opts.minimumUsedFrames=2;opts.maintenanceMilliseconds=100;opts.promotionMode=Immediate;
		var manager=new ResidencyCoordinator(opts);painter.textureUsageObserver=manager;
		var textures=[for(i in 0...64)Texture.fromColor(8,8,(i*352971+0x123456)&0xFFFFFF,.8)];
		for(i in 0...64){var family=new TextureArrayFamily("barrier-"+i);family.addTexture(textures[i]);textures[i].data.allowFamilyPlacement=true;
			var image=new Image(textures[i]);image.x=i%8*8;image.y=Std.int(i/8)*8;image.textureSmoothing=i%2==0 ? TextureSmoothing.NONE : TextureSmoothing.BILINEAR;root.addChild(image);}
		function draw():Int return painter.renderToTarget(root,context,target.renderTarget,64,64,new Matrix(),1,0x101010,1,true).drawCalls;
		var before=0,after=0;
		try {
			manager.advance(0,true,4096,cast context,cast context,cast context);before=draw();var reference=context.captureRenderTarget(target.renderTarget);
			manager.advance(.1,true,4096,cast context,cast context,cast context);draw();manager.advance(.2,true,4096,cast context,cast context,cast context);after=draw();var actual=context.captureRenderTarget(target.renderTarget);
			check(manager.stats.texturePressureEvents==0,"Sampler barriers are not texture-capacity evidence");
			check(manager.stats.promoted==0 && manager.stats.residentBytes==0 && manager.stats.pendingPreparationBytes==0,"No copying/allocation/publication for an unhelpful cohort");
			check(before==after,"Sampler/order boundaries preserved");
			for(y in 0...64)for(x in 0...64)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Unhelpful cohort pixel");
			reference.dispose();actual.dispose();
		}catch(error:Dynamic)errors.push(Std.string(error));
		manager.close();root.dispose();for(texture in textures){texture.data.arrayFamily.dispose();texture.dispose();}target.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,beforeDraws:before,afterDraws:after};
	}
}
