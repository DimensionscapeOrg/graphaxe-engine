package;

import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCostModel;
import gxe.assets._internal.ResidencyCoordinator;
import gx.rendering.TextureBatchCapabilities;

@:access(gxe.assets._internal.ResidencyCoordinator)
class ResidencyCostSmoke {
	static var checks = 0;
	static function check(ok:Bool,label:String):Void { checks++; if (!ok) throw label; }
	static function opts():AssetResidencyOptions {
		var result = new AssetResidencyOptions(); result.minimumAgeSeconds = 0; result.minimumUsedFrames = 1;
		result.maintenanceMilliseconds = 60000; return result;
	}
	static function main():Void {
		var options = opts(), model = new ResidencyCostModel(options), textures = [for(i in 0...64) Texture.fromColor(8,8,i)];
		var data = [for(texture in textures) texture.data];
		model.beginFrame(1,0); check(model.observe("run",data,32,1),"Ordered run agrees with real two-batch slot pressure");
		check(!model.hasBenefit(data[0]),"One frame cannot bypass confirmation");
		model.observe("run",data,32,1); check(!model.hasBenefit(data[0]),"Many events in one frame are still one frame");
		model.beginFrame(2,.1); model.observe("run",data,32,1);
		check(model.hasBenefit(data[0]) && model.hasBenefit(data[63]),"Every participating resource gets its own evidence");
		var outsider = Texture.fromColor(8,8,0); check(!model.hasBenefit(outsider.data),"Same dimensions do not confer unrelated evidence");
		var mask=model.benefitMask(data.concat([outsider.data,null,data[0]]));
		check(mask.length==67 && mask[0] && mask[63] && !mask[64] && !mask[65] && mask[66],"Batch evidence preserves order, duplicates, outsider and null decisions");
		var full = model.evaluate(data,16384,16384,true);
		check(full.accepted && full.savedDraws == 1 && full.ratio > 1,"Full cohort earns its byte cost from predicted avoided calls");
		var partial = model.evaluate(data.slice(16,32),4096,4096,true);
		check(!partial.accepted && partial.savedDraws == 0,"Array/raw transitions reject a partial promotion that adds calls");
		var tree = model.evaluate(data,16384,20480,false);
		check(tree.accepted && tree.savedDraws == 1,"A compatible CPU page may preserve the 2D path and earn a saving");
		options.benefitHorizonFrames = 1; options.benefitBytesPerDraw = 1;
		check(!model.evaluate(data,16384,16384,true).accepted,"Upload/storage cost can outweigh a real draw benefit");
		options.benefitHorizonFrames = 240; options.benefitBytesPerDraw = 262144;
		var dense = model.evaluate(data,65536,81920,false), wasteful = model.evaluate(data,1048576,1064960,false);
		check(dense.ratio > wasteful.ratio,"Unused page storage decreases admission value");
		model.beginFrame(3,.2); model.replay(function(_)return true);
		check(model.hasBenefit(data[63]),"An exact retained replay keeps a witnessed workload alive");
		model.beginFrame(4,6); check(model.windows == 0 && model.entries == 0 && !model.hasBenefit(data[0]),"Expired windows release source references and adjacency");
		options.maxBenefitWindows = 1; options.maxBenefitEntries = 64;
		model.observe("first",data,32,1); model.observe("second",data.slice(0,33),32,1);
		check(model.windows == 1 && model.entries == 33,"History memory caps evict complete windows without partial evidence");
		check(!model.hasBenefit(data[63]),"Evicted windows cannot leave stale resource eligibility");
		check(!model.observe("bad",data.slice(0,2),32,1),"Unexplained pressure is not accepted as a free merge");
		model.clear(); check(model.windows == 0 && model.entries == 0,"Clear retires all policy history");
		options.maxBenefitWindows = 32; options.maxBenefitEntries = 2048;
		model.beginFrame(1,0); model.observe("mutable",data,32,1);
		model.beginFrame(2,.1);
		@:privateAccess data[0].__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("112233FF"));
		model.observe("mutable",data,32,1); check(!model.hasBenefit(data[1]),"Changing source revisions reset volatile cohort confirmation");
		model.clear(); for(texture in textures)texture.dispose(); outsider.dispose();
		// An attractive long run cannot subsidize regressions in another witnessed ordering.
		textures = [for(i in 0...96)Texture.fromColor(8,8,i)];data=[for(texture in textures)texture.data];
		model=new ResidencyCostModel(options);
		var crossRun=[data[0]];for(i in 64...96)crossRun.push(data[i]);crossRun.push(data[0]);
		for(frame in 1...3) { model.beginFrame(frame,frame*.1);model.observe("long",data,32,2);model.observe("cross",crossRun,32,1); }
		check(!model.evaluate(data.slice(0,64),16384,16384,true).accepted,"A regression in another ordered window vetoes aggregate savings");
		model.clear();for(texture in textures)texture.dispose();
		var invalid=opts();invalid.minimumBenefitCostRatio=Math.NaN;var threw=false;
		try invalid.validate() catch(_:Dynamic)threw=true;
		check(threw,"Non-finite policy cost ratio is rejected");
		// Coordinator integration: unrelated warm peers never sneak into a profitable same-size cohort.
		options = opts(); options.promotionMode=Immediate;var context=new ResidencyPreparationFixture(),manager = new ResidencyCoordinator(options);
		var sources = [for(i in 0...3) Texture.fromColor(8,8,i)], originals:Array<TextureArrayFamily> = [];
		for(i in 0...3) { var family = new TextureArrayFamily("cost-"+i); originals.push(family); family.addTexture(sources[i]); sources[i].data.allowFamilyPlacement = true; }
		for(frame in 0...2) {
			manager.advance(frame*.1,true,4096,context,context,context);
			for(source in sources)manager.observeTexture(source);
			manager.textureCapacityReached(sources.slice(0,2),1,1);
		}
		manager.advance(.2,true,4096,context,context,context);
		check(manager.stats.promoted == 2 && sources[2].data.placement == null,"Only the resources witnessed together are promoted");
		check(manager.stats.lastEstimatedSavedDraws == 1 && manager.stats.lastCandidateBytes == 512,"Diagnostics describe estimates and actual candidate bytes");
		manager.close(); for(source in sources)source.dispose(); for(family in originals)family.dispose();
		// A small layer cap would fragment this observed 2D run. A CPU page can save a call
		// without needing to contain every resource: 36 packed + 28 ordinary fit 32 slots.
		options = opts(); options.promotionMode=Immediate;options.maxLayersPerFamily = 16; manager = new ResidencyCoordinator(options);
		sources = [for(i in 0...64)Texture.fromColor(8,8,i)];
		for(frame in 0...2) { manager.advance(frame*.1,true,4096,context,context,context); for(source in sources)manager.observeTexture(source); manager.textureCapacityReached(sources,32,1); }
		manager.advance(.2,true,4096,context,context,context);
		check(manager.stats.costRejected > 0 && manager.stats.treePages == 1 && manager.stats.promoted >= 33 && manager.stats.promoted <= 64,"Cost-rejected partial arrays yield to a profitable CPU page: " + haxe.Json.stringify(manager.stats));
		manager.close(); for(source in sources)source.dispose();
		// Family membership is not an array submission when the context has no arrays.
		options = opts(); model = new ResidencyCostModel(options);
		sources = [for(i in 0...6)Texture.fromColor(8,8,i)];
		var originalFamily = new TextureArrayFamily("capability-original");
		for(source in sources) { originalFamily.addTexture(source); source.data.allowFamilyPlacement = true; }
		data = [for(source in sources)source.data];
		var noArrays = new TextureBatchCapabilities(2,0,true,"no-arrays");
		for(frame in 1...3) {
			model.beginFrame(frame,frame*.1);
			check(model.observe("fallback",data,2,2,noArrays),"Disabled arrays count individual 2D textures, not one family");
		}
		check(model.evaluate(data,4096,5632,false).savedDraws == 2,"2D page avoids the two witnessed fallback breaks");
		check(!model.evaluate(data,1536,1536,true).accepted,"Unavailable arrays cannot buy a saving");
		var nonHybrid = new TextureBatchCapabilities(4,1,true,"sdf-arrays");
		model.clear(); originalFamily.dispose();
		var distinct:Array<TextureArrayFamily> = [];
		for(i in 0...6) { var f = new TextureArrayFamily("cap-"+i); distinct.push(f); f.addTexture(sources[i]); }
		for(frame in 1...3) { model.beginFrame(frame,frame*.1); check(model.observe("sdf",data,1,5,nonHybrid),"SDF array family has one slot despite four 2D samplers"); }
		check(model.evaluate(data,4096,5632,false).savedDraws == 5,"A whole SDF tree merges six family submissions");
		check(model.evaluate(data.slice(0,2),4096,4608,false).savedDraws == 1,"Partial SDF tree preserves separate remaining array submissions");
		var identityOnly = new TextureBatchCapabilities(4,1,false,"legacy-shadow");
		model.clear();
		for(frame in 1...3) { model.beginFrame(frame,frame*.1); check(model.observe("shadow",data,1,5,identityOnly),"Identity-only shadow evidence remains representable"); }
		check(!model.evaluate(data,4096,5632,false).accepted,"Unsupported shadow regions cannot spend identity evidence");
		check(model.evaluate(data,1536,1536,true).savedDraws == 5,"Full-size shadow aliases retain supported array savings");
		model.setContext("no-arrays");
		check(model.windows == 0 && !model.hasBenefit(data[0]),"Array capability loss retires profiled evidence before admission");
		model.clear();
		for(frame in 1...3) { model.beginFrame(frame,frame*.1); model.observe("profile",data,1,5,nonHybrid); }
		model.observe("changed",data,2,2,noArrays);
		check(model.windows == 1 && !model.hasBenefit(data[0]),"Context signature changes reset repeated confirmation");
		model.clear();
		for(frame in 1...3) { model.beginFrame(frame,frame*.1); model.observe("mutation",data,1,5,nonHybrid); }
		check(model.hasBenefit(data[0]),"Confirmed profile starts valid within the current frame");
		check(model.benefitMask(data)[1],"Read-only batch query sees confirmed current evidence");
		@:privateAccess data[0].__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("334455FF"));
		check(!model.hasBenefit(data[1]),"Same-frame pixel mutation cannot reuse a stale validity cache");
		check(!model.benefitMask(data)[1],"Later batch queries never reuse pre-mutation window validation");
		model.clear(); for(source in sources)source.dispose(); for(f in distinct)f.dispose();
		sampledInDifferentWays();
		trace('ResidencyCostSmoke: $checks checks passed');
	}
	/** A page or an array is sampled one way in a draw, so what is moved onto one and isn't sampled alike ends the draw at each change. */
	static function sampledInDifferentWays():Void {
		var sources=[for(i in 0...12)Texture.fromColor(8,8,i)],data=[for(source in sources)source.data];
		var sharp=[for(i in 0...6)data[i*2]],model=new ResidencyCostModel(opts());
		var card=function(samplings:Array<Int>,?regions:Array<Bool>)return new TextureBatchCapabilities(4,0,true,"sampling",false,samplings,regions);
		var witness=function(capabilities:TextureBatchCapabilities) {
			model.clear();
			for(frame in 1...3){model.beginFrame(frame,frame*.1);check(model.observe("run",data,4,2,capabilities),"Pictures sampled in different ways share draws until the slots are taken");}
		};
		witness(card([for(i in 0...12)i%2]));
		check(!model.evaluate(data,16384,16384,false).accepted,"One page for sharp and smooth pictures in turn would end the draw at every one");
		check(model.evaluate(sharp,16384,16384,false).savedDraws==1,"A page for the sharp ones alone saves a draw");
		check(model.replacementBatchShaders(sharp,false,8).length==0,"No standard shaders are asked for by evidence without them");
		check(model.observe("run",data,4,2,card([for(i in 0...12)0])) && !model.hasBenefit(data[0]),"Another smoothing begins confirmation again");
		witness(card([for(i in 0...12)i==5 ? TextureBatchCapabilities.SAMPLED_ANY_WAY : 0]));
		check(model.evaluate(data,16384,16384,false).savedDraws==2,"What looks the same however it's sampled ends no draw");
		witness(card([for(i in 0...12)0],[for(i in 0...12)i!=0]));
		check(model.evaluate(data,16384,16384,false).savedDraws==2,"One that repeats stays by itself, and the others can still have a page");
		check(model.evaluate([data[0],data[1]],16384,16384,false).savedDraws==0,"One that repeats is never counted as on a page");
		model.clear();for(source in sources)source.dispose();
		// The coordinator packs them apart, whatever their sizes, and one after the other
		var options=opts(),context=new ResidencyPreparationFixture();options.promotionMode=Immediate;
		var manager=new ResidencyCoordinator(options);
		sources=[for(i in 0...24)Texture.fromColor(5+i%3,5+i%2,i)];
		var seen=new TextureBatchCapabilities(4,0,true,"apart",false,[for(i in 0...24)i%2]);
		for(frame in 0...12) {
			manager.advance(frame*.1,false,4096,context,context,context);
			for(source in sources)manager.observeTexture(source);
			// 24 pictures are six draws of four, and the page of one kind leaves three slots for the 12 of the other
			if(manager.stats.promoted<24)manager.textureCapacityReachedWithCapabilities(sources,4,manager.stats.promoted==0 ? 5 : 3,seen);
		}
		check(manager.stats.treePages==2 && manager.stats.promoted==24,"Sharp and smooth pictures have a page each: "+manager.stats.promoted+" on "+manager.stats.treePages);
		for(i in 2...24)check(sources[i].data.placement.backing.data==sources[i%2].data.placement.backing.data,"Each page has one kind");
		manager.close();for(source in sources)source.dispose();
		// One that was in no crowded draw can go on the page of those that were
		options=opts();options.promotionMode=Immediate;options.requireBatchBenefitEvidence=false;context=new ResidencyPreparationFixture();
		manager=new ResidencyCoordinator(options);
		sources=[for(i in 0...3)Texture.fromColor(i==0 ? 16 : 8,i==0 ? 16 : 8,i)];
		for(frame in 0...8) {
			manager.advance(frame*.1,false,4096,context,context,context);
			for(source in sources)manager.observeTexture(source);
			manager.textureCapacityReachedWithCapabilities([sources[1],sources[2]],1,1,new TextureBatchCapabilities(1,0,true,"some",false,[3,3]));
		}
		check(manager.stats.treePages==1 && manager.stats.promoted==3,"A picture that was in no crowded draw shares a page: "+manager.stats.promoted);
		manager.close();for(source in sources)source.dispose();
	}
}
