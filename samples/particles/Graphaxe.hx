package;

import gx.build.Project;
import gx.build.ProjectSpec;
import gx.build.ProjectSpec.AssetDecoderSource;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.AssetTextureMode;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

class Graphaxe
{
	public static final project:ProjectSpec = Project
		.named("Main")
		.source("src")
		.source("../../src")
		.identity("graphaxe-engine-particles", "graphaxe-engine Particles")
		.packageName("org.graphaxe.engine.samples.particles")
		.window(function(window)
		{
			window.size(960, 540);
			window.resizable();
			window.allowHighDPI();
			window.background(0x2A3A24);
		})
		.graphaxe(function(runtime)
		{
			runtime.size(960, 540);
			// A wider screen, such as a phone's, shows more of the world rather than bars
			runtime.scaleMode(ScaleMode.EXPAND);
			runtime.stageAlign(StageAlign.TOP_LEFT);
		})
		.rawXml('<window orientation="landscape" if="mobile" />')
		.asset(AssetRule.texture("art", AssetTextureMode.RAW))
		.asset(AssetRule.texture("pex", AssetTextureMode.RAW))
		.asset(AssetRule.copy("effects"))
		.assetCatalog(function(catalog)
		{
			catalog.packageName("particles.assets");
			catalog.bundle("everything", ["art/**", "effects/**", "pex/**"]);
			// A JSON effect loads as an effect, ready to play
			catalog.decoder("effects/*", "gxe.particles.ParticleEffectSpec", "gxe.particles.ParticleEffectSpec.fromJson", AssetDecoderSource.JSON);
		})
		.done();
}
