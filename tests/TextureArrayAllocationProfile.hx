package;

import gx.display.Image;
import gx.display.Sprite;
import gx.events.Event;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureReplica;
import gx.textures.TexturePayloadSnapshot;
import gx.utils.TimeTools;
import gxe.assets.AssetResidency;
#if (sys && telemetry && !macro)
import gx.telemetry._internal.ZoneRecorder;
#end

/** Explicit preparation diagnostic, not engine admission policy. One array allocation per real
 * frame, followed by paced fills and an actual display. Uses existing profiler zones; no finish,
 * readback or IO within the timed allocation. Requires an isolated runtime without profiler sinks.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.rendering.GLRenderContext)
class TextureArrayAllocationProfile extends Sprite {
	#if (sys && telemetry && !macro)
	var owner:GraphaxeRuntime;
	var assets:AssetResidency;
	var gl:gx._internal.lime.rendering.GLRenderContext;
	var previousEnabled:Bool;
	var groups:Array<{id:String,textures:Array<Texture>,reference:gx.display.BitmapData}> = [];
	var images:Array<Image> = [];
	var replicas:Array<TextureReplica> = [];
	var family:TextureArrayFamily;
	var target:gx.textures.RenderTexture;
	var samples:Array<Dynamic> = [];
	var errors:Array<String> = [];
	var index=0;
	var group=0;
	var phase="allocate";
	var frames=0;
	var checks=0;
	var roundStarted=0.;
	var samplesPerGroup:Int;
	var warmups=8;
	var result:Dynamic;
	var initialX:Float;
	public function new(owner:GraphaxeRuntime,assets:AssetResidency,samplesPerGroup:Int=96) {
		super();this.owner=owner;this.assets=assets;this.samplesPerGroup=samplesPerGroup;gl=cast owner.context;
		if(samplesPerGroup<2 || samplesPerGroup>256)throw "Allocation sample count must be 2..256.";
		if(owner.telemetry.hasSinks() || ZoneRecorder.active)throw "Use an isolated runtime without another profiler recorder.";
		previousEnabled=assets.enabled;gl.prepareTextureUploads();
		var path=Sys.getEnv("GX_TEXTURE_BENCHMARK_MANIFEST");if(path==null)throw "Set GX_TEXTURE_BENCHMARK_MANIFEST.";
		var manifest:Dynamic=haxe.Json.parse(sys.io.File.getContent(path));
		target=owner.createRenderTexture(512,320,true,false,1);
		var raw=[for(i in 0...36)Texture.fromColor(64,64,(0x345678+i*1723)&0xFFFFFF,1,new gx.textures.TextureOptions(1,false))];
		for(i in 0...36){var image=new Image(raw[i]);image.x=i%8*64;image.y=Std.int(i/8)*64;image.width=image.height=64;images.push(image);addChild(image);}
		groups.push({id:"raw64",textures:raw,reference:null});
		for(id in ["equipment102","reticles256_stress"])for(dataset in (cast manifest.datasets:Array<Dynamic>))if(dataset.id==id)
			groups.push({id:id,textures:[for(item in (cast dataset.items:Array<Dynamic>))Texture.fromKtx2Bytes(sys.io.File.getBytes(item.bc7))],reference:null});
		require(groups.length==3,"Expected three allocation cohorts.");
		assets.enabled=false;
		for(cohort in groups) {
			require(cohort.textures.length==36,"Expected 36 compatible textures per cohort.");
			for(texture in cohort.textures){texture.data.automaticBatching=false;gl.prepareTexture(texture);}
			show(cohort.textures);renderReference();cohort.reference=gl.captureRenderTarget(target.renderTarget);
		}
		checkYieldZones(false);checkYieldZones(true);
		addEventListener(Event.ADDED_TO_STAGE,function(_:Event){initialX=x;});addEventListener(Event.ENTER_FRAME,tick);
	}
	function checkYieldZones(invalid:Bool):Void {
		var probe=new TextureArrayFamily("allocation-zone-probe"),copy:TextureReplica=null;
		if(!invalid){copy=new TextureReplica(groups[0].textures[0].data);probe.addTextureDataBatch([copy.texture.data]);}
		ZoneRecorder.setActive(true);ZoneRecorder.takeFramePayload();
		var rejected=false;try gl.prepareTextureArray(probe,0)catch(_:Dynamic)rejected=true;
		var payload=ZoneRecorder.takeFramePayload();ZoneRecorder.setActive(false);
		gl.cancelTextureArrayPreparation(probe);probe.dispose();if(copy!=null)copy.dispose();
		require(rejected==invalid,"Allocation validation must reject only the invalid probe.");
		var zones:Array<Array<Int>>=payload.zones;
		require(payload.mismatches==0 && payload.dropped==0 && zones.length==2 && zones[0][1]==1 && zones[1][1]==0,"Yield/error paths must close validation and allocation zones.");
	}
	function require(value:Bool,message:String):Void {checks++;if(!value)throw message;}
	function show(textures:Array<Texture>):Void {
		for(i in 0...images.length){images[i].texture=textures[i];images[i].width=images[i].height=64;}
	}
	function renderReference():Void {
		new gx.rendering.Painter().renderToTarget(this,gl,target.renderTarget,512,320,new gx.math.Matrix(),1,0x193547,1,true);
	}
	function tick(_:Event):Void {
		frames++;x=initialX+(frames%2)*.125;
		try {
			if(phase=="allocate"){allocate();return;}
			if(TimeTools.nowSeconds()-roundStarted>10)throw "Array fill timed out.";
			if(phase=="fill") {
				var step=gl.prepareTextureArray(family,262144);require(step.uploadedBytes<=262144 && step.allocatedBytes==0,"Fill exceeded its allowance or reallocated.");
				if(step.complete){show([for(replica in replicas)replica.texture]);phase="present";}return;
			}
			// The complete family has been displayed by the main renderer once.
			var round=Std.int(index/groups.length);
			if(round==0 || round==warmups+samplesPerGroup-1) {
				var oldX=x,oldY=y;x=y=0;renderReference();x=oldX;y=oldY;
				var actual=gl.captureRenderTarget(target.renderTarget),reference=groups[group].reference,same=true;
				for(y in 0...320)for(x in 0...512)if(actual.getPixel32(x,y)!=reference.getPixel32(x,y))same=false;
				actual.dispose();require(same,"Allocated/final array pixels differ.");
			}
			require(lime.graphics.opengl.GL.getError()==lime.graphics.opengl.GL.NO_ERROR,"GL error after prepared family draw.");
			retire();index++;if(index==groups.length*(warmups+samplesPerGroup))finish();else phase="allocate";
		} catch(error:Dynamic){ZoneRecorder.setActive(false);errors.push(Std.string(error));finish();}
	}
	function allocate():Void {
		var round=Std.int(index/groups.length),offset=index%groups.length;
		group=round%2==0 ? offset : groups.length-1-offset;
		var cohort=groups[group];show(cohort.textures);
		replicas=[for(texture in cohort.textures)new TextureReplica(texture.data)];family=new TextureArrayFamily("allocation-profile-"+index);
		family.addTextureDataBatch([for(replica in replicas)replica.texture.data]);
		roundStarted=TimeTools.nowSeconds();
		ZoneRecorder.setActive(true);ZoneRecorder.takeFramePayload();ZoneRecorder.resendNames();
		var start=TimeTools.nowSeconds(),step=gl.prepareTextureArray(family,262144),elapsed=(TimeTools.nowSeconds()-start)*1000;
		var payload=ZoneRecorder.takeFramePayload();ZoneRecorder.setActive(false);
		require(payload.mismatches==0 && payload.dropped==0,"Allocation profiler zones are unbalanced or truncated.");
		var names:Map<Int,String>=[],phases:Dynamic={};
		for(pair in (cast payload.names:Array<Array<Dynamic>>))names.set(pair[0],pair[1]);
		for(zone in (cast payload.zones:Array<Array<Int>>)) {
			var name=names.get(zone[0]);if(name!=null && StringTools.startsWith(name,"texture.array.")) {
				var key=name.substr(14),previous:Null<Float>=Reflect.field(phases,key);Reflect.setField(phases,key,(previous!=null ? previous : 0)+zone[3]/1000.);
			}
		}
		for(name in ["allocate","validate","create","precheck","setup","storage","errors","verify","register"])require(Reflect.hasField(phases,name),"Missing allocation phase: "+name);
		require(step.allocatedBytes==TexturePayloadSnapshot.storageBytes(cohort.textures[0].data)*36 && step.uploadedBytes==0 && !step.complete,"Allocation and fills must stay separate.");
		samples.push({cohort:cohort.id,warmup:round<warmups,round:round,totalMilliseconds:elapsed,phases:phases,bytes:step.allocatedBytes});
		phase="fill";
	}
	function retire():Void {
		if(groups.length>0)show(groups[group].textures);
		if(family!=null){gl.cancelTextureArrayPreparation(family);family.dispose();family=null;}
		for(replica in replicas)replica.dispose();replicas=[];
	}
	function finish():Void {
		removeEventListener(Event.ENTER_FRAME,tick);ZoneRecorder.setActive(false);retire();assets.enabled=previousEnabled;
		result={complete:true,success:errors.length==0 && index==groups.length*(warmups+samplesPerGroup),errors:errors,checks:checks,
			renderer:gl.contextRendererSummary,version:gl.contextVersionSummary,targetFrameRate:owner.targetFrameRate,frames:frames,
			warmupsPerGroup:warmups,samplesPerGroup:samplesPerGroup,samples:samples,
			measurement:"Existing profiler zones (microsecond resolution), CPU wall time; fills/display/readbacks/IO excluded; no GPU finish",
			policy:"Explicit allocation diagnostic, not automatic admission timing or a hard deadline guarantee"};
		var path=Sys.getEnv("GX_ALLOCATION_PROFILE_REPORT");if(path!=null)sys.io.File.saveContent(path,haxe.Json.stringify(result));
	}
	public function snapshot():Dynamic return result!=null ? result : {complete:false,index:index,phase:phase,frames:frames};
	override public function dispose():Void {
		removeEventListener(Event.ENTER_FRAME,tick);ZoneRecorder.setActive(false);retire();assets.enabled=previousEnabled;super.dispose();
		for(cohort in groups){for(texture in cohort.textures)texture.dispose();cohort.reference.dispose();}target.dispose();
	}
	#else
	public function new(owner:GraphaxeRuntime,assets:AssetResidency,samplesPerGroup:Int=96){super();throw "Allocation profile requires a native telemetry build.";}
	public function snapshot():Dynamic return null;
	#end
}
