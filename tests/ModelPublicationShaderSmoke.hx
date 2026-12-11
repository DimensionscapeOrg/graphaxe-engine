package;

import gx.textures.Texture;
import gxe.assets.AssetResidencyOptions;
import gxe.assets.AssetResidencyStats;
import gxe.assets._internal.ResidencyCostModel;
import gxe.assets._internal.ResidencyModelShaders;
import gxe.assets._internal.ResidencyPublicationShaders;
import gxe.assets._internal.ResidencyCoordinator;
import gxe.assets._internal.ShaderWarmupQueue;
import gxe.rendering.ModelShaderVariant;

@:access(gxe.assets._internal.ResidencyCoordinator)
class ModelPublicationShaderSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var options=new AssetResidencyOptions();options.minimumBenefitFrames=1;
		var context=new ResidencyPreparationFixture(),renderer=new ModelShaderFixture(context,"a");
		var sources=[for(i in 0...4)Texture.fromColor(8,8,i)],data=[for(t in sources)t.data];
		var model=new ResidencyCostModel(options),uses=new ResidencyModelShaders(options),queue=new ShaderWarmupQueue(),stats=new AssetResidencyStats();
		model.beginFrame(1,0);model.observeInstances("a","run",data,4,true,256);
		for(source in sources)uses.observe(renderer,source.data,true,true,0);
		var needs=uses.requirements(null,data,true,model,0);
		check(needs.length==1 && needs[0].mask==128,"Four individual GPU draws become only the exact instanced-array requirement");
		var savings=model.evaluate(data,1024,1024,true).savedDraws;
		uses.observe(renderer,data[0],false,false,0);needs=uses.requirements(null,data,true,model,0);
		check(needs[0].mask==130 && model.evaluate(data,1024,1024,true).savedDraws==savings,"CPU use adds its array shader without inventing draw savings");
		needs=uses.requirements(null,data.slice(1),true,model,0);
		check(needs[0].mask==132,"Partial promotion does not warm array shaders for a CPU source kept on its original backing");
		var gate=new ResidencyPublicationShaders(data,true);
		check(!gate.ready(null,context,model,queue,options,stats,0,1,uses) && renderer.compiles==0,"Model dependency observation performs no compilation");
		queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		check(renderer.compiles==1 && !gate.ready(null,context,model,queue,options,stats,0,1,uses),"One pass prepares only the first exact renderer variant");
		queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		check(renderer.compiles==2 && gate.ready(null,context,model,queue,options,stats,0,1,uses),"CPU and instanced-array requirements jointly unlock publication");
		check(renderer.compiledKeys.join(",")=="1,7","No unused GPU array or CPU 2D variants are prepared");
		var other=new ModelShaderFixture(context,"b");uses.observe(other,data[0],true,false,0);
		check(!gate.ready(null,context,model,queue,options,stats,0,1,uses),"A second renderer sharing a source has independent readiness");
		queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		check(other.compiles==1 && gate.ready(null,context,model,queue,options,stats,0,1,uses),"All active renderer consumers must be ready");
		gate.dispose(queue);check(queue.length==0 && renderer.compiles==2,"Ticket cleanup owns no programs");
		context.invalidate();renderer.fail=true;
		check(!gate.ready(null,context,model,queue,options,stats,0,1,uses),"Context generation cannot reuse old readiness");
		queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		for(i in 0...3){model.observeInstances("a","churn"+i,data,4,true,256);gate.ready(null,context,model,queue,options,stats,0,1,uses);queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);}
		check(queue.failures==1,"Unchanged model requirements retain failure suppression through evidence churn");
		renderer.fail=false;context.invalidate();gate.ready(null,context,model,queue,options,stats,0,1,uses);
		for(_ in 0...3)queue.advance(null,0,gx.utils.TimeTools.nowSeconds()+1,options,true);
		check(gate.ready(null,context,model,queue,options,stats,0,1,uses),"A new context generation can recover all consumers");
		context.invalidate();gate.ready(null,context,model,queue,options,stats,0,1,uses);
		renderer.active=other.active=false;
		check(gate.ready(null,context,model,queue,options,stats,0,1,uses) && queue.length==0,"Disposed or opted-out renderers cannot leave a publication blocked");
		renderer.active=true;renderer.instances=false;uses.forget(other);
		needs=uses.requirements(null,data,true,model,0);
		check(needs[0].mask==10,"Disabling instancing turns observed candidate paths into ordinary GPU requirements");
		renderer.arrays=false;needs=uses.requirements(null,data,true,model,0);
		check(needs[0].mask==5,"Array opt-out requests only original 2D transport");
		renderer.arrays=renderer.instances=true;model.clear();
		var long=[data[0],data[1],data[2],data[3],data[0]];model.observeInstances("a","limited",long,5,true,2);
		check(model.replacementModelShaderMask(data,true,"a",true)==136,"Instance limit leaves both instanced and singleton array segments");
		check(model.replacementModelShaderMask(data,true,"other",true)==0,"Evidence is scoped to the owning renderer domain");
		uses.forget(renderer);check(uses.requirements(null,data,true,model,0).length==0,"Forgetting a renderer releases its source associations");
		uses.observe(renderer,data[0],false,false,0);uses.maintain(options.benefitEvidenceSeconds+1);
		check(uses.requirements(null,data,true,model,options.benefitEvidenceSeconds+1).length==0,"Expired usage cannot retain a renderer indefinitely");
		renderer.instances=false;uses.observe(renderer,data[0],false,false,0);uses.observe(renderer,data[0],true,false,options.benefitEvidenceSeconds);
		needs=uses.requirements(null,data,true,model,options.benefitEvidenceSeconds+1);
		check(needs[0].mask==8,"Continued GPU use cannot keep an obsolete CPU path alive");
		options.maxShaderWarmupTasks=1;options.maxBenefitEntries=2;uses.clear();
		for(source in sources)uses.observe(renderer,source.data,true,false,0);
		uses.observe(other,data[0],true,false,0);other.active=true;
		check(uses.requirements(null,[data[2]],true,model,0).length==0 && uses.requirements(null,[data[0]],true,model,0).length==1,"Source and renderer registration limits bound shader-path tracking");
		var invalid=false;try new ModelShaderVariant(false,true,true)catch(_:gx.errors.ArgumentError)invalid=true;
		check(invalid,"CPU instancing is not a valid shader descriptor");
		gate.dispose(queue);uses.clear();model.clear();for(source in sources)source.dispose();
		integration();
		trace('ModelPublicationShaderSmoke: $checks checks passed');
	}
	static function integration():Void {
		for(cancel in [false,true]) {
			var options=new AssetResidencyOptions();options.promotionMode=Immediate;options.minimumBenefitFrames=1;
			options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.maintenanceMilliseconds=60000;
			var manager=new ResidencyCoordinator(options),context=new ResidencyPreparationFixture(),renderer=new ModelShaderFixture(context,"integration");
			var sources=[for(i in 0...4)Texture.fromColor(8,8,i)];manager.advance(0,true,4096,context,context,context);
			for(source in sources){manager.observeTexture(source);manager.observeModelShaderTexture(renderer,source,true,true);}
			manager.observeModelTextureRun("integration",sources,4,true,256);manager.shaderWarmup.record(1000);
			manager.advance(.1,true,4096,context,context,context);
			check(manager.stats.promoted==0 && manager.stats.shaderPublicationDeferrals>0 && context.uploads==0,"Automatic 3D admission keeps originals while an exact shader is cold");
			if(cancel) {
				sources[0].data.automaticBatching=false;manager.advance(.2,true,4096,context,context,context);
				check(manager.stats.residentBytes==0 && manager.shaderWarmup.length==0,"Cancellation releases the unpublished 3D dependency and reservation");
			} else {
				manager.shaderWarmup.advance(null,.1,gx.utils.TimeTools.nowSeconds()+2,options,true);
				manager.advance(.2,true,4096,context,context,context);
				check(manager.stats.promoted==4 && renderer.compiledKeys.join(",")=="7" && sources[0].data.placement.valid,"Prepared exact instanced transport unlocks atomic promotion");
			}
			manager.close();for(source in sources)source.dispose();
		}
	}
}

private class ModelShaderFixture implements gxe.rendering.IModelShaderPreparation {
	var context:ResidencyPreparationFixture;
	var domain:String;
	var generation=-1;
	var ready=new haxe.ds.IntMap<Bool>();
	public var active=true;
	public var arrays=true;
	public var instances=true;
	public var fail=false;
	public var compiles=0;
	public var compiledKeys:Array<Int>=[];
	public function new(context:ResidencyPreparationFixture,domain:String){this.context=context;this.domain=domain;}
	public function getModelShaderDomain():String return domain;
	public function canPrepareModelShaders(runtime:gx.runtime.GraphaxeRuntime):Bool return active;
	public function allowsModelTextureArrays():Bool return arrays;
	public function allowsModelInstancing():Bool return instances;
	public function isModelShaderReady(runtime:gx.runtime.GraphaxeRuntime,v:ModelShaderVariant):Bool return active && generation==context.getTextureGeneration() && ready.exists(v.key);
	public function prepareModelShader(runtime:gx.runtime.GraphaxeRuntime,v:ModelShaderVariant):Bool {
		if(fail)throw "Fixture compile failure";
		if(generation!=context.getTextureGeneration()){generation=context.getTextureGeneration();ready=new haxe.ds.IntMap();}
		if(!ready.exists(v.key)){ready.set(v.key,true);compiles++;compiledKeys.push(v.key);}return true;
	}
}
