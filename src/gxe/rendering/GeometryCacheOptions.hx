package gxe.rendering;

/** Per-renderer limits for retained source geometry, not total GPU memory. */
class GeometryCacheOptions {
	public var maxBytes:Int=67108864;
	/** Vertex and index buffers count separately. Zero disables retention. */
	public var maxBuffers:Int=1024;
	public var idleSeconds:Float=15;
	/** Shared admission-eviction scan allowance for one scene submission; also bounds maintenance. */
	public var maxScans:Int=64;
	public function new(){}
	public function validate():Void {
		if(maxBytes<0 || maxBuffers<0 || maxBuffers>65536 || maxScans<1 || maxScans>65536
			|| !Math.isFinite(idleSeconds) || idleSeconds<=0)
			throw new gx.errors.ArgumentError("Invalid 3D geometry cache limits.");
	}
}
