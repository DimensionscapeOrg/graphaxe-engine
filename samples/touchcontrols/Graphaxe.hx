package;

import gx.build.Project;
import gx.build.ProjectSpec;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

class Graphaxe
{
	public static final project:ProjectSpec = Project
		.named("Main")
		.source("src")
		.source("../../src")
		.identity("graphaxe-engine-touchcontrols", "graphaxe-engine Touch Controls")
		.packageName("org.graphaxe.engine.samples.touchcontrols")
		.window(function(window)
		{
			window.size(960, 540);
			window.resizable();
			window.allowHighDPI();
			window.background(0x10261A);
		})
		.graphaxe(function(runtime)
		{
			runtime.size(960, 540);
			runtime.scaleMode(ScaleMode.SHOW_ALL);
			runtime.stageAlign(StageAlign.TOP_LEFT);
		})
		.done();
}
