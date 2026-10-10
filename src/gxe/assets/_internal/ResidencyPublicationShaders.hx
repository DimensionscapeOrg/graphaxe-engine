package gxe.assets._internal;

import gx.rendering.IBatchShaderPreparationContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.TextureData;
import gxe.assets.AssetResidencyOptions;
import gxe.assets.AssetResidencyStats;
import gxe.assets.BatchShaderWarmup;

/** Non-owning, bounded publication dependency. Original sources remain visible.
 * No compile/upload work here: the existing safe-boundary shader lane owns that.
 */
@:access(gxe.assets.BatchShaderWarmup)
class ResidencyPublicationShaders {
	private var sources:Array<TextureData>;
	private var array:Bool;
	private var context:IBatchShaderPreparationContext;
	private var generation:Int=-1;
	private var revision:Int=-1;
	private var threshold:Int=-1;
	private var limit:Int=-1;
	private var overflow=false;
	private var task:BatchShaderWarmup;
	public function new(sources:Array<TextureData>,array:Bool) {this.sources=sources;this.array=array;}
	public function ready(runtime:GraphaxeRuntime,backend:Dynamic,model:ResidencyCostModel,queue:ShaderWarmupQueue,
		options:AssetResidencyOptions,stats:AssetResidencyStats,now:Float,frame:Int):Bool {
		if(!options.shaderWarmupEnabled || !Std.isOfType(backend,IBatchShaderPreparationContext)) {dispose(queue);return true;}
		var next:IBatchShaderPreparationContext=cast backend,nextGeneration=next.getTextureGeneration();
		if(context!=next || generation!=nextGeneration || revision!=model.revision || threshold!=options.minimumBenefitFrames || limit!=options.maxBatchShaderVariants) {
			var variants=model.replacementBatchShaders(sources,array,options.maxBatchShaderVariants);
			var same=context==next && generation==nextGeneration && overflow==(variants==null);
			if(same && variants!=null) {
				same=task==null ? variants.length==0 : task.variantCount==variants.length;
				if(same && task!=null)for(i in 0...variants.length)if(task.variants[i].key!=variants[i].key){same=false;break;}
			}
			// Unrelated evidence churn must not turn a failed task into a per-frame retry.
			if(!same) {
				dispose(queue);overflow=variants==null;
				if(variants!=null && variants.length>0) {
					var requestedContext=next;
					task=new BatchShaderWarmup(function()return requestedContext,runtime,options.maxBatchShaderVariants);
					for(variant in variants)task.add(variant);
				}
			}
			context=next;generation=nextGeneration;threshold=options.minimumBenefitFrames;
			limit=options.maxBatchShaderVariants;revision=model.revision;
		}
		if(!overflow && (task==null || task.ready))return true;
		if(task!=null)queue.observe(task,now,frame,options.maxShaderWarmupTasks,true);
		stats.shaderPublicationDeferrals++;return false;
	}
	public function dispose(queue:ShaderWarmupQueue):Void {
		if(task!=null){queue.remove(task);task.dispose();task=null;}
		context=null;generation=revision=threshold=limit=-1;overflow=false;
	}
}
