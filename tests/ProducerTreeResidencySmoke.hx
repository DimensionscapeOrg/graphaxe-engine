package;

import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gxe.assets.AssetResidencyOptions;
import gxe.assets._internal.ResidencyCoordinator;

/** Consenting producer pages borrow tree regions without surrendering their backing. */
@:access(gxe.assets._internal.ResidencyCoordinator)
class ProducerTreeResidencySmoke {
	static var checks = 0;

	static function check(value:Bool, label:String):Void {
		checks++;
		if (!value) throw label;
	}

	static function options():AssetResidencyOptions {
		var result = new AssetResidencyOptions();
		result.maintenanceMilliseconds = 60000;
		result.minimumAgeSeconds = 0;
		result.minimumUsedFrames = 1;
		result.minimumTreeOccupancy = .1;
		result.requireBatchBenefitEvidence = false;
		result.migrationEnabled = false;
		result.promotionMode = Immediate;
		return result;
	}

	static function main():Void {
		for (arrays in [false, true]) {
			var context = new ResidencyPreparationFixture();
			var manager = new ResidencyCoordinator(options());
			var sources = [Texture.fromColor(17,10,0x123456), Texture.fromColor(10,17,0x654321)];
			var originals = [new TextureArrayFamily("font"), new TextureArrayFamily("theme")];
			for (i in 0...sources.length) {
				originals[i].addTexture(sources[i]);
				sources[i].data.allowFamilyPlacement = true;
			}
			manager.advance(0,arrays,4096,context,context,context);
			for (source in sources) manager.observeTexture(source);
			for (frame in 1...5) manager.advance(frame*.1,arrays,4096,context,context,context);
			check(manager.stats.treePages == 1 && manager.stats.promoted == 2,"Mixed producers share a tree, arrays="+arrays);
			for (i in 0...sources.length) {
				check(sources[i].data.arrayFamily == originals[i] && sources[i].data.arrayFamilyLayer == 0,"Producer membership preserved");
				var placement = sources[i].data.placement;
				check(placement != null && placement.valid,"Producer placement ready");
				var page = placement.backing.data;
				var px = Std.int(placement.offsetU*page.width), py = Std.int(placement.offsetV*page.height);
				for (y in 0...sources[i].nativeHeight) for (x in 0...sources[i].nativeWidth) for (c in 0...4)
					check(page.pixels.get(((py+y)*page.width+px+x)*4+c) == sources[i].data.pixels.get((y*sources[i].nativeWidth+x)*4+c),"Producer bytes preserved");
			}
			var old = sources[0].data.placement;
			@:privateAccess sources[0].data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("112233FF"));
			check(!old.valid,"Producer edit declines stale tree immediately");
			for (frame in 5...9) manager.advance(frame*.1,arrays,4096,context,context,context);
			check(sources[0].data.placement.valid && sources[0].data.placement != old,"Independent refreshed generation publishes");
			check(sources[0].data.arrayFamily == originals[0],"Refresh retains producer family");
			var peer = sources[1].data.placement;
			sources[0].data.allowFamilyPlacement = false;
			manager.advance(.9,arrays,4096,context,context,context);
			check(sources[0].data.placement == null && sources[0].data.arrayFamily == originals[0],"Consent revocation restores producer backing");
			check(sources[1].data.placement == peer && peer.valid,"Peer region remains usable");
			var reassigned = new TextureArrayFamily("replacement");
			reassigned.addTexture(sources[1]);
			manager.advance(1,arrays,4096,context,context,context);
			check(sources[1].data.placement == null && sources[1].data.arrayFamily == reassigned,"External reassignment never overwritten");
			check(manager.stats.residentBytes == 0,"Last borrowed region releases page reservation");
			manager.close();
			for (source in sources) { check(!source.data.disposed,"Retirement leaves producer alive"); source.dispose(); }
			for (family in originals) family.dispose();
			reassigned.dispose();
		}
		// Upload acknowledgement may run caller code. Revalidate before atomic publication.
		for (revoke in [false,true]) {
			var context = new ResidencyPreparationFixture(), manager = new ResidencyCoordinator(options());
			var sources = [Texture.fromColor(17,10,0),Texture.fromColor(10,17,1)];
			var originals = [new TextureArrayFamily("a"),new TextureArrayFamily("b")];
			var replacement = new TextureArrayFamily("external");
			for (i in 0...2) { originals[i].addTexture(sources[i]); sources[i].data.allowFamilyPlacement = true; }
			context.onReady = function() {
				if (revoke) sources[0].data.allowFamilyPlacement = false;
				else replacement.addTexture(sources[0]);
			};
			manager.advance(0,false,4096,context,context,context);
			for (source in sources) manager.observeTexture(source);
			for (frame in 1...5) manager.advance(frame*.1,false,4096,context,context,context);
			check(manager.stats.promoted == 0 && manager.stats.residentBytes == 0,"Changed preparation cancels without partial publication");
			check(sources[0].data.arrayFamily == (revoke ? originals[0] : replacement),"Caller membership remains authoritative");
			for (source in sources) check(source.data.placement == null && !source.data.disposed,"Cancelled source stays intact");
			manager.close(); for (source in sources) source.dispose(); for (family in originals) family.dispose(); replacement.dispose();
		}
		trace('ProducerTreeResidencySmoke: $checks checks passed');
	}
}
