package gxe.rendering;

import haxe.ds.ObjectMap;
import gx.rendering.GLResourceOwner;
import gx.events.Event;
import gx.errors.RenderError;
import gx.gpu.GPUBackend;
import gx.gpu.GPUContext;
import gx.math.Vector3D;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.SamplerState;
import gx.rendering.TextureHandle;
import gx.rendering.TextureBinding;
import gx.rendering.VertexData;
import gx.rendering.VertexDataFormat;
import gx.textures.Texture;
import gxe.display3d.BillboardMode;
import gxe.display3d.DisplayObject3D;
import gxe.display3d.DisplayObjectContainer3D;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.View3D;
import gxe.display3d.light.DirectionalLight;
import gxe.display3d.light.PointLight;
import gxe.display3d.light.SpotLight;
import gxe.rendering._internal.SeeThrough;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLProgram;
import lime.graphics.opengl.GLShader;
import lime.graphics.opengl.GLUniformLocation;
import lime.utils.DataPointer;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;

/**
 * First real 3D renderer for `View3D`.
 *
 * The renderer keeps the public display tree small while giving `Mesh3D`, `Image3D`,
 * `Surface`, and `Model3D` a shared depth-tested triangle path.
 */
class Basic3DRenderer implements IView3DRenderer implements IView3DRendererLifecycle implements gxe.assets._internal.IShaderWarmupTask implements gxe.assets._internal.IGeometryCacheMaintenance implements gxe.assets.IAssetMemorySource implements IModelShaderPreparation
{
	private static inline var GPU_MAX_DIRECTIONAL_LIGHTS:Int = 4;
	private static inline var FLOATS_PER_VERTEX:Int = 10;
	private static inline var POSITION_CLIP_OFFSET:Int = 0;
	private static inline var TEX_COORD_OFFSET:Int = 4;
	private static inline var COLOR_OFFSET:Int = 6;
	private static inline var STRIDE_BYTES:Int = FLOATS_PER_VERTEX * 4;

	private var cpuShader:Basic3DShader;
	private var gpuShader:Basic3DShader;
	private var cpuVariants:Array<Basic3DShader>=[];
	private var gpuVariants:Array<Basic3DShader>=[];
	private var textureBinding=new TextureBinding();
	private var vertexBuffer:GLBuffer;
	private var indexBuffer:GLBuffer;
	private var vertexBufferBytes:Int=0;
	private var indexBufferBytes:Int=0;
	private var instanceBufferBytes:Int=0;
	private var cpuAttributesActive:Bool = false;
	/** Opt out of array sampling without changing source ownership or residency policy. */
	public var textureArraysEnabled:Bool=true;
	/** Batch only adjacent compatible opaque meshes sharing the same geometry buffers. */
	public var modelBatchingEnabled:Bool=true;
	/** Whether the active GL context supports the renderer's indexed instancing path. */
	public var modelBatchingAvailable(default,null):Bool=false;
	/** Whether `modelBatchingAvailable` has been evaluated for an active GL context. */
	public var modelBatchingCapabilityKnown(default,null):Bool=false;
	/** Opt out of engine-scheduled warmup without disabling explicit loading-screen warmup. */
	public var automaticShaderWarmup:Bool=true;
	private static inline var INSTANCE_FLOATS:Int=36;
	private static inline var MAX_INSTANCE_RUN:Int=256;
	private static var nextEvidenceId:Int=0;
	private var evidenceDomain:String="renderer-"+(nextEvidenceId++);
	private var evidenceTextures:Array<Texture>=[];
	private var instanceBuffer:GLBuffer;
	private var instanceData=new Float32Array(0);
	private var instancing:gx.rendering.IGLInstancingContext;
	private var canInstance:Bool=false;
	private var gpuVertexHandles:ObjectMap<VertexData, Basic3DVertexBufferHandle> = new ObjectMap();
	private var gpuIndexHandles:ObjectMap<IndexData, Basic3DIndexBufferHandle> = new ObjectMap();
	public var geometryCacheOptions(default,null)=new GeometryCacheOptions();
	public var geometryCacheStats(default,null)=new GeometryCacheStats();
	private var geometryResidency:gxe.rendering._internal.GeometryResidency;
	private var uploadVertices:Float32Array = new Float32Array(0);
	private var uploadIndices:UInt16Array = new UInt16Array(0);
	private var opaqueItems:Array<View3DRenderItem> = [];
	private var transparentItems:Array<View3DRenderItem> = [];
	private var seeThrough:SeeThrough = new SeeThrough();
	private var directionalLights:Array<DirectionalLightRenderState> = [];
	private var pointLights:Array<PointLightRenderState> = [];
	private var spotLights:Array<SpotLightRenderState> = [];
	private var activeStats:RenderStats3D;
	private var modelShaderObserver:IModelShaderUsageObserver;
	private var arrayShadersAvailable=false;
	private var automaticShaderMask=0;
	private static var modelVariants:Array<ModelShaderVariant>=[new ModelShaderVariant(false,false),new ModelShaderVariant(false,true),
		new ModelShaderVariant(true,false),new ModelShaderVariant(true,true),null,null,new ModelShaderVariant(true,false,true),new ModelShaderVariant(true,true,true)];
	private var resourceRuntime:gx.runtime.GraphaxeRuntime;
	private var resourceContext:gx.rendering.ITextureGenerationContext;
	private var resourceGeneration:Int=-1;
	private var resources=new GLResourceOwner();
	public var disposed(default,null):Bool=false;
	/** Successful program compilations over this renderer's lifetime, including warmup. */
	public var shaderCompilationCount(default,null):Int=0;

	/**
	 * Creates the default forward-style 3D renderer used by `View3D`.
	 *
	 * GPU resources are created lazily on the first compatible render call.
	 */
	public function new() {
		geometryResidency=new gxe.rendering._internal.GeometryResidency(geometryCacheOptions,geometryCacheStats,releaseGeometrySource);
	}
	/** On-demand only. Stale native generations are excluded without touching GL state.
	 * Source buffers count once even when several renderers retain the same geometry.
	 * Draw-local fallback buffers and shader/driver byte sizes are not reported.
	 */
	public function collectMemory(runtime:gx.runtime.GraphaxeRuntime,collector:gxe.assets.AssetMemoryCollector):Void {
		if(disposed || runtime==null || resourceRuntime!=runtime)return;
		collector.cpuBuffer(uploadVertices.buffer,false);collector.cpuBuffer(uploadIndices.buffer,false);
		collector.cpuBuffer(instanceData.buffer,false);
		for(source in gpuVertexHandles.keys())if(source.rawData!=null)collector.cpuBuffer(source.rawData.buffer,true);
		for(source in gpuIndexHandles.keys())if(source.rawData!=null)collector.cpuBuffer(source.rawData.buffer,true);
		for(items in [opaqueItems,transparentItems])for(item in items)if(item!=null && item.mesh!=null) {
			var mesh=item.mesh;
			if(mesh.vertexData!=null && mesh.vertexData.rawData!=null)collector.cpuBuffer(mesh.vertexData.rawData.buffer,true);
			if(mesh.indexData!=null && mesh.indexData.rawData!=null)collector.cpuBuffer(mesh.indexData.rawData.buffer,true);
		}
		var context=runtime.getTextureGenerationContext();
		if(context!=resourceContext || (context!=null && context.getTextureGeneration()!=resourceGeneration))return;
		for(handle in gpuVertexHandles)collector.gpuBuffer(handle.buffer,handle.capacity*4.0);
		for(handle in gpuIndexHandles)collector.gpuBuffer(handle.buffer,handle.capacity*2.0);
		collector.gpuBuffer(vertexBuffer,vertexBufferBytes);collector.gpuBuffer(indexBuffer,indexBufferBytes);
		collector.gpuBuffer(instanceBuffer,instanceBufferBytes);
		for(state in cpuVariants)if(state!=null)collector.program(state.program);
		for(state in gpuVariants)if(state!=null)collector.program(state.program);
	}
	@:dox(hide)
	public function hasGeometryCache(runtime:gx.runtime.GraphaxeRuntime):Bool {
		return !disposed && runtime!=null && resourceRuntime==runtime && geometryCacheStats.buffers>0;
	}
	/** Retire idle/excess retained buffers at a safe context boundary, within a cooperative deadline.
	 * Engine owners schedule this automatically; standalone renderers may call it explicitly.
	 */
	public function maintainGeometryCache(runtime:gx.runtime.GraphaxeRuntime,now:Float,deadline:Float):Void {
		if(runtime==null || runtime.contextLost || resourceRuntime!=runtime || disposed)return;
		if(runtime.isRenderScopeActive())throw new gx.errors.StateError("Retire 3D geometry outside active rendering.");
		var context=runtime.getTextureGenerationContext();
		if(context!=resourceContext || (context!=null && context.getTextureGeneration()!=resourceGeneration)) {
			forgetResources(true);return;
		}
		if(gx.runtime.GraphaxeRuntime.current!=runtime)return;
		var before=geometryCacheStats.buffers;
		geometryResidency.maintain(now,deadline);
		if(geometryCacheStats.buffers!=before)runtime.invalidateRenderStateCache();
	}
	private function releaseGeometrySource(source:Dynamic):Void {
		if(Std.isOfType(source,VertexData)) {
			var handle=gpuVertexHandles.get(cast source);
			if(handle!=null && handle.buffer!=null)resources.deleteBuffer(handle.buffer);
			gpuVertexHandles.remove(cast source);
		} else {
			var handle=gpuIndexHandles.get(cast source);
			if(handle!=null && handle.buffer!=null)resources.deleteBuffer(handle.buffer);
			gpuIndexHandles.remove(cast source);
		}
	}

	/** Compile supported variants at a controlled loading boundary, without drawing,
	 * uploading geometry or discovering textures. True means all currently enabled
	 * variants are ready. A compile/link is indivisible and may exceed a time budget.
	 */
	public function warmup(runtime:gx.runtime.GraphaxeRuntime,maxPrograms:Int=1):Bool {
		if(disposed)throw new gx.errors.StateError("Cannot warm a disposed 3D renderer.");
		if(runtime==null || maxPrograms<1)throw new gx.errors.ArgumentError("Warmup needs a runtime and a positive program limit.");
		if(runtime.contextLost)throw new gx.errors.StateError("Cannot warm shaders while the graphics context is lost.");
		if(runtime.isRenderScopeActive() || (gx.runtime.GraphaxeRuntime.current!=null && gx.runtime.GraphaxeRuntime.current.isRenderScopeActive()))
			throw new gx.errors.StateError("Warm shaders outside all rendering scopes.");
		if(runtime.getGPUBackend()!=GPUBackend.OPENGL && runtime.getGPUBackend()!=GPUBackend.WEBGL)
			throw new gx.errors.StateError("Basic3DRenderer warmup requires an active GL context.");
		if(runtime.window!=null)runtime.window.activate();
		adoptRuntime(runtime);
		var arrays=textureArraysEnabled && runtime.supportsTextureArrays(),budget=maxPrograms;
		var ready=true;
		for(gpu in [false,true])for(index in 0...(gpu && modelBatchingEnabled && canInstance ? 4 : 2)) {
			var array=index%2==1;if(array && !arrays)continue;
			var variants=gpu ? gpuVariants : cpuVariants;
			if(variants[index]==null) {
				if(budget>0){selectShader(gpu,array,index>=2);budget--;}
				else ready=false;
			}
		}
		return ready;
	}
	@:dox(hide)
	public function canWarmShaders(runtime:gx.runtime.GraphaxeRuntime):Bool {
		return !disposed && automaticShaderWarmup && resourceRuntime==runtime && runtime!=null && !runtime.contextLost
			&& (runtime.getGPUBackend()==GPUBackend.OPENGL || runtime.getGPUBackend()==GPUBackend.WEBGL);
	}
	@:dox(hide)
	public function hasColdShaders(runtime:gx.runtime.GraphaxeRuntime):Bool {
		if(runtime==null || runtime.contextLost)return false;
		var context=runtime.getTextureGenerationContext();
		if(context!=resourceContext || (context!=null && context.getTextureGeneration()!=resourceGeneration))return automaticShaderMask!=0;
		for(key in 0...8)if(automaticShaderMask&(1<<key)!=0) {
			var variant=modelVariants[key];
			if((!variant.array || allowsModelTextureArrays()) && (!variant.instanced || allowsModelInstancing()) && !isModelShaderReady(runtime,variant))return true;
		}
		return false;
	}
	@:dox(hide)
	public function warmShader(runtime:gx.runtime.GraphaxeRuntime):Void {
		if(!canWarmShaders(runtime))return;
		if(runtime.isRenderScopeActive() || (gx.runtime.GraphaxeRuntime.current!=null && gx.runtime.GraphaxeRuntime.current.isRenderScopeActive()))
			throw new gx.errors.StateError("Warm model shaders outside all rendering scopes.");
		if(runtime.window!=null)runtime.window.activate();adoptRuntime(runtime);
		for(key in 0...8)if(automaticShaderMask&(1<<key)!=0) {
			var variant=modelVariants[key];
			if((!variant.array || allowsModelTextureArrays()) && (!variant.instanced || allowsModelInstancing()) && !isModelShaderReady(runtime,variant)) {
				prepareModelShader(runtime,variant);return;
			}
		}
	}
	public function getModelShaderDomain():String return evidenceDomain;
	public function canPrepareModelShaders(runtime:gx.runtime.GraphaxeRuntime):Bool return canWarmShaders(runtime);
	public function allowsModelTextureArrays():Bool return textureArraysEnabled && arrayShadersAvailable;
	public function allowsModelInstancing():Bool return modelBatchingEnabled && canInstance;
	public function isModelShaderReady(runtime:gx.runtime.GraphaxeRuntime,variant:ModelShaderVariant):Bool {
		if(variant==null || disposed || runtime==null || resourceRuntime!=runtime)return false;
		var context=runtime.getTextureGenerationContext();
		if(context!=resourceContext || (context!=null && context.getTextureGeneration()!=resourceGeneration))return false;
		if((variant.array && !allowsModelTextureArrays()) || (variant.instanced && !allowsModelInstancing()))return false;
		return (variant.gpu ? gpuVariants : cpuVariants)[(variant.array ? 1 : 0)+(variant.instanced ? 2 : 0)]!=null;
	}
	/** Prepare one exact variant before first draw, or after generation loss. A fresh
	 * renderer adopts this runtime; a renderer owned by another runtime is not transferred.
	 * Creates no geometry buffers and remains available with automatic warmup disabled.
	 */
	public function prepareModelShader(runtime:gx.runtime.GraphaxeRuntime,variant:ModelShaderVariant):Bool {
		if(variant==null || runtime==null)throw new gx.errors.ArgumentError("Model shader preparation needs a runtime and variant.");
		if(runtime.isRenderScopeActive() || (gx.runtime.GraphaxeRuntime.current!=null && gx.runtime.GraphaxeRuntime.current.isRenderScopeActive()))
			throw new gx.errors.StateError("Prepare model shaders outside all rendering scopes.");
		if(disposed || runtime.contextLost || (resourceRuntime!=null && resourceRuntime!=runtime)
			|| (@:privateAccess runtime.disposed) || runtime.faulted
			|| (runtime.getGPUBackend()!=GPUBackend.OPENGL && runtime.getGPUBackend()!=GPUBackend.WEBGL))return false;
		if(runtime.window!=null)runtime.window.activate();adoptRuntime(runtime);
		if((variant.array && !allowsModelTextureArrays()) || (variant.instanced && !allowsModelInstancing()))return false;
		selectShader(variant.gpu,variant.array,variant.instanced);return true;
	}
	private function observeShaderTexture(texture:Texture,gpu:Bool,candidate:Bool,material:Material):Void {
		if(modelShaderObserver!=null && texture!=null && (material==null || material.samplerState==null || !material.samplerState.repeat))
			modelShaderObserver.observeModelShaderTexture(this,texture,gpu,candidate);
	}

	/** Release only renderer-owned buffers/programs. Textures and source geometry stay
	 * caller-owned. May be called again; a disposed renderer cannot be reused.
	 */
	public function dispose():Void {
		if(disposed)return;
		if(resourceRuntime!=null && resourceRuntime.isRenderScopeActive())
			throw new gx.errors.StateError("Dispose 3D resources outside active rendering.");
		releaseResources();disposed=true;modelBatchingAvailable=false;modelBatchingCapabilityKnown=false;
		uploadVertices=new Float32Array(0);uploadIndices=new UInt16Array(0);instanceData=new Float32Array(0);
		opaqueItems.resize(0);transparentItems.resize(0);evidenceTextures.resize(0);
		directionalLights.resize(0);pointLights.resize(0);spotLights.resize(0);activeStats=null;
		seeThrough.clear();
	}

	private function adoptRuntime(runtime:gx.runtime.GraphaxeRuntime):Void {
		var next=runtime.getTextureGenerationContext(),generation=next!=null ? next.getTextureGeneration() : -1;
		if(resourceRuntime!=runtime || resourceContext!=next || resourceGeneration!=generation) {
			if(resourceRuntime==runtime && (resourceContext!=next || resourceGeneration!=generation))forgetResources(true);
			else releaseResources();
			resourceRuntime=runtime;resourceContext=next;resourceGeneration=generation;
			runtime.addEventListener(Event.CONTEXT_LOST,onContextLost);
			runtime.addEventListener(Event.CONTEXT_INVALIDATING,onContextInvalidating);
			arrayShadersAvailable=runtime.supportsTextureArrays();
			instancing=runtime.getGLInstancingContext();
			canInstance=instancing!=null && instancing.supportsIndexedInstancing() && cast(GL.getParameter(GL.MAX_VERTEX_ATTRIBS),Int)>=13;
			modelBatchingAvailable=canInstance;
			modelBatchingCapabilityKnown=true;
		}
		gxe.assets._internal.ResidencyCoordinator.observeMemory(runtime,this);
		geometryResidency.setBudget(gxe.assets._internal.ResidencyCoordinator.budgetGeometry(runtime));
	}
	private function onContextLost(event:Event):Void {
		if(event.target!=resourceRuntime || disposed)return;
		forgetResources(true);
		resourceContext=null;resourceGeneration=-1;
		modelBatchingAvailable=false;modelBatchingCapabilityKnown=false;
	}
	private function onContextInvalidating(event:Event):Void {
		if(event.target!=resourceRuntime || disposed)return;
		var owner=resourceRuntime;
		releaseResources();
		// Keep the CPU staging association for inspection until readoption or
		// explicit disposal. There are no GPU names or subscriptions left here.
		resourceRuntime=owner;
	}

	private function releaseResources():Void {
		var owner=resourceRuntime;
		gxe.assets._internal.ResidencyCoordinator.forgetShaders(owner,this);
		gxe.assets._internal.ResidencyCoordinator.forgetGeometry(owner,this);
		var usage=owner!=null ? owner.painter.textureUsageObserver : null;
		if(Std.isOfType(usage,IModelTextureUsageObserver))
			(cast usage:IModelTextureUsageObserver).beginModelEvidence(evidenceDomain,false,false,MAX_INSTANCE_RUN);
		var live=owner!=null && !owner.contextLost && owner.getTextureGenerationContext()==resourceContext
			&& (resourceContext==null || resourceContext.getTextureGeneration()==resourceGeneration)
			&& (owner.getGPUBackend()==GPUBackend.OPENGL || owner.getGPUBackend()==GPUBackend.WEBGL);
		var previous=gx.runtime.Window.current,switched=false;
		if(live && gx.runtime.GraphaxeRuntime.current!=owner) {
			if(owner.isRenderScopeActive() || owner.window==null || previous==null)
				throw new gx.errors.StateError("Release 3D resources with their owning window current.");
			owner.window.activate();switched=true;
		}
		try if(live) {
			#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
			resources.dispose();
			#else
			for(state in cpuVariants)if(state!=null)resources.deleteProgram(state.program);
			for(state in gpuVariants)if(state!=null)resources.deleteProgram(state.program);
			if(vertexBuffer!=null)resources.deleteBuffer(vertexBuffer);
			if(indexBuffer!=null)resources.deleteBuffer(indexBuffer);
			if(instanceBuffer!=null)resources.deleteBuffer(instanceBuffer);
			for(handle in gpuVertexHandles)if(handle.buffer!=null)resources.deleteBuffer(handle.buffer);
			for(handle in gpuIndexHandles)if(handle.buffer!=null)resources.deleteBuffer(handle.buffer);
			#end
			owner.invalidateRenderStateCache();
		} catch(error:Dynamic) {if(switched)previous.activate();throw error;}
		if(switched)previous.activate();
		if(owner!=null) {
			owner.removeEventListener(Event.CONTEXT_LOST,onContextLost);
			owner.removeEventListener(Event.CONTEXT_INVALIDATING,onContextInvalidating);
		}
		forgetResources(!live);resourceRuntime=null;resourceContext=null;resourceGeneration=-1;
	}

	private function forgetResources(lostGeneration:Bool=false):Void {
		#if (!macro && lime_cffi && (lime_opengl || lime_opengles) && !(js && html5))
		// A proper host notifies at loss. This also disarms old aliases on a
		// generation-only fallback; late conflicting registrations are rejected.
		if(lostGeneration)resources.abandon();
		#end
		gxe.assets._internal.ResidencyCoordinator.forgetModelShaderEvidence(resourceRuntime,this);
		gxe.assets._internal.ResidencyCoordinator.forgetMemory(resourceRuntime,this);
		gxe.assets._internal.ResidencyCoordinator.forgetShaders(resourceRuntime,this);
		gxe.assets._internal.ResidencyCoordinator.forgetGeometry(resourceRuntime,this);
		geometryResidency.clear(lostGeneration);
		geometryResidency.setBudget(null);
		// Context-loss handles may share numeric names with new objects: never delete them.
		cpuVariants=[];gpuVariants=[];cpuShader=gpuShader=null;
		vertexBuffer=indexBuffer=instanceBuffer=null;
		vertexBufferBytes=indexBufferBytes=instanceBufferBytes=0;
		gpuVertexHandles=new ObjectMap();gpuIndexHandles=new ObjectMap();
		textureBinding.resolve(null);instancing=null;canInstance=false;
		modelBatchingAvailable=false;modelBatchingCapabilityKnown=false;
		cpuAttributesActive=false;
		arrayShadersAvailable=false;modelShaderObserver=null;
		opaqueItems.resize(0);transparentItems.resize(0);evidenceTextures.resize(0);
		directionalLights.resize(0);pointLights.resize(0);spotLights.resize(0);
	}

	/**
	 * Renders the current `View3D` scene into the active GPU context.
	 *
	 * The renderer currently targets OpenGL/WebGL backends only and silently
	 * skips rendering when the view, stage, or context are unavailable.
	 *
	 * @param view View whose stage and camera should be rendered.
	 * @param context Active GPU context bound to the view's target surface.
	 */
	public function render(view:View3D, context:GPUContext):Void
	{
		var previousStats = activeStats;
		activeStats = RenderStats3D.forRuntime(context != null ? context.runtime : null);
		var stats = activeStats;
		var startUs = 0.0;
		if (stats != null) { stats.beginFrame(context.runtime.renderFrameIndex); startUs = gx.utils.TimeTools.nowMicroseconds(); }
		try {
			renderScene(view, context);
		} catch (error:Dynamic) {
			clearCpuGeometryAttributes();
			if (stats != null) stats.recordCpu(gx.utils.TimeTools.nowMicroseconds() - startUs);
			activeStats = previousStats;
			throw error;
		}
		clearCpuGeometryAttributes();
		if (stats != null) stats.recordCpu(gx.utils.TimeTools.nowMicroseconds() - startUs);
		activeStats = previousStats;
	}
	private function clearCpuGeometryAttributes():Void {
		if (!cpuAttributesActive || cpuShader == null) return;
		if (cpuShader.positionLocation >= 0) GL.disableVertexAttribArray(cpuShader.positionLocation);
		if (cpuShader.texCoordLocation >= 0) GL.disableVertexAttribArray(cpuShader.texCoordLocation);
		if (cpuShader.colorLocation >= 0) GL.disableVertexAttribArray(cpuShader.colorLocation);
		cpuAttributesActive = false;
	}

	private function renderScene(view:View3D, context:GPUContext):Void
	{
		if(disposed)throw new gx.errors.StateError("Cannot draw a disposed 3D renderer.");
		if (view == null || context == null || view.stage3D == null) return;
		if (context.backend != GPUBackend.OPENGL && context.backend != GPUBackend.WEBGL) return;
		if(context.runtime==null || context.runtime.contextLost)return;
		adoptRuntime(context.runtime);
		var usage=context.runtime.painter.textureUsageObserver;
		modelShaderObserver=Std.isOfType(usage,IModelShaderUsageObserver) ? cast usage : null;
		if(automaticShaderWarmup)gxe.assets._internal.ResidencyCoordinator.observeShaders(context.runtime,this);

		var projection = new ProjectionParameters();
		projection.configure(context.width, context.height, view.camera);
		if (!projection.valid) return;
		geometryResidency.beginSubmission(gx.utils.TimeTools.nowSeconds());
		gxe.assets._internal.ResidencyCoordinator.observeGeometry(context.runtime,this);

		seeThrough.beginFrame();
		opaqueItems.resize(0);
		transparentItems.resize(0);
		directionalLights.resize(0);
		pointLights.resize(0);
		spotLights.resize(0);

		var identity = new Affine3D();
		identity.identity();
		var cameraWorld = new Affine3D();
		Affine3D.compose(view.camera.position, view.camera.rotation, view.camera.scale, cameraWorld);
		var cameraView = new Affine3D();
		if (!Affine3D.invert(cameraWorld, cameraView))
		{
			cameraView.identity();
		}

		collectRenderItems(view.stage3D, identity, 1.0, cameraView, opaqueItems, transparentItems, directionalLights, pointLights, spotLights);
		var lighting = new LightingParameters();
		lighting.configure(view.stage3D, directionalLights, pointLights, spotLights);

		if (view.stage3D.clear)
		{
			context.clear(view.stage3D.clearColor, view.stage3D.clearAlpha, true, true);
		}

		prepareDrawState();
		opaqueItems.sort(function(left, right)
		{
			return compareFloats(left.sortDepth, right.sortDepth);
		});
		transparentItems.sort(function(left, right)
		{
			return compareFloats(right.sortDepth, left.sortDepth);
		});

		drawOpaqueItems(context,view,cameraWorld,cameraView,projection,lighting);

		GL.depthMask(false);
		for (item in transparentItems)
		{
			drawItem(item, context, view, cameraWorld, cameraView, projection, lighting);
		}
		GL.depthMask(true);
	}

	private function collectRenderItems(node:DisplayObject3D, parentWorld:Affine3D, parentAlpha:Float, cameraView:Affine3D, opaque:Array<View3DRenderItem>,
			transparent:Array<View3DRenderItem>, directionalLights:Array<DirectionalLightRenderState>, pointLights:Array<PointLightRenderState>,
			spotLights:Array<SpotLightRenderState>):Void
	{
		if (node == null || !node.visible || node.alpha <= 0.0) return;

		var local = new Affine3D();
		Affine3D.compose(node.position, node.rotation, node.scale, local);
		var world = new Affine3D();
		Affine3D.append(parentWorld, local, world);
		var worldAlpha = parentAlpha * node.alpha;

		var light:DirectionalLight = Std.downcast(node, DirectionalLight);
		if (light != null && light.intensity > 0.0 && worldAlpha > 0.0)
		{
			directionalLights.push(new DirectionalLightRenderState(light, world, worldAlpha));
		}

		var spotLight:SpotLight = Std.downcast(node, SpotLight);
		if (spotLight != null && spotLight.intensity > 0.0 && worldAlpha > 0.0)
		{
			spotLights.push(new SpotLightRenderState(spotLight, world, worldAlpha));
		}
		else
		{
			var pointLight:PointLight = Std.downcast(node, PointLight);
			if (pointLight != null && pointLight.intensity > 0.0 && worldAlpha > 0.0)
			{
				pointLights.push(new PointLightRenderState(pointLight, world, worldAlpha));
			}
		}

		var mesh:Mesh3D = Std.downcast(node, Mesh3D);
		if (mesh != null && mesh.vertexData != null && mesh.indexData != null && mesh.numVertices > 0 && mesh.numIndices > 0)
		{
			var image:Image3D = Std.downcast(node, Image3D);
			var item = new View3DRenderItem(mesh, world, worldAlpha, image != null ? image.billboardMode : BillboardMode.NONE);
			item.sortDepth = cameraView.transformZ(world.m03, world.m13, world.m23);
			if (worldAlpha < 0.999 || mesh.__isSeeThrough(seeThrough)) transparent.push(item); else opaque.push(item);
		}

		var container:DisplayObjectContainer3D = Std.downcast(node, DisplayObjectContainer3D);
		if (container == null) return;

		for (child in container.getChildren())
		{
			collectRenderItems(child, world, worldAlpha, cameraView, opaque, transparent, directionalLights, pointLights, spotLights);
		}
	}

	private function drawOpaqueItems(context:GPUContext,view:View3D,cameraWorld:Affine3D,cameraView:Affine3D,projection:ProjectionParameters,lighting:LightingParameters):Void {
		var nextInstancing=context.getGLInstancingContext();
		if(instancing!=nextInstancing) {
			instancing=nextInstancing;
			canInstance=instancing!=null && instancing.supportsIndexedInstancing() && cast(GL.getParameter(GL.MAX_VERTEX_ATTRIBS),Int)>=13;
			modelBatchingAvailable=canInstance;
			modelBatchingCapabilityKnown=true;
		}
		var usage=context.runtime!=null ? context.runtime.painter.textureUsageObserver : null;
		var observer:IModelTextureUsageObserver=Std.isOfType(usage,IModelTextureUsageObserver) ? cast usage : null;
		var evidenceArrays=textureArraysEnabled && context.runtime!=null && context.runtime.supportsTextureArrays();
		if(observer!=null)observer.beginModelEvidence(evidenceDomain,modelBatchingEnabled && canInstance,evidenceArrays,MAX_INSTANCE_RUN);
		if(!modelBatchingEnabled || !canInstance) {
			for(item in opaqueItems)drawItem(item,context,view,cameraWorld,cameraView,projection,lighting);return;
		}
		// Observe/resolve at the draw boundary, never cache native bindings between frames.
		for(index in 0...opaqueItems.length) {
			var item=opaqueItems[index];
			if(!canUseGpuMeshPath(item,lighting))continue;
			var previous=index>0 ? opaqueItems[index-1] : null,next=index+1<opaqueItems.length ? opaqueItems[index+1] : null;
			if(!(previous!=null && canUseGpuMeshPath(previous,lighting) && compatibleGeometry(item,previous))
				&& !(next!=null && canUseGpuMeshPath(next,lighting) && compatibleGeometry(item,next)))continue;
			var material=item.mesh.material;
			item.binding=context.prepareTextureBinding(material.texture,new TextureBinding(),textureArraysEnabled,true,material.samplerState!=null && material.samplerState.repeat);
			item.bindingRevision=item.binding.source!=null ? item.binding.source.data.contentRevision : -1;
		}
		// Observers normally cannot mutate resources. Still reject invalidated earlier
		// bindings if a later callback changes a source during this preparation pass.
		for(item in opaqueItems)if(item.binding!=null && !bindingCurrent(item))item.binding=null;
		if(observer!=null)observeModelRuns(observer,evidenceArrays);
		var start=0;
		while(start<opaqueItems.length) {
			var end=start+1,first=opaqueItems[start];
			while(end<opaqueItems.length && end-start<MAX_INSTANCE_RUN && compatibleInstances(first,opaqueItems[end]))end++;
			if(end-start>1)drawItemGpu(first,context,cameraView,projection,lighting,start,end);
			else drawItem(first,context,view,cameraWorld,cameraView,projection,lighting);
			start=end;
		}
	}

	private function observeModelRuns(observer:IModelTextureUsageObserver,arrays:Bool):Void {
		var start=0;
		while(start<opaqueItems.length) {
			var first=opaqueItems[start],end=start+1;
			// Only the renderer can establish geometry, lighting, material and order compatibility.
			while(first.binding!=null && end<opaqueItems.length && opaqueItems[end].binding!=null
				&& compatibleGeometry(first,opaqueItems[end]))end++;
			var sampler=first.mesh.material!=null ? first.mesh.material.samplerState : null;
			if(end-start>1 && end-start<=observer.getModelEvidenceLimit() && (sampler==null || !sampler.repeat)) {
				evidenceTextures.resize(0);var draws=0,run=0,previous:View3DRenderItem=null,valid=true;
				for(index in start...end) {
					var item=opaqueItems[index];
					if(item.binding.source==null){valid=false;break;}
					evidenceTextures.push(item.binding.source);
					if(run==0 || run>=MAX_INSTANCE_RUN || !compatibleInstances(previous,item)){draws++;run=0;}
					run++;previous=item;
				}
				if(valid)observer.observeModelTextureRun(evidenceDomain,evidenceTextures,draws,arrays,MAX_INSTANCE_RUN);
				evidenceTextures.resize(0);
			}
			start=end;
		}
	}

	private static function compatibleInstances(a:View3DRenderItem,b:View3DRenderItem):Bool {
		if(a.binding==null || b.binding==null)return false;
		if(!compatibleGeometry(a,b))return false;
		return a.binding.handle==b.binding.handle && (a.binding.arrayLayer>=0)==(b.binding.arrayLayer>=0);
	}

	private static function compatibleGeometry(a:View3DRenderItem,b:View3DRenderItem):Bool {
		if(a.mesh.vertexData!=b.mesh.vertexData || a.mesh.indexData!=b.mesh.indexData)return false;
		if(a.mesh.receivesLight!=b.mesh.receivesLight || a.mesh.lightCeiling!=b.mesh.lightCeiling)return false;
		var left=a.mesh.material.samplerState,right=b.mesh.material.samplerState;
		return left==right || (left!=null && right!=null && left.smoothingMode==right.smoothingMode && left.repeat==right.repeat);
	}

	private static function bindingCurrent(item:View3DRenderItem):Bool {
		var binding=item.binding,source=binding.source;
		if(item.mesh.material.texture!=source)return false;
		if(source==null)return binding.backing==null;
		if(source.data.disposed || source.data.contentRevision!=item.bindingRevision)return false;
		if(binding.backing==null || binding.backing.data.disposed)return false;
		if(binding.placed) {
			var placement=source.data.placement;
			if(placement==null || !placement.valid || placement.backing!=binding.backing)return false;
			if(placement.offsetU!=binding.offsetU || placement.offsetV!=binding.offsetV || placement.scaleU!=binding.scaleU || placement.scaleV!=binding.scaleV)return false;
		}
		return binding.arrayLayer<0 || binding.backing.data.arrayFamilyLayer==binding.arrayLayer;
	}

	private function drawItem(item:View3DRenderItem, context:GPUContext, view:View3D, cameraWorld:Affine3D, cameraView:Affine3D, projection:ProjectionParameters,
			lighting:LightingParameters):Void
	{
		if (canUseGpuMeshPath(item, lighting))
		{
			drawItemGpu(item, context, cameraView, projection, lighting);
			return;
		}

		drawItemCpu(item, context, view, cameraWorld, cameraView, projection, lighting);
	}

	private function drawItemCpu(item:View3DRenderItem, context:GPUContext, view:View3D, cameraWorld:Affine3D, cameraView:Affine3D, projection:ProjectionParameters,
			lighting:LightingParameters):Void
	{
		var mesh = item.mesh;
		var vertexData = mesh.vertexData;
		var indexData = mesh.indexData;
		if (vertexData == null || indexData == null || vertexData.numVertices == 0 || indexData.numIndices == 0) return;

		var format = vertexData.format != null ? vertexData.format : Mesh3D.VERTEX_FORMAT;
		var position = format.requireAttribute(VertexDataFormat.ATTRIBUTE_POSITION);
		var texCoords = format.getAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS);
		var color = format.getAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		var normals = format.getAttribute(VertexDataFormat.ATTRIBUTE_NORMAL);

		var vertexFloatCount = vertexData.numVertices * FLOATS_PER_VERTEX;
		ensureUploadCapacity(vertexFloatCount, indexData.numIndices);

		var raw = vertexData.rawData;
		var stride = format.stride;
		var cameraPosition = view.camera.position;
		var cameraRight = cameraWorld.getBasisXNormalized();
		var cameraUp = cameraWorld.getBasisYNormalized();
		var cameraForward = cameraWorld.getBasisZNormalized();
		var scaleX = item.world.getScaleX();
		var scaleY = item.world.getScaleY();
		var scaleZ = item.world.getScaleZ();
		var originWorldX = item.world.m03;
		var originWorldY = item.world.m13;
		var originWorldZ = item.world.m23;

		for (vertexID in 0...vertexData.numVertices)
		{
			var sourceOffset = vertexID * stride;
			var localX = raw[sourceOffset + position.offset];
			var localY = position.size > 1 ? raw[sourceOffset + position.offset + 1] : 0.0;
			var localZ = position.size > 2 ? raw[sourceOffset + position.offset + 2] : 0.0;

			var cameraX:Float;
			var cameraY:Float;
			var cameraZ:Float;
			var worldX:Float;
			var worldY:Float;
			var worldZ:Float;

			switch (item.billboardMode)
			{
				case FULL:
					worldX = originWorldX
						+ cameraRight.x * (localX * scaleX)
						+ cameraUp.x * (localY * scaleY)
						+ cameraForward.x * (localZ * scaleZ);
					worldY = originWorldY
						+ cameraRight.y * (localX * scaleX)
						+ cameraUp.y * (localY * scaleY)
						+ cameraForward.y * (localZ * scaleZ);
					worldZ = originWorldZ
						+ cameraRight.z * (localX * scaleX)
						+ cameraUp.z * (localY * scaleY)
						+ cameraForward.z * (localZ * scaleZ);

				case Y_AXIS:
					var toCameraX = cameraPosition.x - originWorldX;
					var toCameraZ = cameraPosition.z - originWorldZ;
					var length = Math.sqrt(toCameraX * toCameraX + toCameraZ * toCameraZ);
					if (length <= 0.00001)
					{
						toCameraX = cameraForward.x;
						toCameraZ = cameraForward.z;
						length = Math.sqrt(toCameraX * toCameraX + toCameraZ * toCameraZ);
					}
					if (length <= 0.00001) length = 1.0;
					var forwardX = toCameraX / length;
					var forwardZ = toCameraZ / length;
					var rightX = forwardZ;
					var rightY = 0.0;
					var rightZ = -forwardX;
					worldX = originWorldX + rightX * (localX * scaleX) + forwardX * (localZ * scaleZ);
					worldY = originWorldY + rightY * (localX * scaleX) + (localY * scaleY);
					worldZ = originWorldZ + rightZ * (localX * scaleX) + forwardZ * (localZ * scaleZ);

				case NONE:
					worldX = item.world.transformX(localX, localY, localZ);
					worldY = item.world.transformY(localX, localY, localZ);
					worldZ = item.world.transformZ(localX, localY, localZ);
			}

			cameraX = cameraView.transformX(worldX, worldY, worldZ);
			cameraY = cameraView.transformY(worldX, worldY, worldZ);
			cameraZ = cameraView.transformZ(worldX, worldY, worldZ);

			var targetOffset = vertexID * FLOATS_PER_VERTEX;
			uploadVertices[targetOffset + POSITION_CLIP_OFFSET] = cameraX * projection.scaleX;
			// Y is NEGATED on purpose. graphaxe is a 2D engine first, with a top-left,
			// Y-DOWN screen-space origin; negating clip-space Y makes 3D agree with that
			// origin so 2D and 3D share one coordinate system (a 2D HUD drawn over a View3D
			// lines up without a per-axis conversion). The trade-off: 3D world space is
			// Y-DOWN too, i.e. "up" is -Y. Author meshes and cameras accordingly
			// (see graphaxe-engine/COORDINATES.md and gxe.utils.Camera3DUtil). Keep this in
			// sync with the GPU path's gl_Position.y.
			uploadVertices[targetOffset + POSITION_CLIP_OFFSET + 1] = -cameraY * projection.scaleY;
			uploadVertices[targetOffset + POSITION_CLIP_OFFSET + 2] = projection.depthScale * cameraZ - projection.depthOffset;
			uploadVertices[targetOffset + POSITION_CLIP_OFFSET + 3] = cameraZ;

			if (texCoords != null && texCoords.size >= 2)
			{
				uploadVertices[targetOffset + TEX_COORD_OFFSET] = raw[sourceOffset + texCoords.offset];
				uploadVertices[targetOffset + TEX_COORD_OFFSET + 1] = raw[sourceOffset + texCoords.offset + 1];
			}
			else
			{
				uploadVertices[targetOffset + TEX_COORD_OFFSET] = 0.0;
				uploadVertices[targetOffset + TEX_COORD_OFFSET + 1] = 0.0;
			}

			var localAlpha = color != null && color.size >= 4 ? raw[sourceOffset + color.offset + 3] : 1.0;
			var finalAlpha = localAlpha * item.worldAlpha;
			var red = color != null && color.size >= 1 ? raw[sourceOffset + color.offset] : 1.0;
			var green = color != null && color.size >= 2 ? raw[sourceOffset + color.offset + 1] : 1.0;
			var blue = color != null && color.size >= 3 ? raw[sourceOffset + color.offset + 2] : 1.0;
			if (lighting.enabled && mesh.receivesLight && normals != null && normals.size >= 3)
			{
				var localNormalX = raw[sourceOffset + normals.offset];
				var localNormalY = raw[sourceOffset + normals.offset + 1];
				var localNormalZ = raw[sourceOffset + normals.offset + 2];
				var worldNormal = item.world.transformDirection(localNormalX, localNormalY, localNormalZ);
				var litColor = lighting.apply(worldX, worldY, worldZ, worldNormal.x, worldNormal.y, worldNormal.z, mesh.lightCeiling);
				red *= litColor.red;
				green *= litColor.green;
				blue *= litColor.blue;
			}
			uploadVertices[targetOffset + COLOR_OFFSET] = red * finalAlpha;
			uploadVertices[targetOffset + COLOR_OFFSET + 1] = green * finalAlpha;
			uploadVertices[targetOffset + COLOR_OFFSET + 2] = blue * finalAlpha;
			uploadVertices[targetOffset + COLOR_OFFSET + 3] = finalAlpha;
		}

		for (indexID in 0...indexData.numIndices)
		{
			uploadIndices[indexID] = indexData.rawData[indexID];
		}

		var texture = mesh.material != null ? mesh.material.texture : null;
		observeShaderTexture(texture,false,false,mesh.material);
		var binding=context.prepareTextureBinding(texture,textureBinding,textureArraysEnabled,true,mesh.material!=null && mesh.material.samplerState!=null && mesh.material.samplerState.repeat);
		var textureHandle = binding.handle;
		var textured = textureHandle != null && textureHandle.native != null && (textureHandle.glTarget == GL.TEXTURE_2D || binding.arrayLayer>=0);

		var vertexUpload = vertexFloatCount == uploadVertices.length ? uploadVertices : uploadVertices.subarray(0, vertexFloatCount);
		var indexUpload = indexData.numIndices == uploadIndices.length ? uploadIndices : uploadIndices.subarray(0, indexData.numIndices);

		automaticShaderMask|=1<<(textured && binding.arrayLayer>=0 ? 1 : 0);
		cpuShader=selectShader(false,textured && binding.arrayLayer>=0);
		ensureCpuBuffers();
		GL.useProgram(cpuShader.program);
		GL.bindBuffer(GL.ARRAY_BUFFER, vertexBuffer);
		uploadBuffer(GL.ARRAY_BUFFER, vertexUpload, GL.DYNAMIC_DRAW);
		vertexBufferBytes=vertexUpload.byteLength;
		GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, indexBuffer);
		uploadBuffer(GL.ELEMENT_ARRAY_BUFFER, indexUpload, GL.DYNAMIC_DRAW);
		indexBufferBytes=indexUpload.byteLength;
		if (activeStats != null) activeStats.recordUpload(vertexFloatCount * Float32Array.BYTES_PER_ELEMENT + indexData.numIndices * UInt16Array.BYTES_PER_ELEMENT);

		cpuAttributesActive = true;
		GL.enableVertexAttribArray(cpuShader.positionLocation);
		GL.enableVertexAttribArray(cpuShader.texCoordLocation);
		GL.enableVertexAttribArray(cpuShader.colorLocation);
		GL.vertexAttribPointer(cpuShader.positionLocation, 4, GL.FLOAT, false, STRIDE_BYTES, POSITION_CLIP_OFFSET * 4);
		GL.vertexAttribPointer(cpuShader.texCoordLocation, 2, GL.FLOAT, false, STRIDE_BYTES, TEX_COORD_OFFSET * 4);
		GL.vertexAttribPointer(cpuShader.colorLocation, 4, GL.FLOAT, false, STRIDE_BYTES, COLOR_OFFSET * 4);

		if (textured)
		{
			GL.activeTexture(GL.TEXTURE0);
			GL.bindTexture(textureHandle.glTarget, cast textureHandle.native);
			applySamplerState(textureHandle,binding.backing,mesh.material!=null ? mesh.material.samplerState : null);
			applyTextureBinding(binding,cpuShader);
			GL.uniform1i(cpuShader.samplerLocation, 0);
			GL.uniform1f(cpuShader.texturedLocation, 1.0);
			GL.uniform1f(cpuShader.texturePmaLocation, texture.data != null && texture.data.premultipliedAlpha ? 1.0 : 0.0);
		}
		else
		{
			GL.bindTexture(GL.TEXTURE_2D, null);
			GL.uniform1f(cpuShader.texturedLocation, 0.0);
			GL.uniform1f(cpuShader.texturePmaLocation, 0.0);
		}

		GL.drawElements(GL.TRIANGLES, indexData.numIndices, GL.UNSIGNED_SHORT, 0);
		if (activeStats != null) activeStats.recordDraw(indexData.numIndices);
	}

	private function canUseGpuMeshPath(item:View3DRenderItem, lighting:LightingParameters):Bool
	{
		if (item == null || item.mesh == null) return false;
		if (item.billboardMode != BillboardMode.NONE) return false;

		var mesh = item.mesh;
		var material = mesh.material;
		if (material == null || !material.hasExactMaterialClass(Material)) return false;
		if (mesh.vertexData == null || mesh.indexData == null) return false;
		if (mesh.vertexData.format == null || !Mesh3D.VERTEX_FORMAT.matches(mesh.vertexData.format)) return false;
		if (lighting.pointLights != null && lighting.pointLights.length > 0) return false;
		if (lighting.spotLights != null && lighting.spotLights.length > 0) return false;
		if (lighting.directionalLights != null && lighting.directionalLights.length > GPU_MAX_DIRECTIONAL_LIGHTS) return false;
		return true;
	}

	private function drawItemGpu(item:View3DRenderItem, context:GPUContext, cameraView:Affine3D, projection:ProjectionParameters, lighting:LightingParameters,instanceStart:Int=0,instanceEnd:Int=0):Void
	{
		var mesh = item.mesh;
		var vertexData = mesh.vertexData;
		var indexData = mesh.indexData;
		if (vertexData == null || indexData == null || vertexData.numVertices == 0 || indexData.numIndices == 0) return;

		var vertexHandle:Basic3DVertexBufferHandle=null,indexHandle:Basic3DIndexBufferHandle=null;
		try {
			vertexHandle=ensureGpuVertexHandle(vertexData);indexHandle=ensureGpuIndexHandle(indexData);
			drawGpuHandles(item,context,cameraView,projection,lighting,vertexHandle,indexHandle,instanceStart,instanceEnd);
		} catch(error:Dynamic) {
			if(gpuShader!=null && instancing!=null)clearInstanceAttributes(gpuShader);
			clearGpuGeometryAttributes();releaseTransientGeometry(vertexHandle,indexHandle);throw error;
		}
		clearGpuGeometryAttributes();
		releaseTransientGeometry(vertexHandle,indexHandle);
	}

	private function clearGpuGeometryAttributes():Void {
		// GX may next use a shader with fewer inputs. Never leave enabled attributes
		// referring to a draw-local buffer that is about to be deleted.
		if(gpuShader==null)return;
		if(gpuShader.gpuPositionLocation>=0)GL.disableVertexAttribArray(gpuShader.gpuPositionLocation);
		if(gpuShader.gpuTexCoordLocation>=0)GL.disableVertexAttribArray(gpuShader.gpuTexCoordLocation);
		if(gpuShader.gpuColorLocation>=0)GL.disableVertexAttribArray(gpuShader.gpuColorLocation);
		if(gpuShader.gpuNormalLocation>=0)GL.disableVertexAttribArray(gpuShader.gpuNormalLocation);
	}

	private function releaseTransientGeometry(vertex:Basic3DVertexBufferHandle,index:Basic3DIndexBufferHandle):Void {
		if(vertex!=null && vertex.transient && vertex.buffer!=null){resources.deleteBuffer(vertex.buffer);vertex.buffer=null;}
		if(index!=null && index.transient && index.buffer!=null){resources.deleteBuffer(index.buffer);index.buffer=null;}
	}

	private function drawGpuHandles(item:View3DRenderItem,context:GPUContext,cameraView:Affine3D,projection:ProjectionParameters,lighting:LightingParameters,
		vertexHandle:Basic3DVertexBufferHandle,indexHandle:Basic3DIndexBufferHandle,instanceStart:Int,instanceEnd:Int):Void {
		var mesh=item.mesh,indexData=mesh.indexData;

		var texture = mesh.material != null ? mesh.material.texture : null;
		if(modelShaderObserver!=null) {
			if(instanceEnd-instanceStart>1) {
				var previous:gx.textures.TextureData=null;
				for(i in instanceStart...instanceEnd) {
					var material=opaqueItems[i].mesh.material,source=material.texture;
					if(source!=null && source.data!=previous){observeShaderTexture(source,true,true,material);previous=source.data;}
				}
			} else observeShaderTexture(texture,true,item.binding!=null,mesh.material);
		}
		var binding=item.binding!=null ? item.binding : context.prepareTextureBinding(texture,textureBinding,textureArraysEnabled,true,mesh.material!=null && mesh.material.samplerState!=null && mesh.material.samplerState.repeat);
		var textureHandle = binding.handle;
		var textured = textureHandle != null && textureHandle.native != null && (textureHandle.glTarget == GL.TEXTURE_2D || binding.arrayLayer>=0);

		var instanced=instanceEnd-instanceStart>1;
		automaticShaderMask|=1<<((textured && binding.arrayLayer>=0 ? 3 : 2)+(instanced ? 4 : 0));
		gpuShader=selectShader(true,textured && binding.arrayLayer>=0,instanced);
		GL.useProgram(gpuShader.program);
		GL.bindBuffer(GL.ARRAY_BUFFER, vertexHandle.buffer);
		GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, indexHandle.buffer);
		GL.enableVertexAttribArray(gpuShader.gpuPositionLocation);
		GL.enableVertexAttribArray(gpuShader.gpuTexCoordLocation);
		GL.enableVertexAttribArray(gpuShader.gpuColorLocation);
		GL.enableVertexAttribArray(gpuShader.gpuNormalLocation);
		GL.vertexAttribPointer(gpuShader.gpuPositionLocation, 3, GL.FLOAT, false, Mesh3D.STRIDE * Float32Array.BYTES_PER_ELEMENT, Mesh3D.POSITION_OFFSET * Float32Array.BYTES_PER_ELEMENT);
		GL.vertexAttribPointer(gpuShader.gpuTexCoordLocation, 2, GL.FLOAT, false, Mesh3D.STRIDE * Float32Array.BYTES_PER_ELEMENT, Mesh3D.TEX_COORD_OFFSET * Float32Array.BYTES_PER_ELEMENT);
		GL.vertexAttribPointer(gpuShader.gpuColorLocation, 4, GL.FLOAT, false, Mesh3D.STRIDE * Float32Array.BYTES_PER_ELEMENT, Mesh3D.COLOR_OFFSET * Float32Array.BYTES_PER_ELEMENT);
		GL.vertexAttribPointer(gpuShader.gpuNormalLocation, 3, GL.FLOAT, false, Mesh3D.STRIDE * Float32Array.BYTES_PER_ELEMENT, Mesh3D.NORMAL_OFFSET * Float32Array.BYTES_PER_ELEMENT);

		if(!instanced)GL.uniform1f(gpuShader.gpuAlphaLocation, item.worldAlpha);
		GL.uniform2f(gpuShader.gpuProjectionScaleLocation, projection.scaleX, projection.scaleY);
		GL.uniform2f(gpuShader.gpuDepthParamsLocation, projection.depthScale, projection.depthOffset);
		GL.uniform1f(gpuShader.gpuLightingEnabledLocation, lighting.enabled ? 1.0 : 0.0);
		GL.uniform1f(gpuShader.gpuReceivesLightLocation, mesh.receivesLight ? 1.0 : 0.0);
		GL.uniform1f(gpuShader.gpuLightCeilingLocation, mesh.lightCeiling);
		GL.uniform3f(gpuShader.gpuAmbientLightLocation, lighting.ambientRed, lighting.ambientGreen, lighting.ambientBlue);

		var directionalCount = lighting.directionalLights != null ? lighting.directionalLights.length : 0;
		if (directionalCount > GPU_MAX_DIRECTIONAL_LIGHTS) directionalCount = GPU_MAX_DIRECTIONAL_LIGHTS;
		GL.uniform1i(gpuShader.gpuDirectionalLightCountLocation, directionalCount);
		for (lightIndex in 0...directionalCount)
		{
			var light = lighting.directionalLights[lightIndex];
			GL.uniform3f(gpuShader.gpuDirectionalLightDirectionLocations[lightIndex], light.direction.x, light.direction.y, light.direction.z);
			GL.uniform3f(gpuShader.gpuDirectionalLightColorLocations[lightIndex], light.red * light.intensity, light.green * light.intensity, light.blue * light.intensity);
		}

		if(!instanced) {
			GL.uniform4f(gpuShader.gpuModelRow0Location, item.world.m00, item.world.m01, item.world.m02, item.world.m03);
			GL.uniform4f(gpuShader.gpuModelRow1Location, item.world.m10, item.world.m11, item.world.m12, item.world.m13);
			GL.uniform4f(gpuShader.gpuModelRow2Location, item.world.m20, item.world.m21, item.world.m22, item.world.m23);
		}
		GL.uniform4f(gpuShader.gpuViewRow0Location, cameraView.m00, cameraView.m01, cameraView.m02, cameraView.m03);
		GL.uniform4f(gpuShader.gpuViewRow1Location, cameraView.m10, cameraView.m11, cameraView.m12, cameraView.m13);
		GL.uniform4f(gpuShader.gpuViewRow2Location, cameraView.m20, cameraView.m21, cameraView.m22, cameraView.m23);

		if(!instanced) {
			var basisX = item.world.getBasisXNormalized();
			var basisY = item.world.getBasisYNormalized();
			var basisZ = item.world.getBasisZNormalized();
			GL.uniform3f(gpuShader.gpuNormalRow0Location, basisX.x, basisY.x, basisZ.x);
			GL.uniform3f(gpuShader.gpuNormalRow1Location, basisX.y, basisY.y, basisZ.y);
			GL.uniform3f(gpuShader.gpuNormalRow2Location, basisX.z, basisY.z, basisZ.z);
		}

		if (textured)
		{
			GL.activeTexture(GL.TEXTURE0);
			GL.bindTexture(textureHandle.glTarget, cast textureHandle.native);
			applySamplerState(textureHandle, binding.backing, mesh.material != null ? mesh.material.samplerState : null);
			if(!instanced)applyTextureBinding(binding,gpuShader);
			GL.uniform1i(gpuShader.gpuSamplerLocation, 0);
			GL.uniform1f(gpuShader.gpuTexturedLocation, 1.0);
			if(!instanced)GL.uniform1f(gpuShader.gpuTexturePmaLocation, texture.data != null && texture.data.premultipliedAlpha ? 1.0 : 0.0);
		}
		else
		{
			GL.bindTexture(GL.TEXTURE_2D, null);
			GL.uniform1f(gpuShader.gpuTexturedLocation, 0.0);
			GL.uniform1f(gpuShader.gpuTexturePmaLocation, 0.0);
		}

		if(instanced) {
			var count=instanceEnd-instanceStart;
			uploadInstances(instanceStart,instanceEnd,gpuShader);
			try instancing.drawElementsInstanced(GL.TRIANGLES,indexData.numIndices,GL.UNSIGNED_SHORT,0,count)
			catch(error:Dynamic){clearInstanceAttributes(gpuShader);throw error;}
			clearInstanceAttributes(gpuShader);
			if(activeStats!=null)activeStats.recordDraw(indexData.numIndices,count);
		} else {
			GL.drawElements(GL.TRIANGLES,indexData.numIndices,GL.UNSIGNED_SHORT,0);
			if(activeStats!=null)activeStats.recordDraw(indexData.numIndices);
		}
	}

	private function uploadInstances(start:Int,end:Int,state:Basic3DShader):Void {
		var floats=(end-start)*INSTANCE_FLOATS;
		if(instanceData.length<floats)instanceData=new Float32Array(expandCapacity(instanceData.length,floats));
		for(index in start...end) {
			var item=opaqueItems[index],world=item.world,binding=item.binding,offset=(index-start)*INSTANCE_FLOATS;
			var x=world.getBasisXNormalized(),y=world.getBasisYNormalized(),z=world.getBasisZNormalized();
			instanceData[offset++]=world.m00;instanceData[offset++]=world.m01;instanceData[offset++]=world.m02;instanceData[offset++]=world.m03;
			instanceData[offset++]=world.m10;instanceData[offset++]=world.m11;instanceData[offset++]=world.m12;instanceData[offset++]=world.m13;
			instanceData[offset++]=world.m20;instanceData[offset++]=world.m21;instanceData[offset++]=world.m22;instanceData[offset++]=world.m23;
			instanceData[offset++]=x.x;instanceData[offset++]=y.x;instanceData[offset++]=z.x;instanceData[offset++]=0;
			instanceData[offset++]=x.y;instanceData[offset++]=y.y;instanceData[offset++]=z.y;instanceData[offset++]=0;
			instanceData[offset++]=x.z;instanceData[offset++]=y.z;instanceData[offset++]=z.z;instanceData[offset++]=0;
			instanceData[offset++]=binding.offsetU;instanceData[offset++]=binding.offsetV;instanceData[offset++]=binding.scaleU;instanceData[offset++]=binding.scaleV;
			instanceData[offset++]=binding.minU;instanceData[offset++]=binding.minV;instanceData[offset++]=binding.maxU;instanceData[offset++]=binding.maxV;
			instanceData[offset++]=item.worldAlpha;instanceData[offset++]=binding.arrayLayer;instanceData[offset++]=binding.clampRegion ? 1 : 0;
			instanceData[offset++]=binding.source!=null && binding.source.data.premultipliedAlpha ? 1 : 0;
		}
		if(instanceBuffer==null)instanceBuffer=resources.createBuffer();
		GL.bindBuffer(GL.ARRAY_BUFFER,instanceBuffer);
		uploadBuffer(GL.ARRAY_BUFFER,instanceData.subarray(0,floats),GL.DYNAMIC_DRAW);
		instanceBufferBytes=floats*Float32Array.BYTES_PER_ELEMENT;
		if(activeStats!=null)activeStats.recordUpload(floats*Float32Array.BYTES_PER_ELEMENT);
		for(index in 0...state.instanceLocations.length) {
			var location=state.instanceLocations[index];if(location<0)continue;
			GL.enableVertexAttribArray(location);
			GL.vertexAttribPointer(location,4,GL.FLOAT,false,INSTANCE_FLOATS*4,index*16);
			instancing.setVertexAttributeDivisor(location,1);
		}
	}

	private function clearInstanceAttributes(state:Basic3DShader):Void {
		for(location in state.instanceLocations)if(location>=0) {
			instancing.setVertexAttributeDivisor(location,0);GL.disableVertexAttribArray(location);
		}
	}

	private function prepareDrawState():Void
	{
		GL.disable(GL.CULL_FACE);
		GL.enable(GL.DEPTH_TEST);
		GL.depthFunc(GL.LEQUAL);
		GL.depthMask(true);
		GL.enable(GL.BLEND);
		GL.blendFunc(GL.ONE, GL.ONE_MINUS_SRC_ALPHA);
	}

	private function ensureCpuBuffers():Void {
		if(vertexBuffer==null)vertexBuffer=resources.createBuffer();
		if(indexBuffer==null)indexBuffer=resources.createBuffer();
	}

	private function selectShader(gpu:Bool,array:Bool,instanced:Bool=false):Basic3DShader {
		var variants=gpu ? gpuVariants : cpuVariants,index=(array ? 1 : 0)+(instanced ? 2 : 0);
		var state=variants[index];
		if(state!=null)return state;
		var compileStart=gx.utils.TimeTools.nowSeconds();
		state=new Basic3DShader();
		var vertexSource=gpu ? GPU_VERTEX_SHADER_SOURCE : VERTEX_SHADER_SOURCE;
		var fragmentSource=FRAGMENT_SHADER_SOURCE;
		if(instanced) {
			vertexSource=instanceVertexShader(vertexSource);
			fragmentSource=instanceFragmentShader(fragmentSource);
		}
		if(array) {
			vertexSource=arrayShaderSource(vertexSource,true);
			fragmentSource=arrayShaderSource(fragmentSource,false);
			if(instanced) {
				fragmentSource=StringTools.replace(fragmentSource,"uniform float u_textureLayer;","");
				fragmentSource=StringTools.replace(fragmentSource,"u_textureLayer","v_instanceParams.y");
			}
		}
		var vertex=compileShader(GL.VERTEX_SHADER,vertexSource),fragment:GLShader=null;
		try {
			fragment=compileShader(GL.FRAGMENT_SHADER,fragmentSource);
			state.program=linkProgram(vertex,fragment);
		} catch(error:Dynamic) {
			resources.deleteShader(vertex);if(fragment!=null)resources.deleteShader(fragment);throw error;
		}
		resources.deleteShader(vertex);resources.deleteShader(fragment);
		try initializeShaderLocations(state,gpu,instanced)
		catch(error:Dynamic){resources.deleteProgram(state.program);throw error;}
		variants[index]=state;shaderCompilationCount++;
		gxe.assets._internal.ResidencyCoordinator.recordShaderCompilation(resourceRuntime,(gx.utils.TimeTools.nowSeconds()-compileStart)*1000);
		return state;
	}

	private function initializeShaderLocations(state:Basic3DShader,gpu:Bool,instanced:Bool):Void {
		if(!gpu) state.positionLocation=GL.getAttribLocation(state.program,"a_positionClip");
		if(!gpu) state.texCoordLocation=GL.getAttribLocation(state.program,"a_texCoord");
		if(!gpu) state.colorLocation=GL.getAttribLocation(state.program,"a_color");
		if(!gpu) state.samplerLocation=GL.getUniformLocation(state.program,"u_texture");
		if(!gpu) state.texturedLocation=GL.getUniformLocation(state.program,"u_textured");
		if(!gpu) state.texturePmaLocation=GL.getUniformLocation(state.program,"u_texturePma");
		if(!gpu) state.uvTransformLocation=GL.getUniformLocation(state.program,"u_uvTransform");
		if(!gpu) state.uvBoundsLocation=GL.getUniformLocation(state.program,"u_uvBounds");
		if(!gpu) state.clampRegionLocation=GL.getUniformLocation(state.program,"u_clampRegion");
		if(gpu) state.gpuPositionLocation=GL.getAttribLocation(state.program,"a_position");
		if(gpu) state.gpuTexCoordLocation=GL.getAttribLocation(state.program,"a_texCoord");
		if(gpu) state.gpuColorLocation=GL.getAttribLocation(state.program,"a_color");
		if(gpu) state.gpuNormalLocation=GL.getAttribLocation(state.program,"a_normal");
		if(gpu) state.gpuSamplerLocation=GL.getUniformLocation(state.program,"u_texture");
		if(gpu) state.gpuTexturedLocation=GL.getUniformLocation(state.program,"u_textured");
		if(gpu) state.gpuTexturePmaLocation=GL.getUniformLocation(state.program,"u_texturePma");
		if(gpu) state.gpuUvTransformLocation=GL.getUniformLocation(state.program,"u_uvTransform");
		if(gpu) state.gpuUvBoundsLocation=GL.getUniformLocation(state.program,"u_uvBounds");
		if(gpu) state.gpuClampRegionLocation=GL.getUniformLocation(state.program,"u_clampRegion");
		if(gpu) state.gpuAlphaLocation=GL.getUniformLocation(state.program,"u_alpha");
		if(gpu) state.gpuProjectionScaleLocation=GL.getUniformLocation(state.program,"u_projectionScale");
		if(gpu) state.gpuDepthParamsLocation=GL.getUniformLocation(state.program,"u_depthParams");
		if(gpu) state.gpuLightingEnabledLocation=GL.getUniformLocation(state.program,"u_lightingEnabled");
		if(gpu) state.gpuReceivesLightLocation=GL.getUniformLocation(state.program,"u_receivesLight");
		if(gpu) state.gpuLightCeilingLocation=GL.getUniformLocation(state.program,"u_lightCeiling");
		if(gpu) state.gpuAmbientLightLocation=GL.getUniformLocation(state.program,"u_ambientLight");
		if(gpu) state.gpuDirectionalLightCountLocation=GL.getUniformLocation(state.program,"u_directionalLightCount");
		if(gpu) state.gpuModelRow0Location=GL.getUniformLocation(state.program,"u_modelRow0");
		if(gpu) state.gpuModelRow1Location=GL.getUniformLocation(state.program,"u_modelRow1");
		if(gpu) state.gpuModelRow2Location=GL.getUniformLocation(state.program,"u_modelRow2");
		if(gpu) state.gpuViewRow0Location=GL.getUniformLocation(state.program,"u_viewRow0");
		if(gpu) state.gpuViewRow1Location=GL.getUniformLocation(state.program,"u_viewRow1");
		if(gpu) state.gpuViewRow2Location=GL.getUniformLocation(state.program,"u_viewRow2");
		if(gpu) state.gpuNormalRow0Location=GL.getUniformLocation(state.program,"u_normalRow0");
		if(gpu) state.gpuNormalRow1Location=GL.getUniformLocation(state.program,"u_normalRow1");
		if(gpu) state.gpuNormalRow2Location=GL.getUniformLocation(state.program,"u_normalRow2");
		state.layerLocation=GL.getUniformLocation(state.program,"u_textureLayer");
		if(gpu)for(index in 0...GPU_MAX_DIRECTIONAL_LIGHTS) {
			state.gpuDirectionalLightDirectionLocations.push(GL.getUniformLocation(state.program,"u_directionalLightDirections["+index+"]"));
			state.gpuDirectionalLightColorLocations.push(GL.getUniformLocation(state.program,"u_directionalLightColors["+index+"]"));
		}
		if(instanced)for(name in ["a_modelRow0","a_modelRow1","a_modelRow2","a_normalRow0","a_normalRow1","a_normalRow2","a_uvTransform","a_uvBounds","a_instanceParams"])
			state.instanceLocations.push(GL.getAttribLocation(state.program,name));
	}

	private static function instanceVertexShader(source:String):String {
		for(index in 0...3) {
			source=StringTools.replace(source,"uniform vec4 u_modelRow"+index+";","attribute vec4 a_modelRow"+index+";");
			source=StringTools.replace(source,"u_modelRow"+index,"a_modelRow"+index);
			source=StringTools.replace(source,"uniform vec3 u_normalRow"+index+";","attribute vec4 a_normalRow"+index+";");
			source=StringTools.replace(source,"u_normalRow"+index,"a_normalRow"+index+".xyz");
		}
		source=StringTools.replace(source,"uniform float u_alpha;","attribute vec4 a_instanceParams;\nattribute vec4 a_uvTransform;\nattribute vec4 a_uvBounds;\nvarying vec4 v_instanceParams;\nvarying vec4 v_uvTransform;\nvarying vec4 v_uvBounds;");
		source=StringTools.replace(source,"u_alpha","a_instanceParams.x");
		return StringTools.replace(source,"void main() {","void main() {\nv_instanceParams=a_instanceParams;\nv_uvTransform=a_uvTransform;\nv_uvBounds=a_uvBounds;");
	}

	private static function instanceFragmentShader(source:String):String {
		source=StringTools.replace(source,"uniform float u_texturePma;","");
		source=StringTools.replace(source,"uniform vec4 u_uvTransform;","");
		source=StringTools.replace(source,"uniform vec4 u_uvBounds;","");
		source=StringTools.replace(source,"uniform float u_clampRegion;","varying vec4 v_instanceParams;\nvarying vec4 v_uvTransform;\nvarying vec4 v_uvBounds;");
		source=StringTools.replace(source,"u_texturePma","v_instanceParams.w");
		source=StringTools.replace(source,"u_uvTransform","v_uvTransform");
		source=StringTools.replace(source,"u_uvBounds","v_uvBounds");
		source=StringTools.replace(source,"u_clampRegion","v_instanceParams.z");
		return source;
	}

	/** Match the validated GL context's dialect; never request modern GLSL on legacy GL. */
	private static function arrayShaderSource(source:String,vertex:Bool):String {
		var version=Std.string(GL.getParameter(GL.VERSION)).toLowerCase();
		var es=version.indexOf("opengl es")>=0 || version.indexOf("webgl")>=0;
		var legacy=!es && !~/^(?:opengl )?[3-9]\./.match(version);
		if(!vertex) {
			source=StringTools.replace(source,"uniform sampler2D u_texture;",(es ? "uniform highp sampler2DArray" : "uniform sampler2DArray")+" u_texture;\nuniform float u_textureLayer;");
			source=StringTools.replace(source,"texture2D(u_texture, uv)",(legacy ? "texture2DArray" : "texture")+"(u_texture, vec3(uv, u_textureLayer))");
		}
		if(legacy)return "#extension GL_EXT_texture_array : require\n"+source;
		source=StringTools.replace(source,"attribute ","in ");
		source=StringTools.replace(source,"varying ",vertex ? "out " : "in ");
		if(!vertex)source=StringTools.replace(source,"gl_FragColor","fragColor");
		return (es ? "#version 300 es\nprecision mediump float;\n" : "#version 130\n")+(vertex ? "" : "out vec4 fragColor;\n")+source;
	}

	private function ensureGpuVertexHandle(vertexData:VertexData):Basic3DVertexBufferHandle
	{
		if (vertexData == null) return null;

		var handle = gpuVertexHandles.get(vertexData);
		var vertexFloatCount = vertexData.numVertices * vertexData.format.stride;
		var capacity=handle!=null && handle.capacity>=vertexFloatCount ? handle.capacity : expandCapacity(handle!=null ? handle.capacity : 0,vertexFloatCount);
		var retained=geometryResidency.reserve(vertexData,capacity*4.0);
		if(!retained){handle=null;capacity=vertexFloatCount;}
		try {
			if (handle == null)
			{
				handle = new Basic3DVertexBufferHandle();
				handle.buffer = resources.createBuffer();
				if(handle.buffer==null)throw new RenderError("Could not allocate 3D vertex buffer.");
				handle.transient=!retained;
				if(retained)gpuVertexHandles.set(vertexData, handle);
			}

			if (vertexFloatCount > handle.capacity)
			{
				GL.bindBuffer(GL.ARRAY_BUFFER, handle.buffer);
				#if (js && html5)
				var capacityVertices = new Float32Array(capacity);
				GL.bufferDataWEBGL(GL.ARRAY_BUFFER, capacityVertices, GL.STATIC_DRAW);
				#else
				GL.bufferData(GL.ARRAY_BUFFER, capacity * Float32Array.BYTES_PER_ELEMENT, cast null, GL.STATIC_DRAW);
				#end
				handle.capacity=capacity;
				handle.revision = -1;
			}

			if (handle.revision != vertexData._revision || handle.uploadedFloatCount != vertexFloatCount)
			{
				var uploadVertices = vertexFloatCount == vertexData.rawData.length ? vertexData.rawData : vertexData.rawData.subarray(0, vertexFloatCount);
				GL.bindBuffer(GL.ARRAY_BUFFER, handle.buffer);
				#if (js && html5)
				GL.bufferSubDataWEBGL(GL.ARRAY_BUFFER, 0, uploadVertices);
				#else
				GL.bufferSubData(GL.ARRAY_BUFFER, 0, vertexFloatCount * Float32Array.BYTES_PER_ELEMENT, uploadVertices);
				#end
				handle.revision = vertexData._revision;
				handle.uploadedFloatCount = vertexFloatCount;
				if (activeStats != null) activeStats.recordUpload(vertexFloatCount * Float32Array.BYTES_PER_ELEMENT);
			}
		} catch(error:Dynamic) {
			if(retained)geometryResidency.cancel(vertexData);else if(handle!=null && handle.buffer!=null)resources.deleteBuffer(handle.buffer);
			throw error;
		}

		return handle;
	}

	private function ensureGpuIndexHandle(indexData:IndexData):Basic3DIndexBufferHandle
	{
		if (indexData == null) return null;

		var handle = gpuIndexHandles.get(indexData);
		var capacity=handle!=null && handle.capacity>=indexData.numIndices ? handle.capacity : expandCapacity(handle!=null ? handle.capacity : 0,indexData.numIndices);
		var retained=geometryResidency.reserve(indexData,capacity*2.0);
		if(!retained){handle=null;capacity=indexData.numIndices;}
		try {
			if (handle == null)
			{
				handle = new Basic3DIndexBufferHandle();
				handle.buffer = resources.createBuffer();
				if(handle.buffer==null)throw new RenderError("Could not allocate 3D index buffer.");
				handle.transient=!retained;
				if(retained)gpuIndexHandles.set(indexData, handle);
			}

			if (indexData.numIndices > handle.capacity)
			{
				GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, handle.buffer);
				#if (js && html5)
				var capacityIndices = new UInt16Array(capacity);
				GL.bufferDataWEBGL(GL.ELEMENT_ARRAY_BUFFER, capacityIndices, GL.STATIC_DRAW);
				#else
				GL.bufferData(GL.ELEMENT_ARRAY_BUFFER, capacity * UInt16Array.BYTES_PER_ELEMENT, cast null, GL.STATIC_DRAW);
				#end
				handle.capacity=capacity;
				handle.revision = -1;
			}

			if (handle.revision != indexData._revision || handle.uploadedIndexCount != indexData.numIndices)
			{
				var uploadIndices = indexData.numIndices == indexData.rawData.length ? indexData.rawData : indexData.rawData.subarray(0, indexData.numIndices);
				GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, handle.buffer);
				#if (js && html5)
				GL.bufferSubDataWEBGL(GL.ELEMENT_ARRAY_BUFFER, 0, uploadIndices);
				#else
				GL.bufferSubData(GL.ELEMENT_ARRAY_BUFFER, 0, indexData.numIndices * UInt16Array.BYTES_PER_ELEMENT, uploadIndices);
				#end
				handle.revision = indexData._revision;
				handle.uploadedIndexCount = indexData.numIndices;
				if (activeStats != null) activeStats.recordUpload(indexData.numIndices * UInt16Array.BYTES_PER_ELEMENT);
			}
		} catch(error:Dynamic) {
			if(retained)geometryResidency.cancel(indexData);else if(handle!=null && handle.buffer!=null)resources.deleteBuffer(handle.buffer);
			throw error;
		}

		return handle;
	}

	private function ensureUploadCapacity(vertexFloatCount:Int, indexCount:Int):Void
	{
		if (uploadVertices == null || uploadVertices.length < vertexFloatCount)
		{
			uploadVertices = new Float32Array(expandCapacity(uploadVertices != null ? uploadVertices.length : 0, vertexFloatCount));
		}

		if (uploadIndices == null || uploadIndices.length < indexCount)
		{
			uploadIndices = new UInt16Array(expandCapacity(uploadIndices != null ? uploadIndices.length : 0, indexCount));
		}
	}

	private static inline function expandCapacity(current:Int, required:Int):Int
	{
		var capacity = current > 0 ? current : 1;
		while (capacity < required)
		{
			capacity <<= 1;
		}
		return capacity;
	}

	private static inline function compareFloats(left:Float, right:Float):Int
	{
		return left < right ? -1 : (left > right ? 1 : 0);
	}

	private function applySamplerState(handle:TextureHandle, texture:Texture, samplerState:SamplerState):Void
	{
		if (handle == null || texture == null) return;
		var activeState = samplerState != null ? samplerState : new SamplerState();
		var textureData = texture.data;
		var canRepeat = activeState.repeat && textureData != null && isPowerOfTwo(textureData.width) && isPowerOfTwo(textureData.height);
		var hasMipMaps = textureData != null && textureData.usesMipMapping();
		var minFilter = GL.LINEAR;
		var magFilter = GL.LINEAR;
		switch (activeState.smoothingMode)
		{
			case SamplerState.MODE_NONE:
				minFilter = GL.NEAREST;
				magFilter = GL.NEAREST;
			case SamplerState.MODE_TRILINEAR:
				minFilter = hasMipMaps ? GL.LINEAR_MIPMAP_LINEAR : GL.LINEAR;
				magFilter = GL.LINEAR;
			default:
				minFilter = hasMipMaps ? GL.LINEAR_MIPMAP_NEAREST : GL.LINEAR;
				magFilter = GL.LINEAR;
		}

		var samplerBits = buildSamplerBits(activeState.smoothingMode, hasMipMaps, canRepeat);
		if (handle.lastSamplerBits == samplerBits) return;

		GL.texParameteri(handle.glTarget, GL.TEXTURE_MIN_FILTER, minFilter);
		GL.texParameteri(handle.glTarget, GL.TEXTURE_MAG_FILTER, magFilter);
		GL.texParameteri(handle.glTarget, GL.TEXTURE_WRAP_S, canRepeat ? GL.REPEAT : GL.CLAMP_TO_EDGE);
		GL.texParameteri(handle.glTarget, GL.TEXTURE_WRAP_T, canRepeat ? GL.REPEAT : GL.CLAMP_TO_EDGE);
		handle.lastSamplerBits = samplerBits;
	}
	private inline function applyTextureBinding(binding:TextureBinding,state:Basic3DShader):Void {
		// Identity state belongs to each program, not to the currently selected variant.
		if(binding.arrayLayer>=0)GL.uniform1f(state.layerLocation,binding.arrayLayer);
		var identity=!binding.clampRegion;
		if(identity && state.identityBinding)return;
		var gpu=state==gpuShader;
		GL.uniform4f(gpu ? state.gpuUvTransformLocation : state.uvTransformLocation,binding.offsetU,binding.offsetV,binding.scaleU,binding.scaleV);
		GL.uniform4f(gpu ? state.gpuUvBoundsLocation : state.uvBoundsLocation,binding.minU,binding.minV,binding.maxU,binding.maxV);
		GL.uniform1f(gpu ? state.gpuClampRegionLocation : state.clampRegionLocation,binding.clampRegion ? 1 : 0);
		state.identityBinding=identity;
	}

	private static inline function buildSamplerBits(smoothingMode:Int, hasMipMaps:Bool, canRepeat:Bool):Int
	{
		return (canRepeat ? 1 : 0)
			| (hasMipMaps ? (1 << 1) : 0)
			| (smoothingMode << 2);
	}

	private static inline function isPowerOfTwo(value:Int):Bool
	{
		return value > 0 && (value & (value - 1)) == 0;
	}

	private function compileShader(shaderType:Int, source:String):GLShader
	{
		var shader = resources.createShader(shaderType);
		if(shader==null)throw new RenderError("Could not allocate a View3D shader.");
		try {
			GL.shaderSource(shader, source);
			GL.compileShader(shader);
			var compiled:Dynamic = GL.getShaderParameter(shader, GL.COMPILE_STATUS);
			if (compiled == null || compiled == false || compiled == 0)
				throw new RenderError("View3D shader compilation failed: " + GL.getShaderInfoLog(shader));
		} catch(error:Dynamic) {resources.deleteShader(shader);throw error;}
		return shader;
	}

	private function linkProgram(vertexShader:GLShader, fragmentShader:GLShader):GLProgram
	{
		var linkedProgram = resources.createProgram();
		if(linkedProgram==null)throw new RenderError("Could not allocate a View3D program.");
		try {
			GL.attachShader(linkedProgram, vertexShader);
			GL.attachShader(linkedProgram, fragmentShader);
			GL.linkProgram(linkedProgram);
			var linked:Dynamic = GL.getProgramParameter(linkedProgram, GL.LINK_STATUS);
			if (linked == null || linked == false || linked == 0)
				throw new RenderError("View3D program link failed: " + GL.getProgramInfoLog(linkedProgram));
		} catch(error:Dynamic) {resources.deleteProgram(linkedProgram);throw error;}
		return linkedProgram;
	}

	private static function uploadBuffer(target:Int, data:Dynamic, usage:Int):Void
	{
		#if (js && html5)
		GL.bufferDataWEBGL(target, data, usage);
		#else
		GL.bufferData(target, data != null ? data.byteLength : 0, data != null ? DataPointer.fromArrayBufferView(data) : cast 0, usage);
		#end
	}

	private static inline var VERTEX_SHADER_SOURCE:String = "
attribute vec4 a_positionClip;
attribute vec2 a_texCoord;
attribute vec4 a_color;
varying vec2 v_texCoord;
varying vec4 v_color;
void main() {
	gl_Position = a_positionClip;
	v_texCoord = a_texCoord;
	v_color = a_color;
}";

	private static inline var GPU_VERTEX_SHADER_SOURCE:String = "
attribute vec3 a_position;
attribute vec2 a_texCoord;
attribute vec4 a_color;
attribute vec3 a_normal;
varying vec2 v_texCoord;
varying vec4 v_color;
uniform vec4 u_modelRow0;
uniform vec4 u_modelRow1;
uniform vec4 u_modelRow2;
uniform vec4 u_viewRow0;
uniform vec4 u_viewRow1;
uniform vec4 u_viewRow2;
uniform vec3 u_normalRow0;
uniform vec3 u_normalRow1;
uniform vec3 u_normalRow2;
uniform vec2 u_projectionScale;
uniform vec2 u_depthParams;
uniform float u_alpha;
uniform float u_lightingEnabled;
uniform float u_receivesLight;
uniform float u_lightCeiling;
uniform vec3 u_ambientLight;
uniform int u_directionalLightCount;
uniform vec3 u_directionalLightDirections[4];
uniform vec3 u_directionalLightColors[4];
void main() {
	vec4 localPosition = vec4(a_position, 1.0);
	vec4 worldPosition = vec4(
		dot(u_modelRow0, localPosition),
		dot(u_modelRow1, localPosition),
		dot(u_modelRow2, localPosition),
		1.0
	);
	vec3 viewPosition = vec3(
		dot(u_viewRow0, worldPosition),
		dot(u_viewRow1, worldPosition),
		dot(u_viewRow2, worldPosition)
	);
	gl_Position = vec4(
		viewPosition.x * u_projectionScale.x,
		// Y is negated so view +Y maps DOWN the screen, matching graphaxe 2D Y-down
		// screen origin (mirror of the CPU path); hence 3D world up is -Y. See
		// graphaxe-engine/COORDINATES.md.
		-viewPosition.y * u_projectionScale.y,
		u_depthParams.x * viewPosition.z - u_depthParams.y,
		viewPosition.z
	);
	// What a mesh is lit by here has to stay what LightingParameters.apply() comes to
	vec3 lighting = vec3(1.0, 1.0, 1.0);
	if (u_lightingEnabled > 0.5 && u_receivesLight > 0.5) {
		vec3 worldNormal = vec3(
			dot(u_normalRow0, a_normal),
			dot(u_normalRow1, a_normal),
			dot(u_normalRow2, a_normal)
		);
		// A model without normals has none to divide by its length, and faces no light
		float normalLength = length(worldNormal);
		worldNormal = normalLength > 0.000001 ? worldNormal / normalLength : vec3(0.0, 0.0, 0.0);
		lighting = u_ambientLight;
		for (int lightIndex = 0; lightIndex < 4; ++lightIndex) {
			if (lightIndex >= u_directionalLightCount) break;
			float diffuse = max(dot(worldNormal, u_directionalLightDirections[lightIndex]), 0.0);
			lighting += u_directionalLightColors[lightIndex] * diffuse;
		}
		if (u_lightCeiling > 0.0) {
			lighting = min(lighting, vec3(u_lightCeiling));
		}
	}
	float vertexAlpha = a_color.a * u_alpha;
	v_texCoord = a_texCoord;
	v_color = vec4(a_color.rgb * lighting * vertexAlpha, vertexAlpha);
}";

	private static inline var FRAGMENT_SHADER_SOURCE:String = "
#ifdef GL_ES
precision mediump float;
#endif
varying vec2 v_texCoord;
varying vec4 v_color;
uniform sampler2D u_texture;
uniform float u_textured;
uniform float u_texturePma;
uniform vec4 u_uvTransform;
uniform vec4 u_uvBounds;
uniform float u_clampRegion;
void main() {
	vec4 outputColor = v_color;
	if (u_textured > 0.5) {
		vec2 uv = u_uvTransform.xy + v_texCoord * u_uvTransform.zw;
		if (u_clampRegion > 0.5) uv = clamp(uv, u_uvBounds.xy, u_uvBounds.zw);
		vec4 texColor = texture2D(u_texture, uv);
		texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_texturePma);
		outputColor = texColor * v_color;
	}
	gl_FragColor = outputColor;
}";
}

private class Basic3DVertexBufferHandle
{
	public var transient:Bool=false;
	public var buffer:GLBuffer;
	public var capacity:Int = 0;
	public var revision:Int = -1;
	public var uploadedFloatCount:Int = 0;

	public function new() {}
}

private class Basic3DIndexBufferHandle
{
	public var transient:Bool=false;
	public var buffer:GLBuffer;
	public var capacity:Int = 0;
	public var revision:Int = -1;
	public var uploadedIndexCount:Int = 0;

	public function new() {}
}

private class View3DRenderItem
{
	public var binding:TextureBinding;
	public var bindingRevision:Int=-1;
	public var billboardMode(default, null):BillboardMode;
	public var mesh(default, null):Mesh3D;
	public var sortDepth:Float = 0.0;
	public var world(default, null):Affine3D;
	public var worldAlpha(default, null):Float;

	public function new(mesh:Mesh3D, world:Affine3D, worldAlpha:Float, billboardMode:BillboardMode)
	{
		this.mesh = mesh;
		this.world = world;
		this.worldAlpha = worldAlpha;
		this.billboardMode = billboardMode;
	}
}

private class DirectionalLightRenderState
{
	public var blue(default, null):Float;
	public var direction(default, null):Vector3D;
	public var green(default, null):Float;
	public var intensity(default, null):Float;
	public var red(default, null):Float;

	public function new(light:DirectionalLight, world:Affine3D, worldAlpha:Float)
	{
		// DirectionalLight shines along local -Z, but Lambert lighting needs the
		// vector from the shaded surface back toward the light source.
		direction = world.getBasisZNormalized();
		intensity = light.intensity * worldAlpha;
		red = ((light.color >> 16) & 0xFF) / 255.0;
		green = ((light.color >> 8) & 0xFF) / 255.0;
		blue = (light.color & 0xFF) / 255.0;
	}
}

private class PointLightRenderState
{
	public var blue(default, null):Float;
	public var falloff(default, null):Float;
	public var green(default, null):Float;
	public var intensity(default, null):Float;
	public var position(default, null):Vector3D;
	public var range(default, null):Float;
	public var red(default, null):Float;

	public function new(light:PointLight, world:Affine3D, worldAlpha:Float)
	{
		position = new Vector3D(world.m03, world.m13, world.m23);
		range = light.range;
		falloff = light.falloff;
		intensity = light.intensity * worldAlpha;
		red = ((light.color >> 16) & 0xFF) / 255.0;
		green = ((light.color >> 8) & 0xFF) / 255.0;
		blue = (light.color & 0xFF) / 255.0;
	}
}

private class SpotLightRenderState
{
	public var blue(default, null):Float;
	public var falloff(default, null):Float;
	public var forward(default, null):Vector3D;
	public var green(default, null):Float;
	public var innerCos(default, null):Float;
	public var intensity(default, null):Float;
	public var outerCos(default, null):Float;
	public var position(default, null):Vector3D;
	public var range(default, null):Float;
	public var red(default, null):Float;

	public function new(light:SpotLight, world:Affine3D, worldAlpha:Float)
	{
		position = new Vector3D(world.m03, world.m13, world.m23);
		var sourceDirection = world.getBasisZNormalized();
		forward = new Vector3D(-sourceDirection.x, -sourceDirection.y, -sourceDirection.z);
		range = light.range;
		falloff = light.falloff;
		intensity = light.intensity * worldAlpha;
		innerCos = Math.cos(light.innerAngle);
		outerCos = Math.cos(light.outerAngle);
		red = ((light.color >> 16) & 0xFF) / 255.0;
		green = ((light.color >> 8) & 0xFF) / 255.0;
		blue = (light.color & 0xFF) / 255.0;
	}
}

private class LitColor
{
	public var blue(default, null):Float;
	public var green(default, null):Float;
	public var red(default, null):Float;

	public function new(red:Float, green:Float, blue:Float)
	{
		this.red = red;
		this.green = green;
		this.blue = blue;
	}
}

private class LightingParameters
{
	public var ambientBlue:Float = 0.0;
	public var ambientGreen:Float = 0.0;
	public var ambientRed:Float = 0.0;
	public var directionalLights:Array<DirectionalLightRenderState> = [];
	public var enabled:Bool = false;
	public var pointLights:Array<PointLightRenderState> = [];
	public var spotLights:Array<SpotLightRenderState> = [];

	public function new() {}

	public function configure(stage:gxe.display3d.Stage3D, directionalLights:Array<DirectionalLightRenderState>, pointLights:Array<PointLightRenderState>,
			spotLights:Array<SpotLightRenderState>):Void
	{
		this.directionalLights = directionalLights != null ? directionalLights : [];
		this.pointLights = pointLights != null ? pointLights : [];
		this.spotLights = spotLights != null ? spotLights : [];
		var ambientColor = stage != null ? stage.ambientLightColor : 0xFFFFFF;
		var ambientIntensity = stage != null ? stage.ambientLightIntensity : 0.0;
		ambientRed = ((ambientColor >> 16) & 0xFF) / 255.0 * ambientIntensity;
		ambientGreen = ((ambientColor >> 8) & 0xFF) / 255.0 * ambientIntensity;
		ambientBlue = (ambientColor & 0xFF) / 255.0 * ambientIntensity;
		enabled = ambientIntensity > 0.0001
			|| (this.directionalLights != null && this.directionalLights.length > 0)
			|| (this.pointLights != null && this.pointLights.length > 0)
			|| (this.spotLights != null && this.spotLights.length > 0);
	}

	/**
	 * What the colour of a vertex is multiplied by. It can be more than 1, unless a `ceiling` above 0 caps it. The shader of
	 * the GPU path does the same for the lights that it knows.
	 */
	public function apply(worldX:Float, worldY:Float, worldZ:Float, normalX:Float, normalY:Float, normalZ:Float, ceiling:Float):LitColor
	{
		var red = ambientRed;
		var green = ambientGreen;
		var blue = ambientBlue;

		if (directionalLights != null)
		{
			for (light in directionalLights)
			{
				if (light == null || light.intensity <= 0.0) continue;
				var diffuse = normalX * light.direction.x + normalY * light.direction.y + normalZ * light.direction.z;
				if (diffuse <= 0.0) continue;
				var contribution = diffuse * light.intensity;
				red += light.red * contribution;
				green += light.green * contribution;
				blue += light.blue * contribution;
			}
		}

		if (pointLights != null)
		{
			for (light in pointLights)
			{
				if (light == null || light.intensity <= 0.0) continue;
				accumulatePointLight(light, worldX, worldY, worldZ, normalX, normalY, normalZ, function(r, g, b)
				{
					red += r;
					green += g;
					blue += b;
				});
			}
		}

		if (spotLights != null)
		{
			for (light in spotLights)
			{
				if (light == null || light.intensity <= 0.0) continue;
				accumulateSpotLight(light, worldX, worldY, worldZ, normalX, normalY, normalZ, function(r, g, b)
				{
					red += r;
					green += g;
					blue += b;
				});
			}
		}

		return new LitColor(cap(red, ceiling), cap(green, ceiling), cap(blue, ceiling));
	}

	private function accumulatePointLight(light:PointLightRenderState, worldX:Float, worldY:Float, worldZ:Float, normalX:Float, normalY:Float, normalZ:Float,
			accumulate:Float->Float->Float->Void):Void
	{
		var toLightX = light.position.x - worldX;
		var toLightY = light.position.y - worldY;
		var toLightZ = light.position.z - worldZ;
		var distanceSquared = toLightX * toLightX + toLightY * toLightY + toLightZ * toLightZ;
		var distance = Math.sqrt(distanceSquared);
		if (distance <= 0.000001) return;
		if (light.range > 0.0 && distance >= light.range) return;

		var inverseDistance = 1.0 / distance;
		var lightDirX = toLightX * inverseDistance;
		var lightDirY = toLightY * inverseDistance;
		var lightDirZ = toLightZ * inverseDistance;
		var diffuse = normalX * lightDirX + normalY * lightDirY + normalZ * lightDirZ;
		if (diffuse <= 0.0) return;

		var attenuation = resolveRangeAttenuation(distance, light.range, light.falloff);
		if (attenuation <= 0.0) return;

		var contribution = diffuse * light.intensity * attenuation;
		accumulate(light.red * contribution, light.green * contribution, light.blue * contribution);
	}

	private function accumulateSpotLight(light:SpotLightRenderState, worldX:Float, worldY:Float, worldZ:Float, normalX:Float, normalY:Float, normalZ:Float,
			accumulate:Float->Float->Float->Void):Void
	{
		var toLightX = light.position.x - worldX;
		var toLightY = light.position.y - worldY;
		var toLightZ = light.position.z - worldZ;
		var distanceSquared = toLightX * toLightX + toLightY * toLightY + toLightZ * toLightZ;
		var distance = Math.sqrt(distanceSquared);
		if (distance <= 0.000001) return;
		if (light.range > 0.0 && distance >= light.range) return;

		var inverseDistance = 1.0 / distance;
		var surfaceToLightX = toLightX * inverseDistance;
		var surfaceToLightY = toLightY * inverseDistance;
		var surfaceToLightZ = toLightZ * inverseDistance;
		var diffuse = normalX * surfaceToLightX + normalY * surfaceToLightY + normalZ * surfaceToLightZ;
		if (diffuse <= 0.0) return;

		var lightToSurfaceX = -surfaceToLightX;
		var lightToSurfaceY = -surfaceToLightY;
		var lightToSurfaceZ = -surfaceToLightZ;
		var coneCos = light.forward.x * lightToSurfaceX + light.forward.y * lightToSurfaceY + light.forward.z * lightToSurfaceZ;
		if (coneCos <= light.outerCos) return;

		var coneAttenuation = 1.0;
		if (coneCos < light.innerCos)
		{
			var denominator = light.innerCos - light.outerCos;
			coneAttenuation = denominator > 0.000001 ? (coneCos - light.outerCos) / denominator : 0.0;
		}

		var attenuation = coneAttenuation * resolveRangeAttenuation(distance, light.range, light.falloff);
		if (attenuation <= 0.0) return;

		var contribution = diffuse * light.intensity * attenuation;
		accumulate(light.red * contribution, light.green * contribution, light.blue * contribution);
	}

	private static inline function resolveRangeAttenuation(distance:Float, range:Float, falloff:Float):Float
	{
		if (range <= 0.0) return 1.0;
		var remaining = 1.0 - (distance / range);
		if (remaining <= 0.0) return 0.0;
		if (falloff <= 0.0) return 1.0;
		if (falloff == 1.0) return remaining;
		return Math.pow(remaining, falloff);
	}

	private static inline function cap(value:Float, ceiling:Float):Float
	{
		return ceiling > 0.0 && value > ceiling ? ceiling : value;
	}
}

/**
 * Perspective projection scale/depth terms derived from a `Camera3D`.
 *
 * Note: `scaleX`/`scaleY` are positive (standard perspective). The Y *flip* that gives
 * graphaxe its Y-DOWN 3D convention is applied where these are consumed - the clip-space
 * Y is written as `-cameraY * scaleY` (CPU path) / `-viewPosition.y * u_projectionScale.y`
 * (GPU path) - so 3D matches the 2D engine's top-left, Y-down screen origin. World "up"
 * is therefore `-Y`. See `graphaxe-engine/COORDINATES.md` and `gxe.utils.Camera3DUtil`.
 */
private class ProjectionParameters
{
	public var depthOffset:Float = 0.0;
	public var depthScale:Float = 1.0;
	public var farClip:Float = 2000.0;
	public var nearClip:Float = 0.1;
	public var scaleX:Float = 1.0;
	public var scaleY:Float = 1.0;
	public var valid:Bool = false;

	public function new() {}

	public function configure(viewWidth:Float, viewHeight:Float, camera:gxe.camera.Camera3D):Void
	{
		nearClip = camera != null && camera.near > 0.0 ? camera.near : 0.1;
		farClip = camera != null && camera.far > nearClip ? camera.far : nearClip + 2000.0;

		if (viewWidth <= 0.0 || viewHeight <= 0.0)
		{
			valid = false;
			return;
		}

		var aspect = viewWidth / viewHeight;
		if (aspect <= 0.0)
		{
			valid = false;
			return;
		}

		var fieldOfView = camera != null && camera.fieldOfView > 0.0 ? camera.fieldOfView : 60.0;
		var tanHalf = Math.tan(fieldOfView * Math.PI / 360.0);
		if (tanHalf <= 0.0)
		{
			valid = false;
			return;
		}

		scaleY = 1.0 / tanHalf;
		scaleX = scaleY / aspect;
		depthScale = (farClip + nearClip) / (farClip - nearClip);
		depthOffset = (2.0 * farClip * nearClip) / (farClip - nearClip);
		valid = true;
	}
}

private class Affine3D
{
	public var m00:Float = 1.0;
	public var m01:Float = 0.0;
	public var m02:Float = 0.0;
	public var m03:Float = 0.0;
	public var m10:Float = 0.0;
	public var m11:Float = 1.0;
	public var m12:Float = 0.0;
	public var m13:Float = 0.0;
	public var m20:Float = 0.0;
	public var m21:Float = 0.0;
	public var m22:Float = 1.0;
	public var m23:Float = 0.0;

	public function new() {}

	public function identity():Affine3D
	{
		m00 = 1.0; m01 = 0.0; m02 = 0.0; m03 = 0.0;
		m10 = 0.0; m11 = 1.0; m12 = 0.0; m13 = 0.0;
		m20 = 0.0; m21 = 0.0; m22 = 1.0; m23 = 0.0;
		return this;
	}

	public function setTo(m00:Float, m01:Float, m02:Float, m03:Float, m10:Float, m11:Float, m12:Float, m13:Float, m20:Float, m21:Float, m22:Float,
			m23:Float):Affine3D
	{
		this.m00 = m00; this.m01 = m01; this.m02 = m02; this.m03 = m03;
		this.m10 = m10; this.m11 = m11; this.m12 = m12; this.m13 = m13;
		this.m20 = m20; this.m21 = m21; this.m22 = m22; this.m23 = m23;
		return this;
	}

	public inline function transformX(x:Float, y:Float, z:Float):Float
	{
		return m00 * x + m01 * y + m02 * z + m03;
	}

	public inline function transformY(x:Float, y:Float, z:Float):Float
	{
		return m10 * x + m11 * y + m12 * z + m13;
	}

	public inline function transformZ(x:Float, y:Float, z:Float):Float
	{
		return m20 * x + m21 * y + m22 * z + m23;
	}

	public inline function transformDirection(x:Float, y:Float, z:Float):Vector3D
	{
		return normalize(
			m00 * x + m01 * y + m02 * z,
			m10 * x + m11 * y + m12 * z,
			m20 * x + m21 * y + m22 * z
		);
	}

	public inline function getScaleX():Float
	{
		return Math.sqrt(m00 * m00 + m10 * m10 + m20 * m20);
	}

	public inline function getScaleY():Float
	{
		return Math.sqrt(m01 * m01 + m11 * m11 + m21 * m21);
	}

	public inline function getScaleZ():Float
	{
		return Math.sqrt(m02 * m02 + m12 * m12 + m22 * m22);
	}

	public function getBasisXNormalized():Vector3D
	{
		return normalize(m00, m10, m20);
	}

	public function getBasisYNormalized():Vector3D
	{
		return normalize(m01, m11, m21);
	}

	public function getBasisZNormalized():Vector3D
	{
		return normalize(m02, m12, m22);
	}

	public static function compose(position:Vector3D, rotation:Vector3D, scale:Vector3D, out:Affine3D):Affine3D
	{
		if (out == null) out = new Affine3D();

		var rotationX = rotation != null ? rotation.x : 0.0;
		var rotationY = rotation != null ? rotation.y : 0.0;
		var rotationZ = rotation != null ? rotation.z : 0.0;
		var scaleX = scale != null ? scale.x : 1.0;
		var scaleY = scale != null ? scale.y : 1.0;
		var scaleZ = scale != null ? scale.z : 1.0;
		var sinX = Math.sin(rotationX);
		var cosX = Math.cos(rotationX);
		var sinY = Math.sin(rotationY);
		var cosY = Math.cos(rotationY);
		var sinZ = Math.sin(rotationZ);
		var cosZ = Math.cos(rotationZ);

		var local00 = scaleX * cosY * cosZ;
		var local10 = scaleX * cosY * sinZ;
		var local20 = -scaleX * sinY;

		var local01 = scaleY * (cosZ * sinX * sinY - sinZ * cosX);
		var local11 = scaleY * (sinZ * sinX * sinY + cosZ * cosX);
		var local21 = scaleY * (sinX * cosY);

		var local02 = scaleZ * (cosZ * cosX * sinY + sinZ * sinX);
		var local12 = scaleZ * (sinZ * cosX * sinY - cosZ * sinX);
		var local22 = scaleZ * (cosX * cosY);

		return out.setTo(
			local00, local01, local02, position != null ? position.x : 0.0,
			local10, local11, local12, position != null ? position.y : 0.0,
			local20, local21, local22, position != null ? position.z : 0.0
		);
	}

	public static function append(parent:Affine3D, local:Affine3D, out:Affine3D):Affine3D
	{
		if (out == null) out = new Affine3D();
		return out.setTo(
			parent.m00 * local.m00 + parent.m01 * local.m10 + parent.m02 * local.m20,
			parent.m00 * local.m01 + parent.m01 * local.m11 + parent.m02 * local.m21,
			parent.m00 * local.m02 + parent.m01 * local.m12 + parent.m02 * local.m22,
			parent.m00 * local.m03 + parent.m01 * local.m13 + parent.m02 * local.m23 + parent.m03,
			parent.m10 * local.m00 + parent.m11 * local.m10 + parent.m12 * local.m20,
			parent.m10 * local.m01 + parent.m11 * local.m11 + parent.m12 * local.m21,
			parent.m10 * local.m02 + parent.m11 * local.m12 + parent.m12 * local.m22,
			parent.m10 * local.m03 + parent.m11 * local.m13 + parent.m12 * local.m23 + parent.m13,
			parent.m20 * local.m00 + parent.m21 * local.m10 + parent.m22 * local.m20,
			parent.m20 * local.m01 + parent.m21 * local.m11 + parent.m22 * local.m21,
			parent.m20 * local.m02 + parent.m21 * local.m12 + parent.m22 * local.m22,
			parent.m20 * local.m03 + parent.m21 * local.m13 + parent.m22 * local.m23 + parent.m23
		);
	}

	public static function invert(source:Affine3D, out:Affine3D):Bool
	{
		if (out == null) out = new Affine3D();

		var a = source.m00;
		var b = source.m01;
		var c = source.m02;
		var d = source.m10;
		var e = source.m11;
		var f = source.m12;
		var g = source.m20;
		var h = source.m21;
		var i = source.m22;

		var cofactor00 = e * i - f * h;
		var cofactor01 = c * h - b * i;
		var cofactor02 = b * f - c * e;
		var cofactor10 = f * g - d * i;
		var cofactor11 = a * i - c * g;
		var cofactor12 = c * d - a * f;
		var cofactor20 = d * h - e * g;
		var cofactor21 = b * g - a * h;
		var cofactor22 = a * e - b * d;
		var determinant = a * cofactor00 + b * cofactor10 + c * cofactor20;

		if (Math.abs(determinant) <= 0.0000001)
		{
			out.identity();
			return false;
		}

		var inverseDet = 1.0 / determinant;
		var r00 = cofactor00 * inverseDet;
		var r01 = cofactor01 * inverseDet;
		var r02 = cofactor02 * inverseDet;
		var r10 = cofactor10 * inverseDet;
		var r11 = cofactor11 * inverseDet;
		var r12 = cofactor12 * inverseDet;
		var r20 = cofactor20 * inverseDet;
		var r21 = cofactor21 * inverseDet;
		var r22 = cofactor22 * inverseDet;
		var t0 = source.m03;
		var t1 = source.m13;
		var t2 = source.m23;

		out.setTo(
			r00, r01, r02, -(r00 * t0 + r01 * t1 + r02 * t2),
			r10, r11, r12, -(r10 * t0 + r11 * t1 + r12 * t2),
			r20, r21, r22, -(r20 * t0 + r21 * t1 + r22 * t2)
		);
		return true;
	}

	private static inline function normalize(x:Float, y:Float, z:Float):Vector3D
	{
		var length = Math.sqrt(x * x + y * y + z * z);
		if (length <= 0.000001) return new Vector3D();
		return new Vector3D(x / length, y / length, z / length);
	}
}
/** Program-local locations and state. No per-draw reflection or uniform lookup. */
private class Basic3DShader {
	public function new() {}
	public var identityBinding:Bool=false;
	public var instanceLocations:Array<Int>=[];
	public var layerLocation:GLUniformLocation;
	public var positionLocation:Int=-1;
	public var texCoordLocation:Int=-1;
	public var colorLocation:Int=-1;
	public var samplerLocation:GLUniformLocation;
	public var texturedLocation:GLUniformLocation;
	public var texturePmaLocation:GLUniformLocation;
	public var uvTransformLocation:GLUniformLocation;
	public var uvBoundsLocation:GLUniformLocation;
	public var clampRegionLocation:GLUniformLocation;
	public var program:GLProgram;
	public var gpuPositionLocation:Int=-1;
	public var gpuTexCoordLocation:Int=-1;
	public var gpuColorLocation:Int=-1;
	public var gpuNormalLocation:Int=-1;
	public var gpuSamplerLocation:GLUniformLocation;
	public var gpuTexturedLocation:GLUniformLocation;
	public var gpuTexturePmaLocation:GLUniformLocation;
	public var gpuUvTransformLocation:GLUniformLocation;
	public var gpuUvBoundsLocation:GLUniformLocation;
	public var gpuClampRegionLocation:GLUniformLocation;
	public var gpuAlphaLocation:GLUniformLocation;
	public var gpuProjectionScaleLocation:GLUniformLocation;
	public var gpuDepthParamsLocation:GLUniformLocation;
	public var gpuLightingEnabledLocation:GLUniformLocation;
	public var gpuReceivesLightLocation:GLUniformLocation;
	public var gpuLightCeilingLocation:GLUniformLocation;
	public var gpuAmbientLightLocation:GLUniformLocation;
	public var gpuDirectionalLightCountLocation:GLUniformLocation;
	public var gpuModelRow0Location:GLUniformLocation;
	public var gpuModelRow1Location:GLUniformLocation;
	public var gpuModelRow2Location:GLUniformLocation;
	public var gpuViewRow0Location:GLUniformLocation;
	public var gpuViewRow1Location:GLUniformLocation;
	public var gpuViewRow2Location:GLUniformLocation;
	public var gpuNormalRow0Location:GLUniformLocation;
	public var gpuNormalRow1Location:GLUniformLocation;
	public var gpuNormalRow2Location:GLUniformLocation;
	public var gpuDirectionalLightDirectionLocations:Array<GLUniformLocation>=[];
	public var gpuDirectionalLightColorLocations:Array<GLUniformLocation>=[];
}
