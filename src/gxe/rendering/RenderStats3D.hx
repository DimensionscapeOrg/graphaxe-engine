package gxe.rendering;

import haxe.ds.ObjectMap;
import gx.runtime.GraphaxeRuntime;

/** Lightweight, opt-in counters for actual Basic3DRenderer work in one main-stage frame. */
class RenderStats3D {
	private static var collectors = new ObjectMap<GraphaxeRuntime, RenderStats3D>();
	private var users:Int = 0;
	public var frame(default, null):Int = -1;
	public var draws(default, null):Int = 0;
	public var meshes(default, null):Int = 0;
	public var triangles(default, null):Int = 0;
	public var uploadBytes(default, null):Float = 0;
	public var cpuUs(default, null):Float = 0;
	public function new() {}

	@:allow(gxe.rendering.StatsProvider3D)
	private static function acquire(runtime:GraphaxeRuntime):RenderStats3D {
		var result = collectors.get(runtime);
		if (result == null) { result = new RenderStats3D(); collectors.set(runtime, result); }
		result.users++;
		return result;
	}
	@:allow(gxe.rendering.StatsProvider3D)
	private static function release(runtime:GraphaxeRuntime):Void {
		var result = collectors.get(runtime);
		if (result != null && --result.users == 0) collectors.remove(runtime);
	}
	/** Borrow a collector only for normal frame rendering; explicit captures are excluded. */
	public static inline function forRuntime(runtime:GraphaxeRuntime):RenderStats3D {
		return runtime != null && runtime.__isRenderFrameActive() ? collectors.get(runtime) : null;
	}
	/** Lazy reset lets multiple renderers/views contribute once to the same frame. */
	public function beginFrame(index:Int):Void {
		if (frame == index) return;
		frame = index; draws = meshes = triangles = 0; uploadBytes = cpuUs = 0;
	}
	public inline function recordDraw(indexCount:Int,instances:Int=1):Void {
		draws++; meshes+=instances; triangles += Std.int(indexCount / 3)*instances;
	}
	public inline function recordUpload(bytes:Float):Void uploadBytes += bytes;
	public inline function recordCpu(microseconds:Float):Void cpuUs += microseconds;
}
