package gxe.assets._internal;

/** Engine-only maintenance task. Observation must not prepare GPU resources. */
@:dox(hide)
interface IShaderWarmupTask {
	function canWarmShaders(runtime:gx.runtime.GraphaxeRuntime):Bool;
	function hasColdShaders(runtime:gx.runtime.GraphaxeRuntime):Bool;
	/** Compile at most one variant. Called only outside the render scope. */
	function warmShader(runtime:gx.runtime.GraphaxeRuntime):Void;
}
