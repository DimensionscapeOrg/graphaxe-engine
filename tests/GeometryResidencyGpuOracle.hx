package;

import gx.display.BitmapData;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Material;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.View3D;
import gxe.rendering.Basic3DRenderer;
import gxe.rendering.RenderStats3D;
import gx.utils.TimeTools;
import lime.graphics.opengl.GL;

/** Native capacities, deletion, fresh uploads and pixels. Not a GPU VRAM measurement. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gxe.rendering.Basic3DRenderer)
@:access(gxe.assets._internal.ResidencyCoordinator)
@:access(gxe.assets.AssetResidency)
class GeometryResidencyGpuOracle {
	public static function run(runtime:GraphaxeRuntime):Dynamic {
		if(runtime.isRenderScopeActive())throw "Geometry oracle requires a safe boundary";
		var checks=0,errors:Array<String>=[],memorySamples:Array<gxe.assets.AssetMemoryStats>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<20)errors.push(label);}
		var previous=runtime.painter.textureUsageObserver;runtime.painter.textureUsageObserver=null;
		var renderer=new GeometryCountedRenderer(),root=new Sprite(),view=new View3D(96,96,renderer);
		var texture=Texture.fromColor(8,8,0x88AA55),template=new Image3D(texture,32,32);
		var target=runtime.createRenderTexture(96,96,true,false,1),reference:BitmapData=null;
		var fixture=new GeometryCoordinator(runtime),options=renderer.geometryCacheOptions;
		root.addChild(view);root.addChild(new gx.display.Quad(6,6,0x55BB88));runtime.stage.addChild(root);
		function draw():BitmapData {
			view.invalidate();runtime.renderToTexture(target,root,new Matrix(),1,true,0x152030,1);
			check(GL.getError()==GL.NO_ERROR,"Geometry draw GL error");return runtime.context.captureRenderTarget(target.renderTarget);
		}
		function compare(upload:Float):Void {
			var actual=draw();check(renderer.counters.draws==1,"Residency preserves shared-geometry instancing");
			check(renderer.attributesReleased,"3D vertex attributes are disabled before draw-local buffers are released");
			check(renderer.counters.uploadBytes==upload,"Expected cold/warm/uncached geometry upload bytes");
			for(y in 0...96)for(x in 0...96)check(reference.getPixel32(x,y)==actual.getPixel32(x,y),"Residency preserves mesh and surrounding 2D pixels");
			actual.dispose();
		}
		try {
			check(runtime.getGLInstancingContext().supportsIndexedInstancing(),"Native fixture supports indexed instancing");
			renderer.warmup(runtime,6);options.maxBytes=272;options.maxBuffers=2;
			for(i in 0...4) {
				var material=new Material();material.texture=texture;var mesh=new Mesh3D(template.vertexData,template.indexData,material);
				mesh.x=i%2==0 ? -18 : 18;mesh.y=i<2 ? -18 : 18;mesh.z=100+i;view.add3DChild(mesh);
			}
			reference=draw();check(renderer.counters.uploadBytes==780,"Cold source and instance upload baseline");
			check(renderer.geometryCacheStats.buffers==2 && renderer.geometryCacheStats.bytes==272,"Power-of-two capacities, not source/upload sizes, count against cache");
			check(fixture.geometryMaintenance.length==1,"Renderer joins existing runtime maintenance");
			var memory=fixture.inspectMemory(runtime.context);
			memorySamples.push(memory.renderers);
			check(memory.renderers.gpuBufferBytes==848 && memory.renderers.gpuBuffers==3,"Inspector includes cached geometry and separately allocated instance data");
			check(memory.renderers.sourceCpuBytes==208 && memory.renderers.stagingCpuBytes==1024,"Inspector charges source and whole retained CPU staging allocations separately");
			check(memory.renderers.programs==6,"Warm shader objects counted without inventing byte sizes");
			var collector=new gxe.assets.AssetMemoryCollector();collector.collect(runtime,renderer);collector.collect(runtime,renderer);
			check(collector.result.gpuBufferBytes==memory.renderers.gpuBufferBytes,"Explicit and automatic sources cannot double-count one renderer");
			var facade=new gxe.assets.AssetResidency();facade.enabled=false;facade.attach(runtime);
			check(facade.inspectMemory([renderer,renderer]).renderers.gpuBufferBytes==848,"Explicit inspection works with residency disabled and deduplicates sources");
			facade.detach();fixture.options.maxMemorySources=1;
			var second=new Basic3DRenderer();view.renderer=second;
			var secondPixels=draw();secondPixels.dispose();view.renderer=renderer;
			memory=fixture.inspectMemory(runtime.context);
			check(memory.renderers.gpuBufferBytes==848 && fixture.memorySources.length==1,"Automatic memory registrations obey their bound");
			collector=new gxe.assets.AssetMemoryCollector();memory=fixture.inspectMemory(runtime.context,collector);collector.collect(runtime,second);
			check(memory.renderers.gpuBufferBytes==1696 && memory.renderers.sourceCpuBytes==208 && memory.renderers.stagingCpuBytes==2048,"Two renderers retain distinct GPU/staging copies but share source arrays");
			second.dispose();fixture.options.maxMemorySources=32;
			fixture.options.maxGeometryBytes=272;
			second=new Basic3DRenderer();view.renderer=second;
			var bounded=draw();
			for(y in 0...96)for(x in 0...96)check(reference.getPixel32(x,y)==bounded.getPixel32(x,y),"Shared-budget fallback preserves instanced pixels");
			bounded.dispose();view.renderer=renderer;
			check(second.geometryCacheStats.bytes==0 && fixture.stats.geometryRetainedBytes==272,"Two renderers cannot each consume the whole runtime budget");
			check(renderer.geometryCacheStats.bytes==272,"Failed admission cannot evict another renderer inside rendering");
			renderer.maintainGeometryCache(runtime,TimeTools.nowSeconds()+1,TimeTools.nowSeconds()+1);
			check(renderer.geometryCacheStats.bytes==16 && fixture.stats.geometryRetainedBytes==16,"Safe cold retirement reclaims room for deferred geometry");
			view.renderer=second;bounded=draw();bounded.dispose();view.renderer=renderer;
			check(second.geometryCacheStats.bytes==256 && fixture.stats.geometryRetainedBytes==272,"Reclaimed headroom admits new vertex storage without exceeding shared cap");
			second.dispose();
			check(fixture.stats.geometryRetainedBytes==16,"Renderer disposal returns only its own runtime reservations");
			fixture.options.maxGeometryBytes=0;
			renderer.maintainGeometryCache(runtime,TimeTools.nowSeconds(),TimeTools.nowSeconds()+1);
			check(fixture.stats.geometryRetainedBytes==0 && fixture.stats.geometryRetainedBuffers==0,"Runtime limit reduction retires native caches at safe boundaries");
			fixture.options.maxGeometryBytes=67108864;var restored=draw();restored.dispose();
			check(fixture.stats.geometryRetainedBytes==272,"Retention resumes when shared limits are restored");
			var light=new gxe.display3d.light.PointLight();view.add3DChild(light);
			var cpuPixels=draw();cpuPixels.dispose();light.removeFromParent();
			memory=fixture.inspectMemory(runtime.context);
			check(memory.renderers.gpuBufferBytes==1020 && memory.renderers.gpuBuffers==5 && memory.renderers.stagingCpuBytes==1296,"CPU-projected draws report the last streaming allocation and retained staging capacity");
			GL.bindBuffer(GL.ARRAY_BUFFER,renderer.vertexBuffer);
			check(GL.getBufferParameter(GL.ARRAY_BUFFER,GL.BUFFER_SIZE)==160,"CPU vertex allocation agrees with native storage");
			GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER,renderer.indexBuffer);
			check(GL.getBufferParameter(GL.ELEMENT_ARRAY_BUFFER,GL.BUFFER_SIZE)==12,"CPU index allocation agrees with native storage");
			runtime.invalidateRenderStateCache();
			var vertex=renderer.gpuVertexHandles.get(template.vertexData).buffer,index=renderer.gpuIndexHandles.get(template.indexData).buffer;
			check(GL.isBuffer(vertex) && GL.isBuffer(index),"Native retained buffers exist");compare(576);
			check(renderer.activeMaintenanceRejected,"Maintenance cannot run inside a render scope");
			fixture.advance(TimeTools.nowSeconds()+options.idleSeconds+1,runtime.supportsTextureArrays(),4096);
			check(renderer.geometryCacheStats.buffers==0 && renderer.geometryCacheStats.bytes==0,"Background maintenance retires idle geometry even without a new draw");
			memory=fixture.inspectMemory(runtime.context);
			memorySamples.push(memory.renderers);
			check(memory.renderers.gpuBufferBytes==748 && memory.renderers.gpuBuffers==3 && memory.renderers.programs==6,"Inspection still sees non-geometry resources after cache maintenance unregisters idle geometry");
			check(!GL.isBuffer(vertex) && !GL.isBuffer(index),"Idle native buffers actually deleted");
			check(template.vertexData.numVertices==4 && template.indexData.numIndices==6 && !texture.data.disposed,"Eviction preserves caller sources");
			compare(780);compare(576);
			options.maxBytes=0;compare(780);
			check(renderer.geometryCacheStats.buffers==0 && !renderer.gpuVertexHandles.iterator().hasNext() && !renderer.gpuIndexHandles.iterator().hasNext(),"Disabled retention leaves no cached native/source references");
			compare(780);
			options.maxBytes=1000;options.maxBuffers=1;compare(780);compare(588);
			check(renderer.geometryCacheStats.buffers==1 && renderer.geometryCacheStats.bytes==256,"An in-use vertex buffer cannot be evicted while admitting its indices");
			vertex=renderer.gpuVertexHandles.get(template.vertexData).buffer;
			check(GL.isBuffer(vertex) && !renderer.gpuIndexHandles.iterator().hasNext(),"Count-limited index buffer uses draw-local lifetime");
			options.maxBytes=255;compare(780);
			check(!GL.isBuffer(vertex) && renderer.geometryCacheStats.bytes==16,"Smaller byte limit retires oversized old buffer instead of violating retention");
			options.maxBytes=272;options.maxBuffers=2;compare(768);
			vertex=renderer.gpuVertexHandles.get(template.vertexData).buffer;
			template.vertexData.setNumVertices(8);compare(960);
			check(!GL.isBuffer(vertex) && renderer.geometryCacheStats.bytes<=272,"Growth beyond capacity limit drops old cached vertex handle safely");
			compare(960);template.vertexData.setNumVertices(4);compare(768);
			check(renderer.geometryCacheStats.bytes==272,"Source shrink can be cached again after oversized growth");
			options.maxBytes=0;
			fixture.advance(TimeTools.nowSeconds(),runtime.supportsTextureArrays(),4096);
			check(renderer.geometryCacheStats.bytes==0,"Scheduler reconciles tightened limits before drawing");
			options.maxBytes=272;compare(780);
			vertex=renderer.gpuVertexHandles.get(template.vertexData).buffer;index=renderer.gpuIndexHandles.get(template.indexData).buffer;
			renderer.dispose();check(fixture.geometryMaintenance.length==0,"Disposal removes background registration");
			memory=fixture.inspectMemory(runtime.context);
			check(memory.renderers.gpuBufferBytes==0 && memory.renderers.programs==0 && memory.renderers.sourceCpuBytes==0 && memory.renderers.stagingCpuBytes==0,"Disposal removes diagnostic registration and releases CPU staging");
			check(!GL.isBuffer(vertex) && !GL.isBuffer(index) && renderer.geometryCacheStats.bytes==0,"Disposal clears native buffers and residency accounting");
			check(GL.getError()==GL.NO_ERROR,"Geometry cleanup GL error");
		} catch(error:Dynamic)errors.push(Std.string(error));
		runtime.painter.textureUsageObserver=previous;fixture.finish();root.removeFromParent(true);renderer.dispose();template.dispose();texture.dispose();target.dispose();
		if(reference!=null)reference.dispose();runtime.invalidateRenderStateCache();
		return {success:errors.length==0,assertions:checks,errors:errors,evictions:renderer.geometryCacheStats.evictions,uncachedBuffers:renderer.geometryCacheStats.uncachedBuffers,memory:memorySamples};
	}
}

@:access(gxe.assets._internal.ResidencyCoordinator)
private class GeometryCoordinator extends gxe.assets._internal.ResidencyCoordinator {
	var saved:gxe.assets._internal.ResidencyCoordinator;
	public function new(runtime:GraphaxeRuntime) {
		var options=new gxe.assets.AssetResidencyOptions();options.maintenanceMilliseconds=100;options.frameHeadroomBudget=false;
		options.shaderWarmupEnabled=false;super(options);this.runtime=runtime;owners=1;
		saved=gxe.assets._internal.ResidencyCoordinator.runtimes.get(runtime);gxe.assets._internal.ResidencyCoordinator.runtimes.set(runtime,this);
	}
	override public function beforeRender(context:gx.rendering.RenderContext):Void {}
	public function finish():Void {
		close();if(saved!=null && !gxe.assets._internal.ResidencyCoordinator.runtimes.exists(runtime))gxe.assets._internal.ResidencyCoordinator.runtimes.set(runtime,saved);
	}
}

@:access(gxe.rendering.Basic3DRenderer)
private class GeometryCountedRenderer extends Basic3DRenderer {
	public var counters=new RenderStats3D();
	public var activeMaintenanceRejected=false;
	public var attributesReleased=false;
	var sequence=0;
	public function new()super();
	override public function render(view:View3D,context:gx.gpu.GPUContext):Void {
		if(resourceRuntime!=null)try maintainGeometryCache(context.runtime,TimeTools.nowSeconds(),TimeTools.nowSeconds()+.1)
		catch(_:gx.errors.StateError)activeMaintenanceRejected=true;
		counters.beginFrame(++sequence);activeStats=counters;
		try renderScene(view,context)catch(error:Dynamic){activeStats=null;throw error;}activeStats=null;
		attributesReleased=true;
		for(location in [gpuShader.gpuPositionLocation,gpuShader.gpuTexCoordLocation,gpuShader.gpuColorLocation,gpuShader.gpuNormalLocation])
			if(location>=0 && #if js GL.getVertexAttrib #else GL.getVertexAttribi #end (location,GL.VERTEX_ATTRIB_ARRAY_ENABLED)!=0)attributesReleased=false;
	}
}
