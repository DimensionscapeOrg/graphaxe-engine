package;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

/** Separate context adapter on the same device, no live engine context invalidation. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.textures.TextureData)
@:access(gxe.assets._internal.ResidencyCoordinator)
class TextureMemoryGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<15)errors.push(label);}
		var gl=new GLRenderContext(),painter=new Painter(),root=new Sprite();
		var source=Texture.fromColor(8,8,0xAA3355),peer=Texture.fromColor(8,8,0x33AA55);
		var resize=Texture.fromColor(8,8,0x3355AA),mip=Texture.fromColor(8,4,0xFFFFFF,1,new TextureOptions(1,true));
		var family=new TextureArrayFamily("memory-authored"),peerFamily=new TextureArrayFamily("memory-authored-peer"),staged=new TextureArrayFamily("memory-staged");
		var stagedA=Texture.fromColor(8,8,0),stagedB=Texture.fromColor(8,8,1);
		var target=runtime.createRenderTexture(32,32,true,false,1),msaa=runtime.createRenderTexture(16,16,true,true,1,4);
		var options=new AssetResidencyOptions();options.minimumAgeSeconds=0;options.minimumUsedFrames=2;
		options.maintenanceMilliseconds=100;options.requireBatchBenefitEvidence=false;options.promotionMode=Immediate;
		var manager=new ResidencyCoordinator(options);painter.textureUsageObserver=manager;
		var pacedOptions=new AssetResidencyOptions();pacedOptions.minimumAgeSeconds=0;pacedOptions.minimumUsedFrames=1;
		pacedOptions.maintenanceMilliseconds=100;pacedOptions.requireBatchBenefitEvidence=false;
		var paced=new ResidencyCoordinator(pacedOptions);
		var treeOptions=new AssetResidencyOptions();treeOptions.minimumAgeSeconds=0;treeOptions.minimumUsedFrames=1;
		treeOptions.maintenanceMilliseconds=100;treeOptions.requireBatchBenefitEvidence=false;treeOptions.promotionMode=Immediate;
		treeOptions.minimumTreeOccupancy=.1;var treeManager=new ResidencyCoordinator(treeOptions);
		var finalMemory:gx.rendering.TextureMemoryStats=null;
		try {
			check(gl.getTextureMemoryStats().totalBytes==0,"Inspection does not initialize or upload");
			gl.prepareTexture(resize);check(gl.getTextureDataMemoryBytes(resize.data)==256,"Original allocation recorded");
			resize.data.__replacePixels(16,8,haxe.io.Bytes.alloc(512),true);
			check(gl.getTextureDataMemoryBytes(resize.data)==256,"Query reports old storage until reupload");
			gl.prepareTexture(resize);check(gl.getTextureDataMemoryBytes(resize.data)==512,"Resize replaces recorded size");
			resize.data.__replacePixels(4,4,haxe.io.Bytes.alloc(64),true);resize.dispose();
			check(gl.getTextureMemoryStats().texture2DBytes==0,"Release subtracts allocated size, not current source dimensions");
			gl.prepareTexture(mip);check(gl.getTextureDataMemoryBytes(mip.data)==172,"Exact rectangular mip chain: 128+32+8+4");mip.dispose();
			gl.prepareTexture(msaa);var samples=gl.ensureRenderTarget(msaa.renderTarget).sampleCount;
			check(gl.getTextureDataMemoryBytes(msaa.data)==1024+(samples>1 ? 2048*samples : 1024),"Resolved MSAA sample count and depth storage");
			msaa.dispose();check(gl.getTextureMemoryStats().renderTargetBytes==0,"Attachments released once");
			family.addTexture(source);peerFamily.addTexture(peer);source.data.allowFamilyPlacement=peer.data.allowFamilyPlacement=true;
			root.addChild(new Image(source));var second=new Image(peer);second.x=12;root.addChild(second);
			gl.prepareTexture(source);gl.prepareTexture(peer);
			function draw():Void {painter.renderToTarget(root,gl,target.renderTarget,32,32,new Matrix(),1,0,1,true);}
			manager.advance(0,true,4096,gl,gl,gl);draw();
			check(gl.getTextureArrayMemoryBytes(family)+gl.getTextureArrayMemoryBytes(peerFamily)==512,"Authored array storage coexists with source 2D copies");
			manager.advance(.1,true,4096,gl,gl,gl);draw();
			manager.advance(.2,true,4096,gl,gl,gl);draw();
			var memory=manager.inspectMemory(gl);
			check(memory.originalGpuBytes==1024 && memory.managedGpuBytes==512,"Original and promoted copies distinguished");
			check(memory.sourceCpuBytes==512 && memory.managedCpuBytes==0,"Borrowed replica pixels are not copied CPU buffers");
			check(memory.reservedManagedBytes==512 && memory.reservedTemporaryBytes==0,"Published reservation accounting");
			staged.addTexture(stagedA);staged.addTexture(stagedB);
			var step=gl.prepareTextureArray(staged,256);
			check(!step.complete && step.allocatedBytes==512 && gl.getTextureArrayMemoryBytes(staged)==512,"Allocation-only preparation counted before upload");
			var allocated=gl.getTextureMemoryStats().allocatedBytes;gl.prepareTextureArray(staged,32);
			check(gl.getTextureMemoryStats().allocatedBytes==allocated,"Partial uploads do not allocate again");
			gl.cancelTextureArrayPreparation(staged);check(gl.getTextureArrayMemoryBytes(staged)==0,"Cancellation removes staged storage");
			staged.dispose();paced.observeTexture(stagedA);paced.observeTexture(stagedB);
			paced.advance(0,true,4096,gl,gl,gl);
			var prepared=paced.inspectMemory(gl);
			check(prepared.reservedManagedBytes==512 && prepared.reservedTemporaryBytes==512 && prepared.managedGpuBytes==0,"Reservation precedes GPU allocation");
			for(i in 1...8) {
				paced.advance(i*.01,true,4096,gl,gl,gl);prepared=paced.inspectMemory(gl);
				if(prepared.pendingManagedGpuBytes>0)break;
			}
			check(prepared.pendingManagedGpuBytes==512 && prepared.managedGpuBytes==512 && prepared.reservedTemporaryBytes==512,"Pending actual allocation is a subset, not added twice");
			paced.memoryPressureBytes=0;paced.advance(.2,true,4096,gl,gl,gl);prepared=paced.inspectMemory(gl);
			check(prepared.managedGpuBytes==0 && prepared.reservedManagedBytes==0 && prepared.peakReservedManagedBytes==512,"Cancellation clears live/reserved bytes and retains reservation peak");
			treeManager.observeTexture(stagedA);treeManager.observeTexture(stagedB);treeManager.advance(0,false,4096,gl,gl,gl);
			var packed=treeManager.inspectMemory(gl);
			check(packed.sourceCpuBytes==512 && packed.managedCpuBytes==4096 && packed.managedGpuBytes==4096 && packed.reservedManagedBytes==4096,"Tree page owns additional CPU/GPU storage, including empty texels");
			treeManager.close();check(treeManager.inspectMemory(gl).managedGpuBytes==0,"Tree release clears managed accounting");
			var before=gl.getTextureMemoryStats(),reference=gl.captureRenderTarget(target.renderTarget);
			var generation=gl.getTextureGeneration();
			gl.invalidate();memory=manager.inspectMemory(gl);
			check(gl.getTextureGeneration()==generation+1,"Allocation-free context signal advances on invalidation");
			check(memory.context.totalBytes==0 && memory.context.generation==before.generation+1,"Context invalidation clears actual allocations and advances generation");
			check(memory.managedGpuBytes==0 && memory.originalGpuBytes==0 && memory.reservedManagedBytes==512,"Reservations survive without pretending lost GPU storage remains allocated");
			check(!gl.textureArrayHandles.keys().hasNext(),"No stale array handles after context invalidation");
			options.promotionMode=Paced;options.maxPromotionBytesPerFrame=32;
			manager.beforeRender(gl);draw();
			check(manager.stats.contextResets==1 && manager.stats.promoted==0 && source.data.placement==null,"Lost managed backing falls back before any lazy cohort upload");
			for(i in 0...40) {
				manager.beforeRender(gl);draw();var recovered=gl.captureRenderTarget(target.renderTarget);
				check(manager.stats.lastPromotionBytes<=32,"Native recovery respects shared per-pass upload quota");
				check((source.data.placement==null)==(peer.data.placement==null),"Native recovery publication is atomic");
				for(y in 0...32)for(x in 0...32)check(reference.getPixel32(x,y)==recovered.getPixel32(x,y),"Pixels unchanged during staged recovery");
				recovered.dispose();if(manager.stats.promoted==2)break;
			}
			check(manager.stats.promoted==2 && source.data.placement.valid,"Native managed recovery completes");
			reference.dispose();
			check(manager.inspectMemory(gl).managedGpuBytes==512,"Recovered promoted storage counted exactly once");
			manager.close();family.dispose();peerFamily.dispose();
			check(gl.getTextureMemoryStats().textureArrayBytes==0,"Managed and authored arrays retired independently");
		} catch(error:Dynamic)errors.push(Std.string(error));
		manager.close();paced.close();treeManager.close();root.dispose();family.dispose();peerFamily.dispose();staged.dispose();
		for(texture in [source,peer,resize,mip,stagedA,stagedB])texture.dispose();target.dispose();msaa.dispose();
		finalMemory=gl.getTextureMemoryStats();
		check(finalMemory.totalBytes==0 && finalMemory.allocatedBytes==finalMemory.releasedBytes,"All tracked allocations released, including recovery");
		check(lime.graphics.opengl.GL.getError()==lime.graphics.opengl.GL.NO_ERROR,"Memory oracle GL error");
		gl.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,memory:finalMemory};
	}
}
