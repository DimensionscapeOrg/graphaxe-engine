package;

import gx.GraphaxeConfig;
import gx._internal.lime.assets.LimeAssetBackend;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.runtime.GraphaxeRuntime;
import gx.textures.PngRowDecoder;
import gx.textures.TextureWorkExecutor;
import gxe.assets.AssetResidency;
import utest.Assert;
import utest.Runner;
import utest.Test;
import utest.ui.text.PrintReport;

/**
	The engine's checks that need a graphics card, the `*GpuOracle` classes, as one program: in headless Chrome
	(`haxe test-graphics.hxml`), or with the PC's own driver and a window nobody sees (`tests/native/graphics/project.xml`).
**/
class GraphicsTestMain #if !js extends lime.app.Application #end
{
	#if js
	static function main():Void
	{
		var runner = tests();
		// run-browser.js prints the report, and takes the exit code from its "(success: ...)" line
		new PrintReport(runner);
		runner.run();
	}
	#else
	var begun = false;

	override public function update(deltaTime:Int):Void
	{
		if (begun || window == null) return;
		begun = true;
		var runner = tests(Sys.getEnv("TESTS")), failed = false;
		runner.onProgress.add(at -> for (one in at.result.assertations) switch (one)
		{
			case Success(_) | Ignore(_) | Warning(_):
			default: failed = true;
		});
		new PrintReport(runner).setHandler(report ->
		{
			Sys.println(report.getResults());
			Sys.println(failed ? "Some tests failed." : "No test failed.");
			Sys.exit(failed ? 1 : 0);
		});
		runner.run();
	}
	#end

	/** Those with `some` in their names, or all. **/
	static function tests(?some:String):Runner
	{
		var runner = new Runner(), began = 0.0;
		if (some != null && some != "") @:privateAccess runner.globalPattern = new EReg(some, "");
		runner.addCase(new GraphicsTests());
		runner.onTestStart.add(_ -> began = haxe.Timer.stamp());
		runner.onTestComplete.add(test -> say(test.fixture.method + " " + Math.round((haxe.Timer.stamp() - began) * 10) / 10 + " s"));
		return runner;
	}

	static function say(text:String):Void #if js js.Browser.console.log(text) #else Sys.println(text) #end;
}

/** Each has a renderer of its own, so that none finds the shaders and textures of another. **/
@:access(gxe.assets.AssetResidency)
@:access(gx.runtime.GraphaxeRuntime)
@:access(lime.graphics.opengl.GL)
private class GraphicsTests extends Test
{
	function testAssetMigration():Void check(AssetMigrationGpuOracle.run);

	function testAssetRefresh():Void check(AssetRefreshGpuOracle.run);

	function testAssetResidency():Void check(AssetResidencyGpuOracle.run);

	function testBatchShaderWarmup():Void check(BatchShaderWarmupGpuOracle.run);

	function testCapabilityCost():Void check(CapabilityCostGpuOracle.run);

	function testCompressedResidency():Void check(CompressedResidencyGpuOracle.run);

	function testFirstUseShader():Void check(FirstUseShaderGpuOracle.run);

	function testGeometryResidency():Void check(GeometryResidencyGpuOracle.run);

	function testLighting3D():Void check(Lighting3DGpuOracle.run);

	function testManagedRenderState():Void check(ManagedRenderStateGpuOracle.run);

	function testModelInstancing3D():Void check(ModelInstancing3DGpuOracle.run);

	function testModelPublicationShader():Void check(ModelPublicationShaderGpuOracle.run);

	function testProducerResidency():Void check(runtime -> ProducerResidencyGpuOracle.run(runtime));

	function testProducerResidencyStaged():Void check(runtime -> ProducerResidencyGpuOracle.run(runtime, true));

	function testProducerTree():Void check(runtime -> ProducerTreeGpuOracle.run(runtime));

	function testProducerTreeAdmission():Void check(runtime -> ProducerTreeGpuOracle.run(runtime, true));

	function testPublicationShader():Void check(PublicationShaderGpuOracle.run);

	function testRenderStats3D():Void check(RenderStats3DGpuOracle.run);

	function testRendererLifecycle():Void check(RendererLifecycleGpuOracle.run);

	function testResidencyBenefit():Void check(ResidencyBenefitGpuOracle.run);

	function testResidencyBenefitCost():Void check(ResidencyBenefitGpuOracle.runCost);

	function testSamplerProgramCapacity():Void check(runtime -> SamplerProgramCapacityGpuOracle.run(runtime, true));

	function testShaderWarmup():Void check(ShaderWarmupGpuOracle.run);

	function testSourceLocalPacket():Void check(SourceLocalPacketGpuOracle.run);

	function testSourceSampling():Void check(SourceSamplingGpuOracle.run);

	#if sys
	function testStreamedTextureResidency():Void check(StreamedTextureResidencyGpuOracle.run);

	function testStreamedTextureResidencyBackground():Void if (hasRowsAndWorkers()) check(StreamedTextureResidencyGpuOracle.runBackground);

	function testStreamedTextureResidencyCopies():Void check(StreamedTextureResidencyGpuOracle.runCopies);
	#end

	function testTextureBinding3D():Void check(TextureBinding3DGpuOracle.run);

	#if sys
	function testTextureLoading():Void if (hasRowsAndWorkers()) check(runtime ->
	{
		var assets = new AssetResidency();
		assets.attach(runtime);
		var result = TextureLoadingGpuOracle.run(runtime, assets);
		assets.detach();
		return result;
	});
	#end

	function testTextureMemory():Void check(TextureMemoryGpuOracle.run);

	function testUiShaderWarmup():Void check(UiShaderWarmupGpuOracle.run);

	#if sys
	/** Reading a PNG by rows on another thread is for C++. Elsewhere there's a warning, which fails nothing. **/
	static function hasRowsAndWorkers():Bool
	{
		var has = PngRowDecoder.supported && TextureWorkExecutor.supported;
		if (!has) Assert.warn("Needs C++.");
		return has;
	}
	#end

	static function check(oracle:GraphaxeRuntime->Dynamic):Void
	{
		#if js
		var canvas = js.Browser.document.createCanvasElement(), before = lime.graphics.opengl.GL.context;
		canvas.width = 320;
		canvas.height = 200;
		var native:Dynamic = canvas.getContext("webgl2", {stencil: true, depth: true});
		if (native == null)
		{
			Assert.fail("The browser gives no WebGL 2 context.");
			return;
		}
		lime.graphics.opengl.GL.context = cast native;
		#end
		var context = new GLRenderContext(), runtimeBefore = GraphaxeRuntime.current;
		var runtime = new GraphaxeRuntime(new GraphaxeConfig(320, 200), () -> new Sprite(), context, new LimeAssetBackend());
		// The renderer finds out what the graphics card can do as it draws for the first time
		runtime.render();
		try
		{
			var result:Dynamic = oracle(runtime), errors:Array<String> = result.errors;
			var count:Int = Reflect.hasField(result, "assertions") ? result.assertions : result.checks;
			Assert.isTrue(count > 0, "It checked nothing");
			for (error in errors) Assert.fail(error);
		}
		catch (error:haxe.Exception) Assert.fail("Threw " + error.details());
		try runtime.dispose() catch (error:haxe.Exception) Assert.fail("Threw as it was disposed: " + error.details());
		context.dispose();
		GraphaxeRuntime.__setCurrentRuntime(runtimeBefore);
		#if js
		lime.graphics.opengl.GL.context = before;
		// A browser keeps only so many
		var loss:Dynamic = native.getExtension("WEBGL_lose_context");
		if (loss != null) loss.loseContext();
		#end
	}
}
