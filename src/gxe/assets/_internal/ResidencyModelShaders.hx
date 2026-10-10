package gxe.assets._internal;

import haxe.ds.ObjectMap;
import gx.textures.TextureData;
import gxe.rendering.IModelShaderPreparation;

/** Bounded recent shader-path use, never draw-saving/admission evidence. */
class ResidencyModelShaders {
	var options:gxe.assets.AssetResidencyOptions;
	var uses:Array<ModelShaderUse>=[];
	var byRenderer=new ObjectMap<IModelShaderPreparation,ObjectMap<TextureData,ModelShaderUse>>();
	var cursor=0;
	public function new(options:gxe.assets.AssetResidencyOptions)this.options=options;
	public function observe(renderer:IModelShaderPreparation,data:TextureData,gpu:Bool,candidate:Bool,now:Float):Void {
		if(renderer==null || data==null || data.disposed)return;
		var records=byRenderer.get(renderer);
		if(records==null) {
			var count=0;for(_ in byRenderer.keys())count++;
			if(count>=options.maxShaderWarmupTasks || uses.length>=options.maxBenefitEntries)return;
			records=new ObjectMap();byRenderer.set(renderer,records);
		}
		var use=records.get(data);
		if(use==null){if(uses.length>=options.maxBenefitEntries)return;use=new ModelShaderUse(renderer,data);records.set(data,use);uses.push(use);}
		if(!gpu)use.cpuSeen=now;else if(candidate)use.candidateSeen=now;else use.gpuSeen=now;
		use.lastSeen=now;
	}
	public function maintain(now:Float):Void {
		var count=Std.int(Math.min(uses.length,options.maxScanPerFrame));
		for(_ in 0...count) {
			if(cursor>=uses.length)cursor=0;var use=uses[cursor];
			if(use.data.disposed || now-use.lastSeen>=options.benefitEvidenceSeconds)remove(use);else cursor++;
		}
	}
	function remove(use:ModelShaderUse):Void {
		uses.remove(use);var records=byRenderer.get(use.renderer);records.remove(use.data);
		if(!records.keys().hasNext())byRenderer.remove(use.renderer);
	}
	public function forget(renderer:IModelShaderPreparation):Void {for(use in uses.copy())if(use.renderer==renderer)remove(use);}
	public function clear():Void {uses.resize(0);byRenderer=new ObjectMap();cursor=0;}
	public function requirements(runtime:gx.runtime.GraphaxeRuntime,sources:Array<TextureData>,array:Bool,model:ResidencyCostModel,now:Float):Array<ModelShaderRequirement> {
		var selected=new ObjectMap<TextureData,Bool>();for(data in sources)selected.set(data,true);
		var result:Array<ModelShaderRequirement>=[];
		for(renderer in byRenderer.keys())if(renderer.canPrepareModelShaders(runtime)) {
			var arrays=renderer.allowsModelTextureArrays(),instances=renderer.allowsModelInstancing();
			var mask=instances ? model.replacementModelShaderMask(sources,array,renderer.getModelShaderDomain(),arrays) : 0;
			for(use in byRenderer.get(renderer))if(selected.exists(use.data) && !use.data.disposed && now-use.lastSeen<options.benefitEvidenceSeconds) {
				var isArray=array && arrays;
				if(now-use.cpuSeen<options.benefitEvidenceSeconds)mask|=1<<(isArray ? 1 : 0);
				if(now-use.gpuSeen<options.benefitEvidenceSeconds || (!instances && now-use.candidateSeen<options.benefitEvidenceSeconds))mask|=1<<(isArray ? 3 : 2);
			}
			if(mask!=0)result.push({renderer:renderer,mask:mask});
		}
		return result;
	}
}

typedef ModelShaderRequirement={renderer:IModelShaderPreparation,mask:Int};
private class ModelShaderUse {
	public var renderer:IModelShaderPreparation;
	public var data:TextureData;
	public var cpuSeen:Float=Math.NEGATIVE_INFINITY;
	public var gpuSeen:Float=Math.NEGATIVE_INFINITY;
	public var candidateSeen:Float=Math.NEGATIVE_INFINITY;
	public var lastSeen=0.0;
	public function new(renderer:IModelShaderPreparation,data:TextureData){this.renderer=renderer;this.data=data;}
}
