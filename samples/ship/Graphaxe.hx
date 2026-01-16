package;

import gx.build.Project;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

class Graphaxe
{
	public static final project:ProjectSpec = Project
		.named("Main")
		.source("src")
		.source("../../src")
		.identity("graphaxe-engine-ship", "graphaxe-engine Ship")
		.asset(AssetRule.copy("models/ship.glb"))
		.asset(AssetRule.copy("models/ship.png"))
		.window(function(window)
		{
			window.size(960, 540);
			window.resizable();
			window.allowHighDPI();
			window.background(0x0B121C);
			window.depthBuffer();
			window.stencilBuffer();
		})
		.graphaxe(function(runtime)
		{
			runtime.size(960, 540);
			runtime.scaleMode(ScaleMode.SHOW_ALL);
			runtime.stageAlign(StageAlign.TOP_LEFT);
		})
		.assetCatalog(function(catalog)
		{
			catalog.packageName("ship.assets");
		})
		.done();
}
