package gxe.assets._internal;

import haxe.ds.ObjectMap;
import gx.textures.TextureData;
import gx.rendering.TextureBatchCapabilities;
import gxe.assets.AssetResidencyOptions;

/** Bounded workload estimates, not driver timing or measured future savings. GXE policy only. */
class ResidencyCostModel {
	public var windows(default, null):Int = 0;
	public var entries(default, null):Int = 0;
	/** Structural/confirmation changes, not ordinary repeated observations or frequency drift. */
	public var revision(default, null):Int = 0;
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
		return store(key,sources,capacity,breaks,capabilities,0,null);
	}
	/** Separate ordered instance model; never replaces the active 2D context signature. */
	public function observeInstances(domain:String,key:String,sources:Array<TextureData>,draws:Int,arrays:Bool,maxInstances:Int):Bool {
		if(domain==null || sources==null || maxInstances<1 || draws<1)return false;
		var caps=new TextureBatchCapabilities(1,arrays ? 1 : 0,true,"models");
		return store("models:"+domain+":"+key+":"+caps.key+":"+maxInstances,sources,1,draws-1,caps,maxInstances,domain);
	}
	public function beginInstances(domain:String,enabled:Bool,arrays:Bool,maxInstances:Int):Void {
		if(domain==null)return;
		var index=samples.length;
		while(index>0) {
			var sample=samples[--index];
			if(sample.domain==domain && (!enabled || sample.instanceLimit!=maxInstances
				|| (sample.capabilities.arraySlots>0)!=arrays))remove(sample);
		}
	}
	private function store(key:String,sources:Array<TextureData>,capacity:Int,breaks:Int,capabilities:TextureBatchCapabilities,instanceLimit:Int,domain:String):Bool {
		if (sources.length < 2 || sources.length > options.maxBenefitEntries || capacity < 1 || breaks < (instanceLimit>0 ? 0 : 1)) return false;
		var sample = keys.get(key);
		if (sample != null && (!valid(sample) || !matchesSources(sample,sources,capabilities) || sample.breaks!=breaks || sample.capacity!=capacity)) { remove(sample); sample = null; }
		if (sample == null) {
			sample = new BenefitWindow(key,sources,capacity,breaks,frame,time,capabilities,instanceLimit,domain);
			// Only trust windows whose representation model explains observed submissions.
			// Unknown modes/selector constraints are deferred, never assumed cheap.
			if (simulate(sample,null,false) != breaks+1) return false;
			while (samples.length >= options.maxBenefitWindows || entries+sources.length > options.maxBenefitEntries) remove(samples[0]);
			keys.set(key,sample); samples.push(sample); windows++; entries += sources.length; revision++;
			var seen = new ObjectMap<TextureData,Bool>();
			for (data in sources) if (!seen.exists(data)) {
				seen.set(data,true); var adjacent = byData.get(data);
				if (adjacent == null) { adjacent = []; byData.set(data,adjacent); }
				adjacent.push(sample);
			}
		} else if (sample.lastFrame != frame) {
			sample.usedFrames++;
			if(sample.usedFrames==options.minimumBenefitFrames)revision++;
		}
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
			if (used) {
				sample.usedFrames++;
				if(sample.usedFrames==options.minimumBenefitFrames)revision++;
				sample.lastFrame = frame; sample.lastTime = time;
			}
		}
	}
	public function hasBenefit(data:TextureData):Bool {
		if(data==null || data.disposed || !data.automaticBatching)return false;
		var adjacent = byData.get(data); if (adjacent == null) return false;
		for (sample in adjacent) if (sample.usedFrames >= options.minimumBenefitFrames && valid(sample)) return true;
		return false;
	}
	/** One read-only query: validate each shared window once, never memoize across
	 * queries/frames or backend callbacks. Source changes remain visible immediately.
	 */
	public function benefitMask(sources:Array<TextureData>):Array<Bool> {
		var checked=new ObjectMap<BenefitWindow,Bool>(),result:Array<Bool>=[];
		for(data in sources) {
			var accepted=false;
			if(data!=null && !data.disposed && data.automaticBatching) {
				var adjacent=byData.get(data);
				if(adjacent!=null)for(sample in adjacent)if(sample.usedFrames>=options.minimumBenefitFrames) {
					var state=checked.get(sample);
					if(state==null){state=valid(sample);checked.set(sample,state);}
					if(state){accepted=true;break;}
				}
			}
			result.push(accepted);
		}
		return result;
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
	/** Exact standard variants predicted by witnessed texture-slot segmentation.
	 * Changed sequences that leave one ordinary 2D source also require the fast-quad fallback.
	 * Null means the bounded description set overflowed, not an empty/ready plan.
	 * SDF, custom, legacy and 3D evidence cannot justify standard shader preparation.
	 * Geometry/material splits and unseen future orders remain outside this forecast.
	 */
	public function replacementBatchShaders(selected:Array<TextureData>,array:Bool,limit:Int):Array<gx.rendering.BatchShaderVariant> {
		var selectedSet=new ObjectMap<TextureData,Bool>(),touched=new ObjectMap<BenefitWindow,Bool>();
		for(data in selected) {
			selectedSet.set(data,true);var adjacent=byData.get(data);
			if(adjacent!=null)for(sample in adjacent)touched.set(sample,true);
		}
		var variants:Array<gx.rendering.BatchShaderVariant>=[],keys=new haxe.ds.IntMap<Bool>();
		function add(kind:Int,count:Int,fastQuad:Bool=false):Bool {
			if(count==0)return true;
			if(count>256)return false;
			var mode:gx.rendering.TextureBatchMode=kind==1 ? (count==1 ? TEXTURE_ARRAY : MULTI_ARRAY_SAMPLER) : (count==1 ? SINGLE : MULTI_SAMPLER);
			var variant=new gx.rendering.BatchShaderVariant(mode,count,fastQuad),key=variant.key;if(keys.exists(key))return true;
			if(variants.length>=limit)return false;
			variants.push(variant);keys.set(key,true);return true;
		}
		for(sample in touched.keys())if(sample.instanceLimit==0 && sample.capabilities!=null && sample.capabilities.standardBatchShaders
			&& sample.usedFrames>=options.minimumBenefitFrames && valid(sample)) {
			var caps=sample.capabilities,slots=new ObjectMap<Dynamic,Int>(),count=0,kind=-1,replacement={},changed=false;
			for(entry in sample.sequence)if(selectedSet.exists(entry.data) && (array ? caps.arraySlots>0 : entry.region)){changed=true;break;}
			for(entry in sample.sequence) {
				var replaces=selectedSet.exists(entry.data) && (array ? caps.arraySlots>0 : entry.region);
				var nextKind=replaces ? (array ? 1 : 0) : entry.kind,identity:Dynamic=replaces ? replacement : entry.unit;
				var capacity=nextKind==1 ? caps.arraySlots : caps.textureSlots;
				if(kind!=nextKind || !fits(slots,identity,entry.sampling,count,capacity)) {
					if(!add(kind,count) || (changed && kind==0 && count==1 && !add(kind,count,true)))return null;
					slots=new ObjectMap();count=0;kind=nextKind;
				}
				if(take(slots,identity,entry.sampling))count++;
			}
			if(!add(kind,count) || (changed && kind==0 && count==1 && !add(kind,count,true)))return null;
		}
		variants.sort(function(a,b)return a.key-b.key);return variants;
	}
	private function valid(sample:BenefitWindow):Bool {
		if(sample.invalidated)return false;
		if (time-sample.lastTime > options.benefitEvidenceSeconds) return false;
		for (entry in sample.sequence) {
			var data = entry.data;
			if (data.disposed || data.automaticBatching != entry.automatic || data.contentRevision != entry.revision
				|| (entry.payload!=null && !entry.payload.matches())
				|| data.width != entry.width || data.height != entry.height || data.premultipliedAlpha != entry.pma
				|| data.arrayFamily != entry.family || data.arrayFamilyLayer != entry.layer || data.allowFamilyPlacement != entry.consent
				|| unit(data,sample.capabilities,sample.instanceLimit>0,entry.region) != entry.unit) {
				sample.invalidated=true;revision++;return false;
			}
		}
		return true;
	}
	/** GPU paths for a renderer's witnessed compatible opaque runs after replacement.
	 * Bits use ModelShaderVariant.key. No CPU inference and no generic sampler model.
	 */
	public function replacementModelShaderMask(selected:Array<TextureData>,array:Bool,domain:String,arraysAllowed:Bool):Int {
		var chosen=new ObjectMap<TextureData,Bool>(),touched=new ObjectMap<BenefitWindow,Bool>();
		for(data in selected){chosen.set(data,true);var peers=byData.get(data);if(peers!=null)for(sample in peers)touched.set(sample,true);}
		var mask=0;
		function add(kind:Int,count:Int):Void if(count>0)mask|=1<<((kind==1 ? 3 : 2)+(count>1 ? 4 : 0));
		for(sample in touched.keys())if(sample.instanceLimit>0 && sample.domain==domain
			&& (sample.capabilities.arraySlots>0)==arraysAllowed && sample.usedFrames>=options.minimumBenefitFrames && valid(sample)) {
			var replacement={},previous:Dynamic=null,kind=-1,count=0;
			for(entry in sample.sequence) {
				var replaces=chosen.exists(entry.data) && (!array || arraysAllowed);
				var identity:Dynamic=replaces ? replacement : entry.unit,nextKind=replaces ? (array ? 1 : 0) : entry.kind;
				if(count==0 || identity!=previous || kind!=nextKind || count>=sample.instanceLimit){add(kind,count);count=0;kind=nextKind;previous=identity;}
				count++;
			}
			add(kind,count);
		}
		return mask;
	}
	private static function matchesSources(sample:BenefitWindow,sources:Array<TextureData>,capabilities:TextureBatchCapabilities):Bool {
		if(sample.sequence.length!=sources.length)return false;
		for(i in 0...sources.length) {
			var entry=sample.sequence[i];
			if(entry.data!=sources[i] || (capabilities!=null && (entry.sampling!=capabilities.samplingOf(i) || entry.region!=capabilities.allowsRegion(i))))return false;
		}
		return true;
	}
	/** Whether a draw can take one more picture: its page or array has a slot, sampled the same way, or there is one left. */
	private static function fits(slots:ObjectMap<Dynamic,Int>,identity:Dynamic,sampling:Int,count:Int,capacity:Int):Bool {
		if(!slots.exists(identity))return count<capacity;
		var taken=slots.get(identity);
		return taken==sampling || taken==TextureBatchCapabilities.SAMPLED_ANY_WAY || sampling==TextureBatchCapabilities.SAMPLED_ANY_WAY;
	}
	/** Whether that took a slot of its own. */
	private static function take(slots:ObjectMap<Dynamic,Int>,identity:Dynamic,sampling:Int):Bool {
		if(slots.exists(identity))return false;
		slots.set(identity,sampling);return true;
	}
	private static function unit(data:TextureData, ?capabilities:TextureBatchCapabilities,external:Bool=false,region:Bool=true):Dynamic {
		var backing = backingData(data,capabilities,external,region);
		return backing.arrayFamily != null && (capabilities == null || capabilities.arraySlots > 0) ? cast backing.arrayFamily : cast backing;
	}
	private static function backingData(data:TextureData, ?capabilities:TextureBatchCapabilities,external:Bool=false,region:Bool=true):TextureData {
		var placement = data.placement;
		return placement != null && placement.valid && (region || placement.identityUV)
			&& (!external || capabilities.arraySlots>0 || placement.backing.data.arrayFamily==null)
			? placement.backing.data : data;
	}
	private static function simulate(sample:BenefitWindow, selected:ObjectMap<TextureData,Bool>, array:Bool):Int {
		if(sample.instanceLimit>0)return simulateInstances(sample,selected,array);
		var slots = new ObjectMap<Dynamic,Int>(), count = 0, batches = 0, previousKind = -1;
		var replacement = {};
		for (entry in sample.sequence) {
			var capabilities = sample.capabilities;
			var replaces = selected != null && selected.exists(entry.data)
				&& (array ? capabilities == null || capabilities.arraySlots > 0 : entry.region);
			var kind = replaces ? (array ? 1 : 0) : entry.kind;
			var identity:Dynamic = replaces ? replacement : entry.unit;
			// Be conservative about crossing 2D/array paths. The real batcher can sometimes use
			// individual 2D copies; never count such a transition as a guaranteed free merge.
			var capacity = capabilities != null ? (kind == 1 ? capabilities.arraySlots : capabilities.textureSlots) : sample.capacity;
			if (previousKind != kind || !fits(slots,identity,entry.sampling,count,capacity)) {
				batches++; slots = new ObjectMap(); count = 0; previousKind = kind;
			}
			if (take(slots,identity,entry.sampling)) count++;
		}
		return batches;
	}
	private static function simulateInstances(sample:BenefitWindow,selected:ObjectMap<TextureData,Bool>,array:Bool):Int {
		var replacement={},previous:Dynamic=null,previousKind=-1,count=0,draws=0;
		for(entry in sample.sequence) {
			var replaces=selected!=null && selected.exists(entry.data) && (!array || sample.capabilities.arraySlots>0);
			var identity:Dynamic=replaces ? replacement : entry.unit,kind=replaces ? (array ? 1 : 0) : entry.kind;
			if(count==0 || identity!=previous || kind!=previousKind || count>=sample.instanceLimit) {
				draws++;count=0;previous=identity;previousKind=kind;
			}
			count++;
		}
		return draws;
	}
	private function remove(sample:BenefitWindow):Void {
		revision++;
		samples.remove(sample); keys.remove(sample.key); windows--; entries -= sample.sequence.length;
		for (entry in sample.sequence) {
			var adjacent = byData.get(entry.data);
			if (adjacent != null) { adjacent.remove(sample); if (adjacent.length == 0) byData.remove(entry.data); }
		}
	}
	public function clear():Void { revision++; samples = []; keys = new Map(); byData = new ObjectMap(); windows = entries = 0; contextKey = null; }
}

typedef ResidencyEstimate = {accepted:Bool,savedDraws:Float,ratio:Float,bytes:Int};
private class BenefitWindow {
	public var invalidated:Bool=false;
	public var key:String;
	public var sequence:Array<BenefitEntry>;
	public var capacity:Int;
	public var capabilities:TextureBatchCapabilities;
	public var instanceLimit:Int;
	public var domain:String;
	public var breaks:Int;
	public var firstFrame:Int;
	public var lastFrame:Int;
	public var usedFrames:Int = 1;
	public var lastTime:Float;
	public function new(key:String, sources:Array<TextureData>, capacity:Int, breaks:Int, frame:Int, time:Float, capabilities:TextureBatchCapabilities,instanceLimit:Int,domain:String) {
		this.key = key; this.capacity = capacity; this.breaks = breaks; this.capabilities = capabilities;
		this.instanceLimit=instanceLimit;this.domain=domain;
		firstFrame = lastFrame = frame; lastTime = time;
		sequence = [for (index in 0...sources.length) new BenefitEntry(sources[index],index,capabilities,instanceLimit>0)];
	}
}
@:access(gxe.assets._internal.ResidencyCostModel)
private class BenefitEntry {
	public var payload:gx.textures.TexturePayloadSnapshot;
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
	/** How it's sampled, by the number Graphaxe tells: one page or array is sampled one way in a draw. */
	public var sampling:Int;
	/** Whether it could be drawn from a part of a page here. */
	public var region:Bool;
	public function new(data:TextureData, index:Int, capabilities:TextureBatchCapabilities,external:Bool) {
		sampling = capabilities != null ? capabilities.samplingOf(index) : 0; region = capabilities == null || capabilities.allowsRegion(index);
		this.data = data; revision = data.contentRevision; width = data.width; height = data.height;
		if((data.isCompressed() || data.uploadOnly) && gx.textures.TexturePayloadSnapshot.canBorrow(data))payload=new gx.textures.TexturePayloadSnapshot(data);
		pma = data.premultipliedAlpha; family = data.arrayFamily; layer = data.arrayFamilyLayer;
		consent = data.allowFamilyPlacement; automatic=data.automaticBatching; unit = ResidencyCostModel.unit(data,capabilities,external,region);
		var backing = ResidencyCostModel.backingData(data,capabilities,external,region);
		kind = backing.arrayFamily != null && (capabilities == null || capabilities.arraySlots > 0) ? 1 : 0;
	}
}
