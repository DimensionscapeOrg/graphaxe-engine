package;

import gx.math.Rectangle;
import gx.rendering.TextureBinding;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TexturePlacement;

class ExternalTextureBindingSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	static function main():Void {
		var source=Texture.fromColor(8,4,0x112233),page=Texture.fromColor(32,16,0x112233),binding=new TextureBinding();
		var placement=new TexturePlacement(source.data,page,new Rectangle(4,6,8,4));source.data.setPlacement(placement);
		check(binding.resolve(source)==binding && binding.backing==page && binding.placed,"Scratch binding resolves current packed source");
		check(binding.offsetU==.125 && binding.offsetV==.375 && binding.scaleU==.25 && binding.scaleV==.25,"Root-source UV transform");
		check(binding.clampRegion && binding.minU==4.5/32 && binding.maxU==11.5/32 && binding.minV==6.5/16 && binding.maxV==9.5/16,"Original root texel centers bound linear filtering");
		check(binding.resolve(source,false,false).backing==source && !binding.placed,"Region-incapable shader keeps original source");
		check(binding.resolve(source,false,true,true).backing==source,"Repeating sampler keeps original source");
		var sub=Texture.fromTexture(source,new Rectangle(1,1,3,2),null,true);
		check(binding.resolve(sub).backing==page && binding.source==sub && binding.offsetU==.125,"Rotated views still use complete root-source transform");
		source.data.automaticBatching=false;check(binding.resolve(source).backing==source,"Opt-out takes effect before maintenance");source.data.automaticBatching=true;
		@:privateAccess source.data.__updatePixelRegion(0,0,1,1,haxe.io.Bytes.ofHex("112233FF"));
		check(binding.resolve(source).backing==source,"Same-frame source revision rejects stale pixels");
		placement.retire();placement=new TexturePlacement(source.data,page,new Rectangle(4,6,8,4));source.data.setPlacement(placement);
		var family=new TextureArrayFamily("external-binding");family.addTexture(page);
		check(binding.resolve(source,true).backing==page && binding.arrayLayer==0,"Explicit array-capable path reports actual layer");
		check(binding.resolve(source,false).backing==source && binding.arrayLayer==-1,"Array-incapable shader never samples array layer as 2D");
		placement.retire();family.dispose();page.dispose();
		var identity=Texture.fromColor(8,4,0);placement=new TexturePlacement(source.data,identity,new Rectangle(0,0,8,4));source.data.setPlacement(placement);
		check(binding.resolve(source,false,false).backing==identity && !binding.clampRegion,"Identity placement needs no region transport");
		identity.dispose();check(binding.resolve(source).backing==source,"Disposed backing immediately falls back");
		check(binding.resolve(null).source==null && binding.backing==null && binding.handle==null && !binding.placed && binding.scaleU==1,"Scratch reset clears all prior state");
		placement.retire();sub.dispose();source.dispose();check(binding.resolve(source).source==null,"Disposed source produces no binding");
		trace('ExternalTextureBindingSmoke: $checks checks passed');
	}
}
