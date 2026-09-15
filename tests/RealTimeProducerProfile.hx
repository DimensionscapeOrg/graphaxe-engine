package;

import gx.display.BitmapData;
import gx.display.Image;
import gx.display.Sprite;
import gx.events.Event;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.TextureTreeOptions;
import gx.textures.TextureSmoothing;
import gx.ui.Theme;
import gx.ui.ThemeSkinSource;
import gx.utils.TimeTools;
import gxe.assets.AssetResidency;

/** Opt-in visible workload using the attached engine's real frame clock and default budgets.
 * No readbacks in measured frames, global font-cache reset, or synthesized draw evidence.
 */
class RealTimeProducerProfile extends Sprite {
	private var assets:AssetResidency;
	private var previousPressure:Null<Int>;
	private var themes:Array<LifetimeTheme>=[];
	private var skins:Array<Image>=[];
	private var labels:Array<TextField>=[];
	private var chat:TextField;
	private var start:Float=0;
	private var nextMutation:Float=.1;
	private var nextSample:Float=.5;
	private var frames=0;
	private var mutations=0;
	private var phase=0;
	private var promotedBeforePressure=false;
	private var pressureCleared=false;
	private var recovered=false;
	private var peakBytes=0;
	private var maxMaintenance:Float=0;
	private var samples:Array<Dynamic>=[];
	private var errors:Array<String>=[];
	public var result(default,null):Dynamic;
	public function new(assets:AssetResidency) {
		super();this.assets=assets;
		if(assets==null || !assets.enabled)throw new gx.errors.StateError("Producer workload requires an enabled, attached asset manager.");
		previousPressure=assets.memoryPressureBytes;
		addEventListener(Event.ADDED_TO_STAGE,build);
	}
	private function build(_:Event):Void {
		removeEventListener(Event.ADDED_TO_STAGE,build);
		for(i in 0...48) {
			var theme=new LifetimeTheme((0x193858+i*17191)&0xFFFFFF);themes.push(theme);
			var image=new Image(theme.getSkinTexture("card",runtime));image.x=i%8*80;image.y=Std.int(i/8)*50;
			image.textureSmoothing=TextureSmoothing.BILINEAR;
			image.width=78;image.height=48;skins.push(image);addChild(image);
			var label=new TextField(74,44,"Ship "+i,new TextFormat("Arial",14,0xD9F0FF,"left","top"));
			label.x=image.x+2;label.y=image.y+2;labels.push(label);addChild(label);
			label.textureSmoothing=TextureSmoothing.BILINEAR;
		}
		chat=new TextField(630,90,"Team: ready / ΩЖλ",new TextFormat("Arial",16,0xB8E9D3,"left","top"));
		chat.y=310;addChild(chat);start=TimeTools.nowSeconds();addEventListener(Event.ENTER_FRAME,tick);
		chat.textureSmoothing=TextureSmoothing.BILINEAR;
	}
	private function check(ok:Bool,label:String):Void {if(!ok && errors.indexOf(label)<0)errors.push(label);}
	private function tick(_:Event):Void {
		var elapsed=TimeTools.nowSeconds()-start,stats=assets.stats;frames++;
		peakBytes=Std.int(Math.max(peakBytes,stats.residentBytes));maxMaintenance=Math.max(maxMaintenance,stats.maintenanceMilliseconds);
		check(stats.lastPromotionBytes<=assets.options.maxPromotionBytesPerFrame,"Upload quota exceeded");
		check(stats.lastCpuCopyBytes<=assets.options.maxCpuCopyBytesPerFrame,"Copy quota exceeded");
		check(stats.residentBytes<=assets.options.maxResidentBytes,"Managed reservation quota exceeded");
		if(phase==0 && stats.promoted>0)promotedBeforePressure=true;
		if(phase==1 && stats.residentBytes==0)pressureCleared=true;
		if(phase==2 && stats.promoted>0)recovered=true;
		if(elapsed<6)for(i in 40...48)check(skins[i].texture.data.placement==null,"Short-lived source promoted before minimum age");
		if(phase==0 && elapsed>=3){assets.memoryPressureBytes=0;phase=1;}
		if(phase==1 && elapsed>=5){assets.memoryPressureBytes=null;phase=2;}
		if(elapsed>=nextMutation && elapsed<6) {
			nextMutation=elapsed+.1;mutations++;
			for(i in 40...48) {
				themes[i].tint=(0x413859+mutations*131+i*233)&0xFFFFFF;
				themes[i].invalidateTextureCache();skins[i].texture=themes[i].getSkinTexture("card",runtime);
				skins[i].width=78;skins[i].height=48;
				labels[i].text="HP "+(1000-mutations)+"\nReady";
			}
			chat.text="Team "+mutations+": "+["Ready / ΩЖλ","Ελληνικά / Русский","שלום / مرحبا","AVATAR fi ffi e\u0301"][mutations%4];
		}
		if(elapsed>=nextSample) {
			nextSample=elapsed+.5;samples.push({elapsed:elapsed,phase:phase,promoted:stats.promoted,
				reservedBytes:stats.residentBytes,tracked:stats.tracked,pressureEvictions:stats.pressureEvictions});
		}
		if(elapsed>=12) {
			check(promotedBeforePressure,"No witnessed promotion before pressure");check(pressureCleared,"Pressure never cleared managed backing");
			check(recovered,"Reusable peers did not recover after pressure");
			result={success:errors.length==0,errors:errors,elapsed:elapsed,frames:frames,mutations:mutations,
				promotedBeforePressure:promotedBeforePressure,pressureCleared:pressureCleared,recovered:recovered,
				peakReservedBytes:peakBytes,maxMaintenanceMilliseconds:maxMaintenance,deadlineExceededPasses:stats.deadlineExceededPasses,
				samples:samples,gpuTiming:false,readbacksDuringWorkload:false};
			removeEventListener(Event.ENTER_FRAME,tick);
		}
	}
	public function snapshot():Dynamic return result!=null ? result : {complete:false,elapsed:TimeTools.nowSeconds()-start,frames:frames};
	override public function dispose():Void {
		removeEventListener(Event.ENTER_FRAME,tick);assets.memoryPressureBytes=previousPressure;
		super.dispose();for(theme in themes)theme.invalidateTextureCache();
	}
}

private class LifetimeTheme extends Theme {
	public var tint:Int;
	public function new(tint:Int) {
		super();this.tint=tint;textureMode=PAGED_ATLAS;
		textureTreeOptions=new TextureTreeOptions(32,32,2,1,null,CPU,ADVANCED);
	}
	override public function buildTextureSkinSources():Array<ThemeSkinSource>
		return [ThemeSkinSource.fromBitmapData("card",function()return new BitmapData(24,24,true,0xFF000000|tint))];
}
