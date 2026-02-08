package gxe.assets._internal;

import haxe.ds.ObjectMap;
import gx.textures.TextureData;
import gx.rendering.TextureBatchCapabilities;
import gxe.assets.AssetResidencyOptions;

/** Bounded workload estimates, not driver timing or measured future savings. GXE policy only. */
class ResidencyCostModel {
	public var windows(default, null):Int = 0;
	public var entries(default, null):Int = 0;
	private var options:AssetResidencyOptions;
	private var samples:Array<BenefitWindow> = [];
	private var keys:Map<String,BenefitWindow> = new Map();
	private var byData:ObjectMap<TextureData,Array<BenefitWindow>> = new ObjectMap();
	private var frame:Int = 0;
	private var time:Float = 0;
	private var contextKey:String;
	public function new(options:AssetResidencyOptions) { this.options = options; }
	public function beginFrame(frame:Int, time:Float):Void {
		this.frame = frame; this.time = time;
		if (samples.length == 0) return;
		for (sample in samples.copy()) if (time-sample.lastTime > options.benefitEvidenceSeconds) remove(sample);
		while (samples.length > options.maxBenefitWindows || entries > options.maxBenefitEntries) remove(samples[0]);
	}
	public function observe(key:String, sources:Array<TextureData>, capacity:Int, breaks:Int, ?capabilities:TextureBatchCapabilities):Bool {
		if (capabilities != null) {
			setContext(capabilities.contextKey);
			key += ":" + capabilities.key;
		}
		if (sources.length < 2 || sources.length > options.maxBenefitEntries || capacity < 1 || breaks < 1) return false;
		var sample = keys.get(key);
		if (sample != null && (!valid(sample) || !matchesSources(sample,sources))) { remove(sample); sample = null; }
		if (sample == null) {
			sample = new BenefitWindow(key,sources,capacity,breaks,frame,time,capabilities);
			// Only trust windows whose simple slot model agrees with the observed capacity breaks.
			// Unknown mixed modes/selector constraints are deferred, never assumed cheap.
			if (simulate(sample,null,false) != breaks+1) return false;
			while (samples.length >= options.maxBenefitWindows || entries+sources.length > options.maxBenefitEntries) remove(samples[0]);
			keys.set(key,sample); samples.push(sample); windows++; entries += sources.length;
			var seen = new ObjectMap<TextureData,Bool>();
			for (data in sources) if (!seen.exists(data)) {
				seen.set(data,true); var adjacent = byData.get(data);
				if (adjacent == null) { adjacent = []; byData.set(data,adjacent); }
				adjacent.push(sample);
			}
		} else if (sample.lastFrame != frame) sample.usedFrames++;
		sample.lastFrame = frame; sample.lastTime = time; return true;
	}
	/** Capability loss/change cannot spend evidence collected for another transport. */
	public function setContext(key:String):Void {
		if (contextKey != null && contextKey != key) clear();
		contextKey = key;
	}
	public function replay(isUsed:TextureData->Bool):Void {
		for (sample in samples) if (sample.lastFrame == frame-1 && valid(sample)) {
			var used = true; for (entry in sample.sequence) if (!isUsed(entry.data)) { used = false; break; }
			if (used) { sample.usedFrames++; sample.lastFrame = frame; sample.lastTime = time; }
		}
	}
	public function hasBenefit(data:TextureData):Bool {
		if(data==null || data.disposed || !data.automaticBatching)return false;
		var adjacent = byData.get(data); if (adjacent == null) return false;
		for (sample in adjacent) if (sample.usedFrames >= options.minimumBenefitFrames && valid(sample)) return true;
		return false;
	}
	public function evaluate(selected:Array<TextureData>, bytes:Int, copyBytes:Float, array:Bool, releasedBytes:Int=0, stableCompaction:Bool=false):ResidencyEstimate {
		var selectedSet = new ObjectMap<TextureData,Bool>(), touched = new ObjectMap<BenefitWindow,Bool>();
		var saved = 0.0, areaBytes = 0.0;
		for (data in selected) {
			if (selectedSet.exists(data)) continue;
			selectedSet.set(data,true); areaBytes += data.width*1.0*data.height*4;
			var adjacent = byData.get(data); if (adjacent != null) for (sample in adjacent) touched.set(sample,true);
		}
		for (sample in touched.keys()) if (sample.usedFrames >= options.minimumBenefitFrames && valid(sample)) {
			var after = simulate(sample,selectedSet,array), difference = sample.breaks+1-after;
			// Reject a proposal that worsens any witnessed window, even if another would improve.
			if (difference < 0) return {accepted:false,savedDraws:0,ratio:0,bytes:bytes};
			var frequency = Math.min(1,sample.usedFrames/Math.max(1,sample.lastFrame-sample.firstFrame+1));
			saved += difference*frequency;
		}
		var waste = Math.max(0,bytes-areaBytes);
		// Raw upload + CPU preparation estimate + added managed storage + unused page area.
		// One policy unit is configurable bytes per avoided draw, not milliseconds.
		var cost = Math.max(1,(bytes+copyBytes+bytes+waste)/options.benefitBytesPerDraw);
		var ratio = saved*options.benefitHorizonFrames/cost;
		var reclaimed = releasedBytes-bytes;
		var memoryRatio = reclaimed/Math.max(1,bytes+copyBytes);
		var compact = stableCompaction && reclaimed>=options.minimumCompactionBytes && memoryRatio>=options.minimumCompactionCostRatio;
		return {accepted:(saved > 0 && ratio >= options.minimumBenefitCostRatio) || compact,savedDraws:saved,ratio:ratio,bytes:bytes};
	}
	private function valid(sample:BenefitWindow):Bool {
		if (time-sample.lastTime > options.benefitEvidenceSeconds) return false;
		for (entry in sample.sequence) {
			var data = entry.data;
			if (data.disposed || data.automaticBatching != entry.automatic || data.contentRevision != entry.revision
				|| data.width != entry.width || data.height != entry.height || data.premultipliedAlpha != entry.pma
				|| data.arrayFamily != entry.family || data.arrayFamilyLayer != entry.layer || data.allowFamilyPlacement != entry.consent
				|| unit(data,sample.capabilities) != entry.unit) return false;
		}
		return true;
	}
	private static function matchesSources(sample:BenefitWindow,sources:Array<TextureData>):Bool {
		if(sample.sequence.length!=sources.length)return false;
		for(i in 0...sources.length)if(sample.sequence[i].data!=sources[i])return false;
		return true;
	}
	private static function unit(data:TextureData, ?capabilities:TextureBatchCapabilities):Dynamic {
		var backing = backingData(data,capabilities);
		return backing.arrayFamily != null && (capabilities == null || capabilities.arraySlots > 0) ? cast backing.arrayFamily : cast backing;
	}
	private static function backingData(data:TextureData, ?capabilities:TextureBatchCapabilities):TextureData {
		var placement = data.placement;
		return placement != null && placement.valid && (capabilities == null || capabilities.allowsRegions || placement.identityUV)
			? placement.backing.data : data;
	}
	private static function simulate(sample:BenefitWindow, selected:ObjectMap<TextureData,Bool>, array:Bool):Int {
		var slots = new ObjectMap<Dynamic,Bool>(), count = 0, batches = 0, previousKind = -1;
		var replacement = {};
		for (entry in sample.sequence) {
			var capabilities = sample.capabilities;
			var replaces = selected != null && selected.exists(entry.data)
				&& (capabilities == null || (array ? capabilities.arraySlots > 0 : capabilities.allowsRegions));
			var kind = replaces ? (array ? 1 : 0) : entry.kind;
			var identity:Dynamic = replaces ? replacement : entry.unit;
			// Be conservative about crossing 2D/array paths. The real batcher can sometimes use
			// individual 2D copies; never count such a transition as a guaranteed free merge.
			var capacity = capabilities != null ? (kind == 1 ? capabilities.arraySlots : capabilities.textureSlots) : sample.capacity;
			if (previousKind != kind || (!slots.exists(identity) && count >= capacity)) {
				batches++; slots = new ObjectMap(); count = 0; previousKind = kind;
			}
			if (!slots.exists(identity)) { slots.set(identity,true); count++; }
		}
		return batches;
	}
	private function remove(sample:BenefitWindow):Void {
		samples.remove(sample); keys.remove(sample.key); windows--; entries -= sample.sequence.length;
		for (entry in sample.sequence) {
			var adjacent = byData.get(entry.data);
			if (adjacent != null) { adjacent.remove(sample); if (adjacent.length == 0) byData.remove(entry.data); }
		}
	}
	public function clear():Void { samples = []; keys = new Map(); byData = new ObjectMap(); windows = entries = 0; contextKey = null; }
}

typedef ResidencyEstimate = {accepted:Bool,savedDraws:Float,ratio:Float,bytes:Int};
private class BenefitWindow {
	public var key:String;
	public var sequence:Array<BenefitEntry>;
	public var capacity:Int;
	public var capabilities:TextureBatchCapabilities;
	public var breaks:Int;
	public var firstFrame:Int;
	public var lastFrame:Int;
	public var usedFrames:Int = 1;
	public var lastTime:Float;
	public function new(key:String, sources:Array<TextureData>, capacity:Int, breaks:Int, frame:Int, time:Float, capabilities:TextureBatchCapabilities) {
		this.key = key; this.capacity = capacity; this.breaks = breaks; this.capabilities = capabilities;
		firstFrame = lastFrame = frame; lastTime = time;
		sequence = [for (data in sources) new BenefitEntry(data,capabilities)];
	}
}
@:access(gxe.assets._internal.ResidencyCostModel)
private class BenefitEntry {
	public var data:TextureData;
	public var revision:Int;
	public var width:Int;
	public var height:Int;
	public var pma:Bool;
	public var family:gx.textures.TextureArrayFamily;
	public var layer:Int;
	public var consent:Bool;
	public var automatic:Bool;
	public var unit:Dynamic;
	public var kind:Int;
	public function new(data:TextureData, capabilities:TextureBatchCapabilities) {
		this.data = data; revision = data.contentRevision; width = data.width; height = data.height;
		pma = data.premultipliedAlpha; family = data.arrayFamily; layer = data.arrayFamilyLayer;
		consent = data.allowFamilyPlacement; automatic=data.automaticBatching; unit = ResidencyCostModel.unit(data,capabilities);
		var backing = ResidencyCostModel.backingData(data,capabilities);
		kind = backing.arrayFamily != null && (capabilities == null || capabilities.arraySlots > 0) ? 1 : 0;
	}
}
