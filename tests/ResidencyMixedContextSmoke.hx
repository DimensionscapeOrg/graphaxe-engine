package;

import gx.rendering.TextureBatchCapabilities;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;
import gxe.assets._internal.ResidencyCostModel;

/** Non-candidates describe observed ordering without gaining ownership or admission. */
@:access(gxe.assets._internal.ResidencyCoordinator)
class ResidencyMixedContextSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var options=new AssetResidencyOptions();options.minimumAgeSeconds=0;options.minimumUsedFrames=1;
		options.maintenanceMilliseconds=60000;options.promotionMode=Immediate;
		var context=new ResidencyPreparationFixture(),capabilities=new TextureBatchCapabilities(4,4,true,"mixed");
		for(arrays in [true,false])for(optOut in [true,false]) {
			var manager=new ResidencyCoordinator(options),sources=[for(i in 0...8)Texture.fromColor(8,8,i)],families:Array<TextureArrayFamily>=[];
			for(i in 0...sources.length) {
				var family=new TextureArrayFamily("mixed-"+i);family.addTexture(sources[i]);sources[i].data.allowFamilyPlacement=true;families.push(family);
			}
			var fixed=Texture.fromColor(8,8,0xFF1100),authored=new TextureArrayFamily("authored");authored.addTexture(fixed);
			fixed.data.automaticBatching=!optOut;
			var sequence=sources.copy();sequence.push(fixed);
			for(frame in 0...3) {
				manager.advance(frame*.1,arrays,4096,context,context,context);
				for(texture in sequence)manager.observeTexture(texture);
				manager.textureCapacityReachedWithCapabilities(sequence,4,2,capabilities);
			}
			manager.advance(.3,arrays,4096,context,context,context);
			check(manager.stats.promoted>0,"Fixed contextual source does not veto eligible cohort");
			check(manager.stats.tracked==8 && !manager.byData.exists(fixed.data),"Fixed source is never discovered as a candidate");
			check(fixed.data.placement==null && fixed.data.arrayFamily==authored && !fixed.data.disposed,"Fixed source remains caller-owned");
			check(manager.stats.lastEstimatedSavedDraws>0,"Admission accounts for unchanged fixed source slots");
			manager.close();for(texture in sources)texture.dispose();for(family in families)family.dispose();fixed.dispose();authored.dispose();
		}
		var a=Texture.fromColor(8,8,0),b=Texture.fromColor(8,8,1),fixed=Texture.fromColor(8,8,2),replacement=Texture.fromColor(8,8,3);
		fixed.data.automaticBatching=false;replacement.data.automaticBatching=false;
		var model=new ResidencyCostModel(options),data=[a.data,b.data,fixed.data];
		for(frame in 1...3){model.beginFrame(frame,frame*.1);check(model.observe("context",data,2,1),"Fixed context agrees with observed slots");}
		check(model.hasBenefit(a.data),"Repeated exact contextual identities confirm evidence");
		check(!model.hasBenefit(fixed.data),"Opted-out contextual source never earns candidate evidence");
		model.beginFrame(3,.3);data[2]=replacement.data;model.observe("context",data,2,1);
		check(!model.hasBenefit(a.data) && model.windows==1,"Same contextual key with another source resets confirmation");
		model.beginFrame(4,.4);model.observe("context",data,2,1);replacement.data.automaticBatching=true;
		check(!model.hasBenefit(a.data),"Same-frame contextual policy change invalidates evidence");
		model.clear();for(texture in [a,b,fixed,replacement])texture.dispose();
		// Two eligible candidates cannot save a call when an unchanged 2D outsider
		// separates their array replacements. Do not drop context to invent a saving.
		model=new ResidencyCostModel(options);a=Texture.fromColor(8,8,0);b=Texture.fromColor(8,8,1);fixed=Texture.fromColor(8,8,2);
		fixed.data.automaticBatching=false;data=[a.data,fixed.data,b.data];
		for(frame in 1...3){model.beginFrame(frame,frame*.1);model.observe("barrier",data,2,1);}
		check(!model.evaluate([a.data,b.data],512,512,true).accepted,"Fixed 2D transition prevents fictitious array saving");
		model.beginFrame(5,10);check(model.windows==0 && model.entries==0,"Expired contextual windows release bounded references");
		model.clear();for(texture in [a,b,fixed])texture.dispose();
		trace('ResidencyMixedContextSmoke: $checks checks passed');
	}
}
