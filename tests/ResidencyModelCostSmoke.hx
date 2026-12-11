package;

import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.rendering.TextureBatchCapabilities;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCostModel;
import gxe.assets._internal.ResidencyCoordinator;

@:access(gxe.assets._internal.ResidencyCoordinator)
class ResidencyModelCostSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var options=new AssetResidencyOptions(),model=new ResidencyCostModel(options);
		var textures=[for(i in 0...4)Texture.fromColor(8,8,i)],data=[for(t in textures)t.data];
		for(frame in 1...3) {
			model.beginFrame(frame,frame*.1);
			check(model.observeInstances("a","run",data,4,true,256),"Four separate backings explain four model draws");
			if(frame==1)check(!model.hasBenefit(data[0]),"Model confirmation requires distinct frames");
		}
		check(model.evaluate(data,1024,1024,true).savedDraws==3,"One array family saves three model draws regardless of layer");
		check(model.evaluate(data,1024,1024,false).savedDraws==3,"One packed page also saves three model draws");
		check(model.evaluate([data[0],data[2]],512,512,true).savedDraws==0,"Nonadjacent replacements do not merge through unchanged backings");
		check(model.evaluate(data.slice(0,2),512,512,true).savedDraws==1,"Adjacent partial promotion saves exactly one call");
		check(!model.observeInstances("a","bad",data,2,true,256),"Unexplained observed draws are rejected");
		var caps=new TextureBatchCapabilities(2,2,true,"2d");
		for(frame in 3...5) {
			model.beginFrame(frame,frame*.1);model.observe("2d",data,2,1,caps);
			model.observeInstances("a","run",data,4,true,256);
		}
		check(model.windows==2 && model.evaluate(data,1024,1024,true).savedDraws==4,"2D and model evidence coexist without context churn");
		model.beginInstances("a",true,false,256);
		check(model.windows==1,"Array capability changes retire only the affected model domain");
		model.observeInstances("a","run",data,4,false,256);model.beginFrame(5,.5);model.observeInstances("a","run",data,4,false,256);
		check(model.evaluate(data,1024,1024,true).savedDraws==1,"Array-disabled models contribute no speculative array savings");
		check(model.evaluate(data,1024,1024,false).savedDraws==4,"Array-disabled models can benefit from packed 2D regions");
		model.beginInstances("a",false,false,256);check(model.windows==1,"Renderer opt-out immediately retires model evidence");
		model.clear();
		var repeated=[for(i in 0...260)data[i%4]];
		for(frame in 1...3) {model.beginFrame(frame,frame*.1);model.observeInstances("a","long",repeated,260,true,256);}
		check(model.evaluate(data,1024,1024,true).savedDraws==258,"256-instance limit is independent of sampler slots");
		model.clear();
		var shared=[data[0],data[0],data[0],data[0]];
		for(frame in 1...3) {model.beginFrame(frame,frame*.1);model.observeInstances("a","shared",shared,1,true,2);}
		check(model.windows==0,"Incorrect instance-limit accounting is rejected");
		for(frame in 3...5) {model.beginFrame(frame,frame*.1);model.observeInstances("a","shared",shared,2,true,2);}
		check(!model.evaluate([data[0]],256,256,true).accepted,"Already shared original textures do not justify repacking");
		model.clear();
		var families:Array<TextureArrayFamily>=[];
		for(i in 0...4){var family=new TextureArrayFamily("models-"+i);family.addTexture(textures[i]);textures[i].data.allowFamilyPlacement=true;families.push(family);}
		for(frame in 1...3){model.beginFrame(frame,frame*.1);model.observeInstances("a","families",data,4,true,256);}
		check(model.evaluate(data,1024,1024,true).savedDraws==3,"Authored family layers preserve backing identity");
		data[0].allowFamilyPlacement=false;check(!model.hasBenefit(data[1]),"Changed consent invalidates the entire witnessed run");
		model.clear();for(f in families)f.dispose();for(t in textures)t.dispose();
		// Partial replacement must not split a currently shared backing into extra runs.
		textures=[for(i in 0...2)Texture.fromColor(8,8,i)];data=[for(t in textures)t.data];
		var family=new TextureArrayFamily("already-shared");for(t in textures){family.addTexture(t);t.data.allowFamilyPlacement=true;}
		for(frame in 1...3){model.beginFrame(frame,frame*.1);model.observeInstances("a","shared",[data[0],data[1],data[0]],1,true,256);}
		check(!model.evaluate([data[0]],256,256,true).accepted,"Partial replacement cannot split a shared model run into three calls");
		model.clear();family.dispose();for(t in textures)t.dispose();
		textures=[for(i in 0...2)Texture.fromColor(8,8,i)];data=[for(t in textures)t.data];
		var backings=[for(i in 0...2)Texture.fromColor(8,8,i)],placements:Array<gx.textures.TexturePlacement>=[];
		family=new TextureArrayFamily("borrowed-models");
		for(i in 0...2) {
			family.addTexture(backings[i]);var placement=new gx.textures.TexturePlacement(data[i],backings[i],new gx.math.Rectangle(0,0,8,8));
			placements.push(placement);data[i].setPlacement(placement);
		}
		for(frame in 1...3) {
			model.beginFrame(frame,frame*.1);
			check(model.observeInstances("no-arrays","placed",data,2,false,256),"Array-disabled external draws still use original 2D sources");
		}
		check(!model.evaluate(data,512,512,true).accepted,"Unused borrowed arrays cannot manufacture model savings");
		check(model.evaluate(data,512,512,false).savedDraws==1,"A 2D page can still improve array-disabled external draws");
		model.clear();for(p in placements)p.retire();family.dispose();for(t in backings)t.dispose();for(t in textures)t.dispose();
		// Integration uses the same discovery, evidence and preparation budgets as 2D.
		options.minimumAgeSeconds=0;options.minimumUsedFrames=1;options.maintenanceMilliseconds=60000;options.promotionMode=Immediate;
		var manager=new ResidencyCoordinator(options),context=new ResidencyPreparationFixture();
		textures=[for(i in 0...4)Texture.fromColor(8,8,i)];
		for(frame in 0...8) {
			manager.advance(frame*.1,true,4096,context,context,context);
			for(t in textures)manager.observeTexture(t);
			var draws=textures[0].data.placement!=null ? 1 : 4;
			manager.observeModelTextureRun("renderer",textures,draws,true,256);
		}
		check(manager.stats.promoted==4,"Default benefit gate admits a real model cohort without 2D pressure");
		check(manager.stats.lastEstimatedSavedDraws==3,"Coordinator reports predicted model savings");
		check(manager.stats.texturePressureEvents==0,"Model draws are not reported as 2D slot pressure");
		check(manager.costModel.windows<=options.maxBenefitWindows,"Shared history bounds remain enforced");
		manager.close();for(t in textures)t.dispose();
		trace('ResidencyModelCostSmoke: $checks checks passed');
	}
}
