package;

import gx.display.Sprite;
import gx.display.Image;
import gx.math.Matrix;
import gx.runtime.GraphaxeRuntime;
import gx.rendering.BatchShaderVariant;
import gx.rendering.TextureBatchMode;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidency;
import lime.graphics.opengl.GL;

/** Exact native program reuse, state guards, metadata queries and pixels. Not GPU timing. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.assets.AssetResidency)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gxe.assets._internal.ResidencyCoordinator)
class BatchShaderWarmupGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "Batch shader oracle requires a safe boundary";
		// Cold-program assertions need their own caches and observed-variant history,
		// not a guessed capacity that a previous host workload may already have used.
		var previousCurrent=GraphaxeRuntime.current,host:gx._internal.lime.rendering.GLRenderContext=cast runtime.context;
		var owner=gxe.assets._internal.ResidencyCoordinator.runtimes.get(runtime);
		var textureObserver=runtime.painter.textureUsageObserver,workObserver=runtime.workObserver;
		var generation=host.getTextureGeneration(),compilations=host.shaderProgramCompilations;
		var app=lime.app.Application.current,gl=new gx._internal.lime.rendering.GLRenderContext(app!=null ? app.window : null);
		var fixture:GraphaxeRuntime=null;
		function close():Void {
			if(fixture!=null)fixture.dispose();gl.dispose();
			GraphaxeRuntime.__setCurrentRuntime(previousCurrent);runtime.invalidateRenderStateCache();
		}
		var result:Dynamic;
		try {
			fixture=new GraphaxeRuntime(new gx.GraphaxeConfig(96,96),function()return new Sprite(),gl);
			gl.getMaxBatchTextureSlots();
			result=runIsolated(fixture);
		} catch(error:Dynamic) {close();throw error;}
		close();
		function check(ok:Bool,label:String):Void {result.assertions++;if(!ok)result.errors.push(label);}
		check(GraphaxeRuntime.current==previousCurrent,"Isolated fixture restores the current runtime");
		check(host.getTextureGeneration()==generation && host.shaderProgramCompilations==compilations,"Cold checks do not reset or compile host programs");
		check(gxe.assets._internal.ResidencyCoordinator.runtimes.get(runtime)==owner && runtime.painter.textureUsageObserver==textureObserver && runtime.workObserver==workObserver,"Isolated fixture retains host coordinator and observers");
		result.success=result.errors.length==0;return result;
	}
	static function runIsolated(runtime:GraphaxeRuntime):Dynamic {
		var checks=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<16)errors.push(label);}
		var context=runtime.context,gl:gx._internal.lime.rendering.GLRenderContext=cast context;
		var api:gx.rendering.IBatchShaderPreparationContext=cast context,facade=new AssetResidency();facade.attach(runtime);
		var variants=[new BatchShaderVariant(MULTI_SAMPLER,3),new BatchShaderVariant(MULTI_ARRAY_SAMPLER,3),new BatchShaderVariant(TEXTURE_ARRAY),new BatchShaderVariant(SINGLE,1,true)];
		var job=facade.requestBatchShaders(variants.concat([new BatchShaderVariant(MULTI_SAMPLER,3)]));
		var target=runtime.createRenderTexture(96,96,true,false,1),sources:Array<Texture>=[],families:Array<TextureArrayFamily>=[];
		var roots=[new Sprite(),new Sprite(),new Sprite()],previous=api.batchShaderObserver;
		var observer=new BatchShaderProbe(previous);api.batchShaderObserver=observer;
		try {
			check(context.getMaxBatchTextureSlots()>=9 && context.supportsTextureArrays(),"Fixture supports nine slots and arrays for distinct cold-capacity checks");
			for(i in 0...3) {
				var texture=Texture.fromColor(24,24,0x315577+i*0x1930);sources.push(texture);
				var image=new Image(texture);image.x=i*28;roots[0].addChild(image);
				texture=Texture.fromColor(24,24,0x537733+i*0x1820);sources.push(texture);
				var family=new TextureArrayFamily("batch-shader-oracle-"+i);family.addTexture(texture);families.push(family);
				image=new Image(texture);image.x=i*28;roots[1].addChild(image);
				if(i==0)for(j in 0...2){image=new Image(texture);image.x=j*28;roots[2].addChild(image);}
			}
			roots[0].addChild(new gx.display.Quad(10,10,0xFFFFFF));
			check(job.variantCount==4,"Public request deduplicates exact variants including fast-quad transport");
			var before=gl.shaderProgramCompilations,uploads=context.getTextureUploadCount();
			for(_ in 0...100)for(variant in variants){api.supportsBatchShader(variant);api.isBatchShaderReady(variant);}
			check(gl.shaderProgramCompilations==before && context.getTextureUploadCount()==uploads,"Metadata queries compile and upload nothing");
			var cold=0;for(variant in variants)if(!api.isBatchShaderReady(variant))cold++;
			check(job.prepare(1)<=1,"Loading path prepares at most one missing variant");
			job.prepare(3);check(job.ready,"All exact native variants ready before reveal");
			check(gl.shaderProgramCompilations-before==cold && observer.compilations+observer.fastQuadCompilations==cold,"Declared preparation uses the normal native program caches");
			check(context.getTextureUploadCount()==uploads && observer.uses==0,"Loading preparation draws nothing and uploads no source textures");
			var capacity=gx.rendering._internal.SamplerProgramCapacity.resolve(3,gl.maxBatchTextureSlots);
			check(GL.getProgramParameter(gl.multiSamplerPrograms.get(capacity).program,GL.ATTACHED_SHADERS)==0,"Linked programs do not retain compile-source shader objects");
			before=gl.shaderProgramCompilations;
			for(index in 0...roots.length) {
				runtime.renderToTexture(target,roots[index],new Matrix(),1,true,0x112233,1);
				var actual=context.captureRenderTarget(target.renderTarget);
				var count=index==2 ? 2 : 3;
				for(i in 0...count)check(actual.getPixel32(i*28+12,12)==(0xFF000000 | (index==0 ? 0x315577+i*0x1930 : 0x537733+(index==2 ? 0 : i)*0x1820)),"Prepared rendering preserves source colors");
				check(actual.getPixel32(90,90)==0xFF112233,"Prepared rendering preserves background");actual.dispose();
			}
			var fastQuad=new gx.display.Quad(10,10,0xFFFFFF),fastQuadMatrix=new Matrix();
			context.beginFrame(new gx.runtime.Viewport(0,0,96,96),new Matrix(),0,1,false,target.renderTarget);
			var fastQuadDrew=gl.drawFastQuadMesh(fastQuad,fastQuadMatrix,1);context.endFrame();
			check(gl.shaderProgramCompilations==before && observer.uses>0 && observer.fastQuadUses>0,"Batched and fast-quad draws reuse prepared programs without compile/link totalDelta="+(gl.shaderProgramCompilations-before)+" batchUses="+observer.uses+" fastQuadUses="+observer.fastQuadUses);
			check(fastQuadDrew,"Prepared fast-quad transport accepts a compatible native quad");fastQuad.dispose();
			context.beginFrame(new gx.runtime.Viewport(0,0,96,96),new Matrix(),0,1,false,target.renderTarget);
			var rejected=false;
			try job.prepare()catch(_:gx.errors.StateError)rejected=true;
			check(rejected,"Ticket refuses preparation inside active rendering");
			rejected=false;try api.prepareBatchShader(variants[0])catch(_:gx.errors.StateError)rejected=true;
			check(rejected,"GX capability also refuses active-scope preparation");context.endFrame();
			context.invalidate();check(!job.ready,"Generation invalidation removes old readiness");
			context.getMaxBatchTextureSlots();job.prepare(3);check(job.ready,"Exact requests rebuild under the new generation");
			before=gl.shaderProgramCompilations;job.prepare(3);check(gl.shaderProgramCompilations==before,"Repeated preparation creates no duplicate programs");
			facade.enabled=false;check(job.ready && job.prepare()==0,"Engine opt-out preserves explicit loading/readiness without deleting programs");
			job.dispose();check(!job.ready && !job.backgroundScheduled,"Disposal cancels a ticket, not context programs");
			check(api.isBatchShaderReady(variants[0]),"Ticket disposal does not own the compiled program");
			queuedChecks(runtime,gl,check);
			check(GL.getError()==GL.NO_ERROR,"Preparation, recovery and rendering leave no GL error");
		} catch(error:Dynamic)errors.push(Std.string(error));
		if(context.isFrameActive())context.endFrame();
		if(api.batchShaderObserver==observer)api.batchShaderObserver=previous;
		job.dispose();facade.detach();for(root in roots)root.dispose();for(source in sources)source.dispose();for(family in families)family.dispose();target.dispose();
		runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,observedUses:observer.uses,observedCompilations:observer.compilations,
			observedFastQuadUses:observer.fastQuadUses,observedFastQuadCompilations:observer.fastQuadCompilations};
	}
	static function queuedChecks(runtime:GraphaxeRuntime,gl:gx._internal.lime.rendering.GLRenderContext,check:Bool->String->Void):Void {
		var facade=new AssetResidency();facade.attach(runtime);
		var owner=gxe.assets._internal.ResidencyCoordinator.runtimes.get(runtime),options=owner.options;
		// Earlier scenes may have contributed cold recovery variants. Make those ready
		// before measuring this request's per-pass count; do not assume an empty engine.
		if(owner.observedBatchShaders!=null)owner.observedBatchShaders.prepare(options.maxBatchShaderVariants);
		var savedBudget=options.maintenanceMilliseconds,savedHeadroom=options.frameHeadroomBudget,savedEnabled=options.shaderWarmupEnabled;
		var savedPressure=owner.memoryPressureBytes,savedResume=owner.resumeAfter;
		options.maintenanceMilliseconds=Math.max(200,owner.shaderWarmup.estimatedMilliseconds*2+1);options.frameHeadroomBudget=false;options.shaderWarmupEnabled=true;
		var requested=[new BatchShaderVariant(MULTI_SAMPLER,7),new BatchShaderVariant(MULTI_ARRAY_SAMPLER,7)];
		var ticket=facade.requestBatchShaders(requested);
		var blocked:gxe.assets.BatchShaderWarmup=null;
		function advance(now:Float):Void owner.advance(now,runtime.supportsTextureArrays(),runtime.context.getMaxTextureSize(),cast runtime.context,cast runtime.context,cast runtime.context);
		try {
			var cold=0;for(variant in requested)if(!gl.isBatchShaderReady(variant))cold++;
			var before=gl.batchShaderCompilations;advance(gx.utils.TimeTools.nowSeconds());
			check(ticket.backgroundScheduled && gl.batchShaderCompilations-before==Std.int(Math.min(1,cold)),"Declared need prepares at most one missing native variant through shared maintenance");
			cold=Std.int(Math.max(0,cold-1));
			// Explicit diagnostic loading allowance, including the measured first compile.
			options.maintenanceMilliseconds=Math.max(options.maintenanceMilliseconds,owner.shaderWarmup.estimatedMilliseconds*2+1);
			before=gl.batchShaderCompilations;advance(gx.utils.TimeTools.nowSeconds());
			check(ticket.ready && gl.batchShaderCompilations-before==Std.int(Math.min(1,cold)),"Next maintenance pass prepares only a still-missing variant");
			// Seven and eight now share one program. Choose the next capacity so
			// pressure/opt-out checks still exercise genuinely cold work.
			blocked=facade.requestBatchShaders([new BatchShaderVariant(MULTI_SAMPLER,9)]);
			owner.memoryPressureBytes=0;before=gl.batchShaderCompilations;advance(gx.utils.TimeTools.nowSeconds());
			check(!blocked.ready && gl.batchShaderCompilations==before,"Declared shader need still respects memory pressure");
			owner.memoryPressureBytes=null;options.shaderWarmupEnabled=false;
			advance(gx.utils.TimeTools.nowSeconds()+options.preparationRetrySeconds+.01);
			check(!blocked.ready && !blocked.backgroundScheduled && gl.batchShaderCompilations==before,"Engine shader opt-out suppresses and unschedules declared work");
			check(blocked.prepare()==1 && blocked.ready,"Controlled loading remains available with automatic shader warmup disabled");
		} catch(error:Dynamic) {
			ticket.dispose();if(blocked!=null)blocked.dispose();options.maintenanceMilliseconds=savedBudget;
			options.frameHeadroomBudget=savedHeadroom;options.shaderWarmupEnabled=savedEnabled;owner.memoryPressureBytes=savedPressure;owner.resumeAfter=savedResume;facade.detach();throw error;
		}
		ticket.dispose();if(blocked!=null)blocked.dispose();options.maintenanceMilliseconds=savedBudget;
		options.frameHeadroomBudget=savedHeadroom;options.shaderWarmupEnabled=savedEnabled;owner.memoryPressureBytes=savedPressure;owner.resumeAfter=savedResume;facade.detach();
	}
}

private class BatchShaderProbe implements gx.rendering.IBatchShaderObserver {
	var previous:gx.rendering.IBatchShaderObserver;
	public var uses=0;
	public var compilations=0;
	public var fastQuadUses=0;
	public var fastQuadCompilations=0;
	public function new(previous:gx.rendering.IBatchShaderObserver)this.previous=previous;
	public function batchShaderUsed(mode:TextureBatchMode,samplers:Int):Void {
		uses++;if(previous!=null)previous.batchShaderUsed(mode,samplers);
	}
	public function batchShaderCompiled(mode:TextureBatchMode,samplers:Int,milliseconds:Float):Void {
		compilations++;if(previous!=null)previous.batchShaderCompiled(mode,samplers,milliseconds);
	}
	public function batchFastQuadUsed():Void {fastQuadUses++;if(previous!=null)previous.batchFastQuadUsed();}
	public function batchFastQuadCompiled(milliseconds:Float):Void {fastQuadCompilations++;if(previous!=null)previous.batchFastQuadCompiled(milliseconds);}
}
