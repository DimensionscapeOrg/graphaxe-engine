package;

import sys.FileSystem;
import utest.Assert;
import utest.Runner;
import utest.Test;
import utest.ui.Report;

/**
	Every check of the engine that needs no graphics card, as one program (`haxe test-engine.hxml`). Each `*Smoke` class can
	still be run alone, with `-main`. One that throws fails its test here and the others go on.
**/
class EngineTestMain
{
	public static function main():Void
	{
		var runner = new Runner();
		runner.addCase(new EngineTests());
		runner.addCase(new EngineSmokeTests());
		Report.create(runner);
		runner.run();
	}
}

/** The parts of `Smoke`, which touch most of the engine once. **/
@:access(Smoke)
private class EngineTests extends Test
{
	function testObjectsAndUtilities():Void
	{
		Smoke.objectsAndUtilities();
		Assert.pass();
	}

	function testTiles():Void
	{
		Smoke.tiles();
		Assert.pass();
	}

	function testTilePathfinding():Void
	{
		Smoke.tilePathfinding();
		Assert.pass();
	}

	function testNavigationPathfinding():Void
	{
		Smoke.navigationPathfinding();
		Assert.pass();
	}

	function testPhysics():Void
	{
		Smoke.physics();
		Assert.pass();
	}

	function testCameras():Void
	{
		Smoke.cameras();
		Assert.pass();
	}

	function testStateHosts():Void
	{
		Smoke.stateHosts();
		Assert.pass();
	}

	function testStateServices():Void
	{
		Smoke.stateServices();
		Assert.pass();
	}

	function testStateTransitions():Void
	{
		Smoke.stateTransitions();
		Assert.pass();
	}

	function testGameEntryPoint():Void
	{
		Smoke.gameEntryPoint();
		Assert.pass();
	}

	function testDisplayObjects3D():Void
	{
		Smoke.displayObjects3D();
		Assert.pass();
	}
}

/** The `*Smoke` classes, each about one part of the engine. **/
@:access(AdmissionBackoffSmoke)
@:access(AssetBudgetSmoke)
@:access(AssetHeadroomSmoke)
@:access(AssetMemorySmoke)
@:access(AssetMigrationSmoke)
@:access(AssetPreparationSmoke)
@:access(AssetProfileSmoke)
@:access(AssetRecoverySmoke)
@:access(AssetRefreshSmoke)
@:access(AssetResidencySmoke)
@:access(AssetStagingSmoke)
@:access(BatchShaderWarmupSmoke)
@:access(CameraFollowSmoke)
@:access(CompressedResidencySmoke)
@:access(EffectsSmoke)
@:access(ExternalTextureBindingSmoke)
@:access(GameSizeSmoke)
@:access(GeometryResidencySmoke)
@:access(InputEdgeSmoke)
@:access(InputMapSmoke)
@:access(InputSmoke)
@:access(InputStickSmoke)
@:access(InputTouchSmoke)
@:access(Lighting3DSmoke)
@:access(ManagedRenderStateSmoke)
@:access(MixedResidencySamplesSmoke)
@:access(ModelImportSmoke)
@:access(ModelPublicationShaderSmoke)
@:access(ObjectCompositionSmoke)
@:access(ParticleDataSmoke)
@:access(ParticleSmoke)
@:access(PathSmoke)
@:access(PhysicsSmoke)
@:access(PngTextureResidencySmoke)
@:access(ProducerTreeResidencySmoke)
@:access(PublicationShaderSmoke)
@:access(RandomSmoke)
@:access(RenderStats3DSmoke)
@:access(RendererLifecycleSmoke)
@:access(ResidencyCostSmoke)
@:access(ResidencyMixedContextSmoke)
@:access(ResidencyModelCostSmoke)
@:access(ShaderWarmupSmoke)
@:access(Shapes3DSmoke)
@:access(SourceLocalPacketSmoke)
@:access(StateStackSmoke)
@:access(StatsMetricsSmoke)
@:access(StreamedTextureResidencySmoke)
@:access(TextureCapabilitySmoke)
@:access(TextureLoadingSmoke)
@:access(TextureMemorySmoke)
@:access(TexturePlacementSmoke)
@:access(Transparency3DSmoke)
@:access(UiShaderWarmupSmoke)
@:access(UtilitiesSmoke)
private class EngineSmokeTests extends Test
{
	function testAdmissionBackoff():Void
	{
		AdmissionBackoffSmoke.main();
		Assert.pass();
	}

	function testAssetBudget():Void
	{
		AssetBudgetSmoke.main();
		Assert.pass();
	}

	function testAssetHeadroom():Void
	{
		AssetHeadroomSmoke.main();
		Assert.pass();
	}

	function testAssetMemory():Void
	{
		AssetMemorySmoke.main();
		Assert.pass();
	}

	function testAssetMigration():Void
	{
		AssetMigrationSmoke.main();
		Assert.pass();
	}

	function testAssetPreparation():Void
	{
		AssetPreparationSmoke.main();
		Assert.pass();
	}

	function testAssetProfile():Void
	{
		AssetProfileSmoke.main();
		Assert.pass();
	}

	function testAssetRecovery():Void
	{
		AssetRecoverySmoke.main();
		Assert.pass();
	}

	function testAssetRefresh():Void
	{
		AssetRefreshSmoke.main();
		Assert.pass();
	}

	function testAssetResidency():Void
	{
		AssetResidencySmoke.main();
		Assert.pass();
	}

	function testAssetStaging():Void
	{
		AssetStagingSmoke.main();
		Assert.pass();
	}

	function testBatchShaderWarmup():Void
	{
		BatchShaderWarmupSmoke.main();
		Assert.pass();
	}

	function testCameraFollow():Void
	{
		CameraFollowSmoke.main();
		Assert.pass();
	}

	function testCompressedResidency():Void
	{
		CompressedResidencySmoke.main();
		Assert.pass();
	}

	function testEffects():Void
	{
		EffectsSmoke.main();
		Assert.pass();
	}

	function testExternalTextureBinding():Void
	{
		ExternalTextureBindingSmoke.main();
		Assert.pass();
	}

	function testGameSize():Void
	{
		GameSizeSmoke.main();
		Assert.pass();
	}

	function testGeometryResidency():Void
	{
		GeometryResidencySmoke.main();
		Assert.pass();
	}

	function testInputEdge():Void
	{
		InputEdgeSmoke.main();
		Assert.pass();
	}

	function testInput():Void
	{
		InputSmoke.main();
		Assert.pass();
	}

	function testInputMap():Void
	{
		InputMapSmoke.main();
		Assert.pass();
	}

	function testInputStick():Void
	{
		InputStickSmoke.main();
		Assert.pass();
	}

	function testInputTouch():Void
	{
		InputTouchSmoke.main();
		Assert.pass();
	}

	function testLighting3D():Void
	{
		Lighting3DSmoke.main();
		Assert.pass();
	}

	function testManagedRenderState():Void
	{
		ManagedRenderStateSmoke.main();
		Assert.pass();
	}

	function testMixedResidencySamples():Void
	{
		MixedResidencySamplesSmoke.main();
		Assert.pass();
	}

	function testModelImport():Void
	{
		ModelImportSmoke.main();
		Assert.pass();
	}

	function testModelPublicationShader():Void
	{
		ModelPublicationShaderSmoke.main();
		Assert.pass();
	}

	function testObjectComposition():Void
	{
		ObjectCompositionSmoke.main();
		Assert.pass();
	}

	function testParticleData():Void
	{
		ParticleDataSmoke.main();
		Assert.pass();
	}

	function testParticle():Void
	{
		ParticleSmoke.main();
		Assert.pass();
	}

	function testPath():Void
	{
		PathSmoke.main();
		Assert.pass();
	}

	function testPhysics():Void
	{
		PhysicsSmoke.main();
		Assert.pass();
	}

	function testPngTextureResidency():Void
	{
		PngTextureResidencySmoke.main();
		Assert.pass();
	}

	function testProducerTreeResidency():Void
	{
		ProducerTreeResidencySmoke.main();
		Assert.pass();
	}

	function testPublicationShader():Void
	{
		PublicationShaderSmoke.main();
		Assert.pass();
	}

	function testRandom():Void
	{
		RandomSmoke.main();
		Assert.pass();
	}

	function testRenderStats3D():Void
	{
		RenderStats3DSmoke.main();
		Assert.pass();
	}

	function testRendererLifecycle():Void
	{
		RendererLifecycleSmoke.main();
		Assert.pass();
	}

	function testResidencyCost():Void
	{
		ResidencyCostSmoke.main();
		Assert.pass();
	}

	function testResidencyMixedContext():Void
	{
		ResidencyMixedContextSmoke.main();
		Assert.pass();
	}

	function testResidencyModelCost():Void
	{
		ResidencyModelCostSmoke.main();
		Assert.pass();
	}

	function testShaderWarmup():Void
	{
		ShaderWarmupSmoke.main();
		Assert.pass();
	}

	function testShapes3D():Void
	{
		Shapes3DSmoke.main();
		Assert.pass();
	}

	function testSourceLocalPacket():Void
	{
		SourceLocalPacketSmoke.main();
		Assert.pass();
	}

	function testStateStack():Void
	{
		StateStackSmoke.main();
		Assert.pass();
	}

	function testStatsMetrics():Void
	{
		StatsMetricsSmoke.main();
		Assert.pass();
	}

	function testStreamedTextureResidency():Void
	{
		StreamedTextureResidencySmoke.main();
		Assert.pass();
	}

	function testTextureCapability():Void
	{
		TextureCapabilitySmoke.main();
		Assert.pass();
	}

	function testTextureLoading():Void
	{
		TextureLoadingSmoke.main();
		Assert.pass();
	}

	function testTextureMemory():Void
	{
		TextureMemorySmoke.main();
		Assert.pass();
	}

	function testTexturePlacement():Void
	{
		TexturePlacementSmoke.main();
		Assert.pass();
	}

	function testTransparency3D():Void
	{
		Transparency3DSmoke.main();
		Assert.pass();
	}

	function testUiShaderWarmup():Void
	{
		UiShaderWarmupSmoke.main();
		Assert.pass();
	}

	/** A new `*Smoke` file that nobody added above would never run. **/
	function testEverySmokeFileIsRunHere():Void
	{
		var fields = Type.getInstanceFields(EngineSmokeTests);
		for (file in FileSystem.readDirectory("tests"))
		{
			if (!StringTools.endsWith(file, "Smoke.hx") || file == "Smoke.hx") continue;
			var name = "test" + file.substr(0, file.length - "Smoke.hx".length);
			Assert.isTrue(fields.indexOf(name) >= 0, 'tests/$file has no $name in EngineTestMain');
		}
	}

	function testUtilities():Void
	{
		UtilitiesSmoke.main();
		Assert.pass();
	}
}
