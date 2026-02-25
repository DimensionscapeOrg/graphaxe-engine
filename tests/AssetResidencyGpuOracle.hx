package;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import lime.graphics.opengl.GL;

/** Real-device pixels and batching, isolated from live engine resources. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets._internal.ResidencyCoordinator)
class AssetResidencyGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if (runtime.isRenderScopeActive()) throw "Residency GPU oracle must run outside rendering";
		var checks = 0, errors:Array<String> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 15) errors.push(label); }
		var context = runtime.context, painter = new Painter(), root = new Sprite();
		var target = runtime.createRenderTexture(64,64,true,false,1);
		var opts = new AssetResidencyOptions(); opts.minimumAgeSeconds=0; opts.minimumUsedFrames=2; opts.maintenanceMilliseconds=100;
		opts.requireBatchBenefitEvidence=false;opts.promotionMode=Immediate;
		var manager = new ResidencyCoordinator(opts); painter.textureUsageObserver=manager;
		var textures = [for (i in 0...64) Texture.fromColor(8,8,(i*352971+0x123456)&0xFFFFFF, .8)];
		for (i in 0...64) {
			var image=new Image(textures[i]); image.x=i%8*8; image.y=Std.int(i/8)*8;
			image.textureSmoothing=TextureSmoothing.NONE; root.addChild(image);
		}
		function draw():Int {
			var stats=painter.renderToTarget(root,context,target.renderTarget,64,64,new Matrix(),1,0x101010,1,true);
			check(GL.getError()==GL.NO_ERROR,"GL error"); return stats.drawCalls;
		}
		var before=0, after=0, bytes=0;
		try {
			manager.advance(0,context.supportsTextureArrays(),context.getMaxTextureSize(),cast context,cast context,cast context); before=draw();
			var reference=context.captureRenderTarget(target.renderTarget);
			manager.advance(.1,context.supportsTextureArrays(),context.getMaxTextureSize(),cast context,cast context,cast context); draw();
			manager.advance(.2,context.supportsTextureArrays(),context.getMaxTextureSize(),cast context,cast context,cast context);
			var gl:gx._internal.lime.rendering.GLRenderContext=cast context;
			var family=textures[0].data.placement.backing.data.arrayFamily,preparedHandle=@:privateAccess gl.textureArrayHandles.get(family);
			after=draw();bytes=manager.stats.lastPromotionBytes;
			check((@:privateAccess gl.textureUploadCount)==0 && (@:privateAccess gl.textureArrayHandles.get(family))==preparedHandle,"First promoted draw reuses storage and performs no deferred full upload");
			check(manager.stats.promoted==64,"All warmed compatible textures promoted");
			check(manager.stats.families==1,"One cohort avoids partial array/standalone fragmentation");
			check(after<before,"Actual submissions decrease: "+before+" to "+after);
			var optimized=context.captureRenderTarget(target.renderTarget);
			for (y in 0...64) for (x in 0...64) check(reference.getPixel32(x,y)==optimized.getPixel32(x,y),"Promotion pixel "+x+","+y);
			optimized.dispose();
			textures[17].data.automaticBatching=false; manager.advance(.3,true,context.getMaxTextureSize(),cast context,cast context,cast context); draw();
			check((@:privateAccess gl.textureArrayHandles.get(family))==preparedHandle && gl.getTextureUploadCount()<=1,
				"Retiring one alias keeps the prepared peer handle; at most its original fallback uploads (sameHandle="+((@:privateAccess gl.textureArrayHandles.get(family))==preparedHandle)+", uploads="+gl.getTextureUploadCount()+", layers="+family.layerCount+")");
			check(textures[17].data.arrayFamily==null,"Opt-out returns standalone");
			optimized=context.captureRenderTarget(target.renderTarget);
			for (y in 0...64) for (x in 0...64) check(reference.getPixel32(x,y)==optimized.getPixel32(x,y),"Opt-out pixel "+x+","+y);
			optimized.dispose();
			manager.memoryPressureBytes=0;manager.advance(.4,true,context.getMaxTextureSize(),cast context,cast context,cast context);draw();
			check(manager.stats.residentBytes==0 && manager.stats.pressureEvictions==1,"Pressure releases live managed family");
			optimized=context.captureRenderTarget(target.renderTarget);
			for(y in 0...64)for(x in 0...64)check(reference.getPixel32(x,y)==optimized.getPixel32(x,y),"Pressure source fallback pixel");
			optimized.dispose();
			manager.close(); draw();
			optimized=context.captureRenderTarget(target.renderTarget);
			for (y in 0...64) for (x in 0...64) check(reference.getPixel32(x,y)==optimized.getPixel32(x,y),"Release pixel "+x+","+y);
			check(!textures[0].data.disposed && textures[0].data.arrayFamily==null,"Ownership retained");
			optimized.dispose(); reference.dispose();
		} catch (error:Dynamic) errors.push(Std.string(error));
		manager.close(); root.dispose(); for (texture in textures) texture.dispose(); target.dispose(); runtime.invalidateRenderStateCache();
		var tree=runTree(runtime);
		var producers=ProducerResidencyGpuOracle.run(runtime);
		var staged=ProducerResidencyGpuOracle.run(runtime,true);
		var benefit=ResidencyBenefitGpuOracle.run(runtime);
		var cost=ResidencyBenefitGpuOracle.runCost(runtime);
		var refresh=AssetRefreshGpuOracle.run(runtime);
		var migration=AssetMigrationGpuOracle.run(runtime);
		var producerTrees=ProducerTreeGpuOracle.run(runtime);
		var sourcePackets=SourceLocalPacketGpuOracle.run(runtime);
		var producerAdmission=ProducerTreeGpuOracle.run(runtime,true);
		var sourceSampling=SourceSamplingGpuOracle.run(runtime);
		var capabilityCost=CapabilityCostGpuOracle.run(runtime);
		var memory=TextureMemoryGpuOracle.run(runtime);
		return {success:errors.length==0 && tree.success && producers.success && staged.success && benefit.success && cost.success && refresh.success && migration.success && producerTrees.success && sourcePackets.success && producerAdmission.success && sourceSampling.success && capabilityCost.success && memory.success,assertions:checks+tree.assertions+producers.assertions+staged.assertions+benefit.assertions+cost.assertions+refresh.assertions+migration.assertions+producerTrees.assertions+sourcePackets.assertions+producerAdmission.assertions+sourceSampling.assertions+capabilityCost.assertions+memory.assertions,
			errors:errors.concat(tree.errors).concat(producers.errors).concat(staged.errors).concat(benefit.errors).concat(cost.errors).concat(refresh.errors).concat(migration.errors).concat(producerTrees.errors).concat(sourcePackets.errors).concat(producerAdmission.errors).concat(sourceSampling.errors).concat(capabilityCost.errors).concat(memory.errors),beforeDraws:before,afterDraws:after,promotionBytes:bytes,tree:tree,producers:producers,staged:staged,benefit:benefit,cost:cost,refresh:refresh,migration:migration,producerTrees:producerTrees,sourcePackets:sourcePackets,producerAdmission:producerAdmission,sourceSampling:sourceSampling,capabilityCost:capabilityCost,memory:memory};
	}
	static function runTree(runtime:GraphaxeRuntime):Dynamic {
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void { checks++; if(!ok && errors.length<15)errors.push(label); }
		var context=runtime.context,painter=new Painter(),root=new Sprite();
		var target=runtime.createRenderTexture(160,160,true,false,1);
		var opts=new AssetResidencyOptions(); opts.minimumAgeSeconds=0; opts.minimumUsedFrames=2; opts.maintenanceMilliseconds=100;
		opts.requireBatchBenefitEvidence=false;opts.promotionMode=Immediate;
		var manager=new ResidencyCoordinator(opts); painter.textureUsageObserver=manager;
		var textures:Array<Texture>=[],views:Array<Texture>=[], images:Array<Image>=[];
		// Unique source sizes force mixed-size placement. Include rotated/trimmed subtextures
		// and cached packet meshes authored before promotion, with bilinear alpha edges.
		var packets=new gx.display.MeshBatch(); root.addChild(packets);
		for(i in 0...64) {
			var w=3+i%8,h=3+Std.int(i/8), pixels=haxe.io.Bytes.alloc(w*h*4), pma=i%2==0;
			for(y in 0...h)for(x in 0...w) {
				var at=(y*w+x)*4, a=80+(x*11+y*13)%150;
				pixels.set(at,pma ? Std.int(180*a/255) : 180); pixels.set(at+1,pma ? Std.int((30+i*2)*a/255) : 30+i*2);
				pixels.set(at+2,pma ? Std.int(100*a/255) : 100); pixels.set(at+3,a);
			}
			var texture=Texture.fromPixels(w,h,pixels,new gx.textures.TextureOptions(1,false,pma)); textures.push(texture);
			var view=i%3==0 ? Texture.fromTexture(texture,new gx.math.Rectangle(1,1,w-2,h-2),new gx.math.Rectangle(-1,-2,w,h),i%2==0) : texture;
			if(view!=texture)views.push(view);
			var image=new Image(view); image.x=i%8*20+.25; image.y=Std.int(i/8)*20+.5; image.scaleX=1.15; image.scaleY=1.3;
			image.textureSmoothing=TextureSmoothing.BILINEAR; images.push(image);
			if(i<32)packets.addMesh(image,image.transformationMatrix); else root.addChild(image);
		}
		function draw():Int {
			var stats=painter.renderToTarget(root,context,target.renderTarget,160,160,new Matrix(),1,0x101010,1,true);
			check(GL.getError()==GL.NO_ERROR,"Mixed tree GL error"); return stats.drawCalls;
		}
		function compare(reference:gx.display.BitmapData,label:String):Void {
			var optimized=context.captureRenderTarget(target.renderTarget);
			for(y in 0...160)for(x in 0...160) check(reference.getPixel32(x,y)==optimized.getPixel32(x,y),label+" "+x+","+y);
			optimized.dispose();
		}
		var before=0,after=0,pageBytes=0,updateManager:ResidencyCoordinator=null;
		try {
			manager.advance(0,false,context.getMaxTextureSize(),cast context,cast context,cast context); before=draw(); var reference=context.captureRenderTarget(target.renderTarget);
			manager.advance(.1,false,context.getMaxTextureSize(),cast context,cast context,cast context); draw();
			for(step in 2...7) { manager.advance(step*.1,false,context.getMaxTextureSize(),cast context,cast context,cast context); draw(); }
			after=draw(); pageBytes=manager.stats.residentBytes;
			check(manager.stats.promoted>0 && manager.stats.treePages>0,"Mixed sizes promote with array policy disabled");
			check(after<before,"Mixed tree actual submissions decrease: "+before+" to "+after); compare(reference,"Mixed/rotated/cached packet promotion");
			textures[17].data.automaticBatching=false; manager.advance(.8,false,context.getMaxTextureSize(),cast context,cast context,cast context); draw();
			check(textures[17].data.placement==null,"Tree opt-out detaches placement"); compare(reference,"Tree member opt-out");
			manager.memoryPressureBytes=0;
			for(step in 0...8){manager.advance(.9+step*.1,false,context.getMaxTextureSize(),cast context,cast context,cast context);draw();compare(reference,"Tree pressure fallback");}
			check(manager.stats.residentBytes==0 && manager.stats.promoted==0,"Tree pressure converges without original disposal");
			manager.close(); draw(); compare(reference,"Tree release"); reference.dispose();
			// Updated bytes must produce the same result as direct source rendering; no stale
			// page sampling between mutation and the next bounded maintenance pass.
			updateManager=new ResidencyCoordinator(opts); painter.textureUsageObserver=updateManager;
			updateManager.advance(0,false,4096,cast context,cast context,cast context); draw(); updateManager.advance(.1,false,4096,cast context,cast context,cast context); draw();
			for(step in 2...7) { updateManager.advance(step*.1,false,4096,cast context,cast context,cast context); draw(); }
			var changed:gx.textures.TextureData=null;
			for(texture in textures) if(texture.data.placement!=null && texture.data.placement.valid) { changed=texture.data; break; }
			check(changed!=null,"Update oracle actually exercises a promoted source");
			if(changed==null) throw "No packed source available for update oracle";
			@:privateAccess changed.__updatePixelRegion(1,1,1,1,haxe.io.Bytes.ofHex("10304080"));
			draw(); var updated=context.captureRenderTarget(target.renderTarget);
			updateManager.advance(.9,false,4096,cast context,cast context,cast context); draw(); compare(updated,"Tree source update");
			updateManager.close(); draw(); compare(updated,"Updated source after release"); updated.dispose();
		} catch(error:Dynamic) errors.push(Std.string(error));
		if(updateManager!=null)updateManager.close();
		manager.close(); painter.textureUsageObserver=null; root.dispose(); for(image in images)image.dispose();
		for(view in views)view.dispose(); for(texture in textures)texture.dispose(); target.dispose(); runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,beforeDraws:before,afterDraws:after,managedPageBytes:pageBytes};
	}
}
