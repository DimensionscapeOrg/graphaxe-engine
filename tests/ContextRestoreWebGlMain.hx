package;

import gx.display.Sprite;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gxe.assets.AssetResidency;
import gxe.display3d.Image3D;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import utest.Assert;

class ContextRestoreWebGlMain {
	static function main():Void {
		var runner = new utest.Runner();runner.addCase(new EngineContextRestoreTest());
		new utest.ui.text.PrintReport(runner);runner.run();
	}
}

@:access(gxe.assets.AssetResidency)
@:access(gxe.rendering.Basic3DRenderer)
private class EngineContextRestoreTest extends cases.rendering.ContextRestoreWebGlTest {
	var renderer:Basic3DRenderer;
	var residency:AssetResidency;
	var ticket:gxe.assets.BatchShaderWarmup;
	var restores:Int;
	override public function extendScene(runtime:GraphaxeRuntime, root:Sprite):Void->Void {
		restores = 0;
		renderer = new Basic3DRenderer();
		residency = new AssetResidency();residency.attach(runtime);
		residency.options.minimumAgeSeconds = 0;residency.options.minimumUsedFrames = 1;
		residency.options.requireBatchBenefitEvidence = false;residency.options.maintenanceMilliseconds = 100;
		residency.promotionMode = Immediate;
		ticket = residency.requestBatchShaders([new gx.rendering.BatchShaderVariant(gx.rendering.TextureBatchMode.SINGLE, 1)]);
		var texture = Texture.fromColor(8, 8, 0xCC8844), other = Texture.fromColor(8, 8, 0x44CC88), view = new View3D(40, 24, renderer);
		for (i in 0...2) {var icon = new gx.display.Image(i == 0 ? texture : other);icon.x = i * 12;icon.y = 52;root.addChild(icon);}
		view.x = 48;view.setRenderer(renderer, true);root.addChild(view);
		for (i in 0...4) {
			var image = new Image3D(texture, 10, 10);image.z = 100;image.x = (i % 2) * 12 - 6;image.y = Std.int(i / 2) * 12 - 6;
			view.add3DChild(image);
		}
		return function() {ticket.dispose();residency.detach();view.removeFromParent(true);texture.dispose();other.dispose();};
	}
	override public function checkLost(runtime:GraphaxeRuntime):Void {
		Assert.isFalse(ticket.available);Assert.isFalse(ticket.ready);
		var rejected = false;try ticket.prepare() catch (_:gx.errors.StateError) rejected = true;
		Assert.isTrue(rejected, "Warmup tickets cannot touch a lost context");
		rejected = false;try renderer.warmup(runtime) catch (_:gx.errors.StateError) rejected = true;
		Assert.isTrue(rejected, "3D warmup cannot touch a lost context");
		Assert.isFalse(renderer.canWarmShaders(runtime));
		Assert.isFalse(renderer.hasColdShaders(runtime));
		Assert.isFalse(renderer.prepareModelShader(runtime,new gxe.rendering.ModelShaderVariant(true,false)),"Explicit model preparation cannot touch a lost context");
	}
	override public function checkRestored(runtime:GraphaxeRuntime):Void {
		restores++;
		Assert.equals(runtime.getTextureGenerationContext(), renderer.resourceContext);
		Assert.equals(runtime.getTextureGenerationContext().getTextureGeneration(), renderer.resourceGeneration);
		Assert.isTrue(renderer.shaderCompilationCount > restores, "3D shaders rebuilt for the restored context");
		Assert.equals(restores, residency.stats.contextResets, "Residency reconciles each real context reset once");
		Assert.isTrue(residency.stats.recoveryRetirements >= restores, "Published managed backing retires after each real loss");
		Assert.isTrue(ticket.available);ticket.prepare();Assert.isTrue(ticket.ready);
	}
}
