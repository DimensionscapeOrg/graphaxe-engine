package gxe.rendering;

/** Exact Basic3D transport, independent of native program handles. */
class ModelShaderVariant {
	public final gpu:Bool;
	public final array:Bool;
	public final instanced:Bool;
	public final key:Int;
	public function new(gpu:Bool,array:Bool,instanced:Bool=false) {
		if(instanced && !gpu)throw new gx.errors.ArgumentError("CPU model shaders cannot be instanced.");
		this.gpu=gpu;this.array=array;this.instanced=instanced;
		key=(gpu ? 2 : 0)+(array ? 1 : 0)+(instanced ? 4 : 0);
	}
}
