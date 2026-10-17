package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TexturePayloadSnapshot;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import lime.graphics.opengl.GL;
import support.Ktx2Fixture;

/** Real GL admission, pacing and lifetime checks. Readbacks are outside measured maintenance. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.textures.TextureData)
@:access(gxe.assets._internal.ResidencyCoordinator)
class CompressedResidencyGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var results:Array<Dynamic>=[],errors:Array<String>=[],checks=0;
		for(levels in [1,4,5])for(srgb in [false,true]) {
			var result=runCase(runtime,levels,srgb);results.push(result);checks+=result.assertions;
			for(error in (cast result.errors:Array<String>))errors.push(error);
		}
		return {success:errors.length==0,assertions:checks,errors:errors,cases:results};
	}
	static function runCase(runtime:GraphaxeRuntime,levels:Int,srgb:Bool):Dynamic {
		var gl:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		var checks=0,errors:Array<String>=[],before=0,after=0,largestStep=0;
		function check(value:Bool,label:String):Void {checks++;if(!value)throw label;}
		var options=new AssetResidencyOptions();options.minimumAgeSeconds=0;options.minimumUsedFrames=2;
		options.maintenanceMilliseconds=100;options.maxPromotionBytesPerFrame=256;options.adaptiveUploadBudget=false;options.migrationEnabled=false;
		var manager=new ResidencyCoordinator(options),painter=new Painter(),root=new Sprite();painter.textureUsageObserver=manager;
		var count=gl.getMaxBatchTextureSlots()+4,height=Std.int(Math.ceil(count/8))*16;
		var target=runtime.createRenderTexture(128,height,true,false,1),sources:Array<Texture>=[],authored:Array<TextureArrayFamily>=[];
		var reference:gx.display.BitmapData=null;
		var now=0.0,layerBytes=0;
		function draw():Int {
			var stats=painter.renderToTarget(root,gl,target.renderTarget,128,height,new Matrix(),1,0x193547,1,true);
			check(GL.getError()==GL.NO_ERROR,"compressed residency draw has no GL errors");return stats.drawCalls;
		}
		function compare():Void {
			var actual=gl.captureRenderTarget(target.renderTarget);
			for(y in 0...height)for(x in 0...128) {
				checks++;
				if(actual.getPixel32(x,y)!=reference.getPixel32(x,y))throw "compressed pixel mismatch at "+x+","+y+" expected="+StringTools.hex(reference.getPixel32(x,y))+" actual="+StringTools.hex(actual.getPixel32(x,y))+" time="+now;
			}
			actual.dispose();
		}
		function step():Void {
			now+=.02;manager.advance(now,gl.supportsTextureArrays(),gl.getMaxTextureSize(),gl,gl,gl);
			largestStep=Std.int(Math.max(largestStep,manager.stats.lastPreparedUploadBytes));
			check(manager.stats.lastPreparedUploadBytes<=256 && manager.stats.lastCpuCopyBytes==0,"compressed work obeys byte quota with no atlas CPU copy");
		}
		try {
			for(i in 0...count) {
				var source=Texture.fromKtx2Bytes(Ktx2Fixture.bc7Colors(16,16,levels,srgb,i%3));sources.push(source);
				check(gl.supportsCompressedTextureArray(source.data),"native BPTC array support available");
				if(srgb) {var family=new TextureArrayFamily("compressed-authored-"+i);family.addTexture(source);source.data.allowFamilyPlacement=true;authored.push(family);}
				var image=new Image(source);image.x=(i%8)*16;image.y=Std.int(i/8)*16;
				image.textureSmoothing=gx.textures.TextureSmoothing.BILINEAR;root.addChild(image);
			}
			layerBytes=TexturePayloadSnapshot.storageBytes(sources[0].data);
			step();before=draw();reference=gl.captureRenderTarget(target.renderTarget);
			check(reference.getPixel32(0,0)!=0xFF193547,"reference contains actual compressed ship/icon pixels");
			for(i in 0...160) {
				step();after=draw();compare();
				if(manager.stats.promoted==count)break;
			}
			check(manager.stats.promoted==count && after<before && after==1,"witnessed pressure promotes compressed icons to one draw");
			check(manager.stats.residentBytes==layerBytes*count,"managed reservation counts compressed mips exactly");
			var family=sources[0].data.placement.backing.data.arrayFamily;
			check(gl.getTextureArrayMemoryBytes(family)==layerBytes*count,"GPU ledger counts compressed mips exactly");
			for(i in 0...count) {
				check(sources[i].data.placement.valid && sources[i].data.placement.backing.data.pixels==null,"complete compressed placement with no decoded RGBA");
				check(sources[i].data.placement.backing.data.compressed==sources[i].data.compressed,"replicas borrow original compressed bytes");
				check(!srgb ? sources[i].data.arrayFamily==null : sources[i].data.arrayFamily==authored[i],"authored membership unchanged");
			}
			var memory=manager.inspectMemory(gl);check(memory.managedCpuBytes==0,"compressed borrowing adds no duplicate CPU block payload");
			// A source revision is visible immediately as fallback, without running maintenance.
			sources[1].data.__markContentUpdated();check(!sources[1].data.placement.valid,"stale compressed placement declines before maintenance");draw();compare();
			step();check(sources[1].data.placement==null && manager.stats.pendingRefreshes==0,"compressed edits do not enter RGBA refresh transport");draw();compare();
			// Close this controlled generation, then recover a complete cohort without the stale member.
			manager.close();draw();compare();
			for(source in sources)check(!source.data.disposed,"closing manager never disposes source");
			for(source in sources)source.data.automaticBatching=true;
			options.requireBatchBenefitEvidence=false;options.minimumUsedFrames=1;options.migrationEnabled=false;
			manager=new ResidencyCoordinator(options);painter.textureUsageObserver=manager;
			for(i in 0...160){step();draw();if(manager.stats.promoted==count)break;}
			check(manager.stats.promoted==count,"controlled recovery baseline fully prepared");
			gl.invalidate();step();check(manager.stats.promoted==0,"generation loss retires compressed backing before next draw");draw();compare();
			for(i in 0...160){step();draw();compare();if(manager.stats.promoted==count)break;}
			check(manager.stats.promoted==count && manager.stats.contextResets==1,"compressed recovery reuses paced admission");
			// Keep two members of one complete cohort; compaction must preserve the authored mip chain.
			for(i in 2...count)sources[i].data.automaticBatching=false;step();
			options.migrationEnabled=true;options.minimumCompactionBytes=1;options.minimumMigrationAgeSeconds=0;options.migrationIntervalSeconds=.01;
			var oldBytes=manager.stats.residentBytes;
			for(i in 0...80){step();draw();compare();if(manager.stats.migrations>0)break;}
			check(manager.stats.migrations>0 && manager.stats.residentBytes==layerBytes*2,"real compressed compaction releases sparse generation");
			check(manager.stats.peakReservedBytes>=oldBytes+layerBytes*2,"compaction includes old/new compressed overlap");
			check(sources[0].data.placement.backing.data.compressed.levels.length==levels,"compaction retains all authored mips");
			manager.close();draw();compare();
		}
		catch(error:Dynamic)errors.push("levels="+levels+",srgb="+srgb+": "+Std.string(error));
		manager.close();root.dispose();for(family in authored)family.dispose();for(source in sources)source.dispose();
		if(reference!=null)reference.dispose();target.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,levels:levels,srgb:srgb,beforeDraws:before,afterDraws:after,
			layerBytes:layerBytes,largestUploadStep:largestStep};
	}
}
