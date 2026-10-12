package;

import gx.rendering.BatchShaderVariant;
import gx.rendering.TextureBatchMode;
import gxe.assets.BatchShaderWarmup;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ShaderWarmupQueue;

/** Deterministic metadata, request and pacing checks. No native shader compiler. */
@:access(gxe.assets.BatchShaderWarmup)
@:access(gxe.assets._internal.ResidencyCoordinator)
class BatchShaderWarmupSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var context=new BatchShaderFixture(),current:gx.rendering.IBatchShaderPreparationContext=context;
		var task=new BatchShaderWarmup(function()return current,null,3);
		var a=new BatchShaderVariant(MULTI_SAMPLER,3),b=new BatchShaderVariant(MULTI_ARRAY_SAMPLER,4),c=new BatchShaderVariant(TEXTURE_ARRAY);
		check(task.add(a) && task.add(new BatchShaderVariant(MULTI_SAMPLER,3)) && task.variantCount==1,"Equivalent descriptions deduplicate by transport and count");
		check(task.add(b) && task.add(c) && !task.add(new BatchShaderVariant(SINGLE)),"Variant registrations are bounded");
		check(task.available && !task.ready && task.unsupported.length==0 && context.calls==0,"Readiness queries do not prepare anything");
		check(task.prepare(1)==1 && !task.ready && context.calls==1,"Explicit loading prepares at most one missing variant");
		check(task.prepare(2)==2 && task.ready && context.calls==3,"Explicit program count is respected");
		check(task.prepare(2)==0 && context.calls==3,"Already-ready requests are idempotent");
		context.invalidate();check(!task.ready && task.hasColdShaders(null),"Generation changes invalidate readiness without changing descriptions");
		context.arrays=false;check(task.unsupported.length==2,"Capability loss is reported, not treated as ready");
		check(task.prepare(3)==1 && !task.ready,"Supported peers prepare without granting readiness to unsupported variants");
		context.arrays=true;context.active=true;var rejected=false;
		try task.prepare()catch(_:gx.errors.StateError)rejected=true;
		check(rejected && task.lastError!=null,"Active scope refuses preparation and exposes the failure");context.active=false;
		context.fail=true;rejected=false;try task.prepare()catch(_:Dynamic)rejected=true;
		check(rejected && !task.ready && task.lastError=="Fixture shader failure","Failures do not manufacture readiness");context.fail=false;
		check(task.prepare(3)==2 && task.ready && task.lastError==null,"Controlled explicit retry can recover failed variants");
		var replacement=new BatchShaderFixture();current=replacement;
		check(!task.ready && task.prepare(3)==3 && task.ready,"Changing provider contexts cannot reuse readiness from another context");
		current=null;check(!task.available && !task.ready && !task.canWarmShaders(null) && task.prepare()==0,"Unavailable context is not a successful warmup");current=context;
		task.dispose();check(!task.ready && task.variantCount==0 && !task.canWarmShaders(null),"Disposed tickets release descriptions and cannot schedule");
		rejected=false;try task.prepare()catch(_:gx.errors.StateError)rejected=true;check(rejected,"Disposed tickets cannot prepare");
		for(args in [{mode:TextureBatchMode.SINGLE,count:2},{mode:TextureBatchMode.MULTI_SAMPLER,count:1},
			{mode:TextureBatchMode.MULTI_ARRAY_SAMPLER,count:257},{mode:(cast 99:TextureBatchMode),count:1},
			{mode:TextureBatchMode.MULTI_SAMPLER,count:2,fastQuad:true}]) {
			rejected=false;try new BatchShaderVariant(args.mode,args.count,Reflect.field(args,"fastQuad")==true)catch(_:gx.errors.ArgumentError)rejected=true;
			check(rejected,"Invalid transport/count rejected");
		}
		var regularSingle=new BatchShaderVariant(TextureBatchMode.SINGLE),fastSingle=new BatchShaderVariant(TextureBatchMode.SINGLE,1,true);
		check(regularSingle.key!=fastSingle.key && fastSingle.fastQuad,"Fast-quad shader has an independent exact variant key");
		var options=new AssetResidencyOptions(),clock=0.0,queue=new ShaderWarmupQueue(function()return clock);
		context=new BatchShaderFixture();current=context;task=new BatchShaderWarmup(function()return current,null,3);task.add(a);task.add(b);
		check(queue.observe(task,0,0,1,true),"Declared need can enter the same bounded queue");
		queue.advance(null,0,.001,options,false);check(context.calls==0,"Declared work still honors discretionary opt-out");
		queue.advance(null,0,.00001,options,true);check(context.calls==0,"Declared work still honors the bootstrap time estimate");
		context.onPrepare=function()clock+=.002;
		queue.advance(null,0,.001,options,true);check(context.calls==1,"Declared work skips speculative age gates but performs only one compile");
		queue.advance(null,0,clock+.001,options,true);check(context.calls==1 && queue.deferrals>0,"Measured expensive compilation defers later cold work");
		queue.advance(null,0,clock+.003,options,true);check(context.calls==2 && task.ready,"Larger allowed interval completes the next variant");
		queue.clear();context.invalidate();context.fail=true;queue.observe(task,0,0,1,true);
		queue.advance(null,0,clock+.003,options,true);queue.advance(null,0,clock+.003,options,true);
		check(queue.failures==1 && !task.ready,"Automatic failures do not retry each frame");
		task.dispose();options.maxBatchShaderVariants=0;rejected=false;try options.validate()catch(_:gx.errors.ArgumentError)rejected=true;
		check(rejected,"Invalid request bound rejected");
		observerChecks();
		trace('BatchShaderWarmupSmoke: $checks checks passed');
	}
	static function observerChecks():Void {
		var options=new AssetResidencyOptions(),context=new BatchShaderFixture();
		var owner=new gxe.assets._internal.ResidencyCoordinator(options),previous=new BatchObserverFixture();
		owner.owners=1;context.batchShaderObserver=previous;
		// This metadata-only fixture exercises hook installation, never RenderContext work.
		owner.bindBatchShaderContext(cast context);
		var wrapped=new BatchObserverFixture(context.batchShaderObserver);context.batchShaderObserver=wrapped;
		options.shaderWarmupEnabled=false;owner.bindBatchShaderContext(cast context);
		check(context.batchShaderObserver==wrapped,"Opt-out preserves a later caller override");
		options.shaderWarmupEnabled=true;owner.bindBatchShaderContext(cast context);
		context.batchShaderObserver.batchShaderUsed(MULTI_SAMPLER,3);
		check(wrapped.uses==1 && previous.uses==1 && owner.observedBatchShaders.variantCount==1,"Wrapped hooks forward once after rebind, without recursion");
		context.batchShaderObserver.batchShaderCompiled(MULTI_SAMPLER,3,2);
		check(wrapped.compilations==1 && previous.compilations==1,"Compilation observation preserves the immutable hook chain");
		context.batchShaderObserver.batchFastQuadUsed();
		check(wrapped.fastQuadUses==1 && previous.fastQuadUses==1 && owner.observedBatchShaders.variantCount==2,"Fast-quad usage joins the same bounded recovery request");
		context.batchShaderObserver.batchFastQuadCompiled(1);
		check(wrapped.fastQuadCompilations==1 && previous.fastQuadCompilations==1,"Fast-quad compilation timing preserves the immutable hook chain");
		options.shaderWarmupEnabled=false;owner.bindBatchShaderContext(cast context);
		check(context.batchShaderObserver==wrapped,"Owned hook removal restores the exact previous override");
		context.batchShaderObserver.batchShaderUsed(MULTI_SAMPLER,4);
		check(owner.observedBatchShaders.variantCount==2 && wrapped.uses==2 && previous.uses==2,"Retained inactive hooks cannot update a detached owner");
		for(_ in 0...3) {
			options.shaderWarmupEnabled=true;owner.bindBatchShaderContext(cast context);
			options.shaderWarmupEnabled=false;owner.bindBatchShaderContext(cast context);
		}
		context.batchShaderObserver.batchShaderUsed(MULTI_SAMPLER,4);
		check(wrapped.uses==3 && previous.uses==3,"Repeated opt-out/rebind does not duplicate observer callbacks");
		owner.observedBatchShaders.dispose();context.batchShaderObserver=null;
	}
}

private class BatchObserverFixture implements gx.rendering.IBatchShaderObserver {
	var previous:gx.rendering.IBatchShaderObserver;
	public var uses=0;
	public var compilations=0;
	public var fastQuadUses=0;
	public var fastQuadCompilations=0;
	public function new(?previous:gx.rendering.IBatchShaderObserver)this.previous=previous;
	public function batchShaderUsed(mode:TextureBatchMode,samplers:Int):Void {uses++;if(previous!=null)previous.batchShaderUsed(mode,samplers);}
	public function batchShaderCompiled(mode:TextureBatchMode,samplers:Int,milliseconds:Float):Void {compilations++;if(previous!=null)previous.batchShaderCompiled(mode,samplers,milliseconds);}
	public function batchFastQuadUsed():Void {fastQuadUses++;if(previous!=null)previous.batchFastQuadUsed();}
	public function batchFastQuadCompiled(milliseconds:Float):Void {fastQuadCompilations++;if(previous!=null)previous.batchFastQuadCompiled(milliseconds);}
}

private class BatchShaderFixture implements gx.rendering.IBatchShaderPreparationContext {
	public var batchShaderObserver:gx.rendering.IBatchShaderObserver;
	public var arrays=true;
	public var active=false;
	public var fail=false;
	public var calls=0;
	public var onPrepare:Void->Void;
	var generation=0;
	var ready=new haxe.ds.IntMap<Bool>();
	public function new(){}
	public function getTextureGeneration():Int return generation;
	public function isBatchShaderPreparationAvailable():Bool return true;
	public function invalidate():Void {generation++;ready=new haxe.ds.IntMap();}
	public function supportsBatchShader(variant:BatchShaderVariant):Bool return variant.samplers<=8
		&& (arrays || (variant.mode!=TEXTURE_ARRAY && variant.mode!=MULTI_ARRAY_SAMPLER));
	public function isBatchShaderReady(variant:BatchShaderVariant):Bool return supportsBatchShader(variant) && ready.exists(variant.key);
	public function prepareBatchShader(variant:BatchShaderVariant):Bool {
		if(active)throw new gx.errors.StateError("Fixture active scope");
		if(!supportsBatchShader(variant))return false;
		if(fail)throw "Fixture shader failure";
		if(!ready.exists(variant.key)){calls++;ready.set(variant.key,true);if(onPrepare!=null)onPrepare();}
		return true;
	}
}
