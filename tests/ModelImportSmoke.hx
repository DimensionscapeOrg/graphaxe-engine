package;

import gxe.display3d.Mesh3D;
import gxe.display3d.Model3D;
import haxe.crypto.Base64;
import haxe.io.BytesOutput;

/**
	What `Model3D` makes of OBJ and glTF files, vertex by vertex. Run with
	`-cp tests -lib graphaxe-engine -main ModelImportSmoke` on Neko.
**/
class ModelImportSmoke
{
	public static function main():Void
	{
		relativeObjIndices();
		gltfTint();
		gltfSkin();
		Sys.println("ModelImportSmoke: passed");
	}

	/** A negative index counts back from the last vertex so far, so the same one is another vertex further on. **/
	static function relativeObjIndices():Void
	{
		var model = Model3D.fromObjString([
			"v 0 0 0", "v 1 0 0", "v 0 1 0", "vn 0 0 1", "f -3//-1 -2//-1 -1//-1", "f -3//-1 -1//-1 -2//-1",
			"v 5 0 0", "v 6 0 0", "v 5 1 0", "vn 0 1 0", "f -3//-1 -2//-1 -1//-1"
		].join("\n"));
		var mesh = model.getMeshes()[0];
		check(positions(mesh) == "0,0,0 1,0,0 0,1,0 5,0,0 6,0,0 5,1,0", "each triangle has its own vertices: " + positions(mesh));
		check(mesh.indexData.numIndices == 9, "and the first two share theirs: " + mesh.indexData.numIndices);
		var normal = mesh.vertexData.getVertexOffset(3) + Mesh3D.NORMAL_OFFSET;
		check(mesh.vertexData.rawData[normal + 1] == 1.0 && mesh.vertexData.rawData[normal + 2] == 0.0, "with their own normals");
		model.dispose();
	}

	/** The tint and a material's colour multiply, each once. **/
	static function gltfTint():Void
	{
		for (material in [null, "{}", '{"pbrMetallicRoughness":{}}'])
		{
			var model = Model3D.fromGltfString(gltf('{"mesh":0}', material), null, 0x804020);
			check(color(model.getMeshes()[0]) == "128,64,32", 'a tint is itself without a colour ($material): ' + color(model.getMeshes()[0]));
			model.dispose();
		}
		var model = Model3D.fromGltfString(gltf('{"mesh":0}', '{"pbrMetallicRoughness":{"baseColorFactor":[0.5,1,0.25,1]}}'), null, 0x804020);
		check(color(model.getMeshes()[0]) == "64,64,8", "and by it with one: " + color(model.getMeshes()[0]));
		model.dispose();
	}

	/** Joints place a skinned mesh, and the node it hangs from doesn't; that one places a mesh without a skin. **/
	static function gltfSkin():Void
	{
		var joint = '{"translation":[0,5,0]}';
		var skinned = Model3D.fromGltfString(gltf('{"mesh":0,"skin":0,"translation":[10,0,0],"rotation":[0,0,1,0]},' + joint, null));
		check(positions(skinned.getMeshes()[0]) == "0,5,0 1,5,0 0,6,0", "a skinned mesh is where its joint is: " + positions(skinned.getMeshes()[0]));
		check(normal(skinned.getMeshes()[0]) == "1,0,0", "and faces the way that takes it: " + normal(skinned.getMeshes()[0]));
		skinned.dispose();

		var plain = Model3D.fromGltfString(gltf('{"mesh":0,"translation":[10,0,0]},' + joint, null));
		check(positions(plain.getMeshes()[0]) == "10,0,0 11,0,0 10,1,0", "one without a skin is where its node is: " + positions(plain.getMeshes()[0]));
		plain.dispose();
	}

	/** A triangle that hangs from the first of `nodes`, wholly on the joint that is the second. **/
	static function gltf(nodes:String, material:String):String
	{
		var output = new BytesOutput();
		for (value in [0.0, 0, 0, 1, 0, 0, 0, 1, 0]) output.writeFloat(value);
		for (_ in 0...3) for (value in [1.0, 0, 0]) output.writeFloat(value);
		for (_ in 0...3) for (value in [1.0, 0, 0, 0]) output.writeFloat(value);
		for (_ in 0...12) output.writeByte(0);
		var bytes = output.getBytes();
		var numNodes = nodes.split("},{").length;
		return '{"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[${[for (node in 0...numNodes) node].join(",")}]}],"nodes":[$nodes],'
			+ '"meshes":[{"primitives":[{"attributes":{"POSITION":0,"NORMAL":1,"WEIGHTS_0":2,"JOINTS_0":3}${material != null ? ',"material":0' : ''}}]}],'
			+ '"skins":[{"joints":[1]}],"materials":[${material != null ? material : ''}],'
			+ '"accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"},{"bufferView":1,"componentType":5126,"count":3,"type":"VEC3"},'
			+ '{"bufferView":2,"componentType":5126,"count":3,"type":"VEC4"},{"bufferView":3,"componentType":5121,"count":3,"type":"VEC4"}],'
			+ '"bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":36},{"buffer":0,"byteOffset":36,"byteLength":36},'
			+ '{"buffer":0,"byteOffset":72,"byteLength":48},{"buffer":0,"byteOffset":120,"byteLength":12}],'
			+ '"buffers":[{"byteLength":${bytes.length},"uri":"data:application/octet-stream;base64,${Base64.encode(bytes)}"}]}';
	}

	static function positions(mesh:Mesh3D):String
	{
		return [for (vertex in 0...mesh.vertexData.numVertices) vector(mesh, vertex, Mesh3D.POSITION_OFFSET)].join(" ");
	}

	static function normal(mesh:Mesh3D):String
	{
		return vector(mesh, 0, Mesh3D.NORMAL_OFFSET);
	}

	static function vector(mesh:Mesh3D, vertex:Int, offset:Int):String
	{
		var start = mesh.vertexData.getVertexOffset(vertex) + offset;
		return [for (axis in 0...3) Math.round(mesh.vertexData.rawData[start + axis] * 1000.0) / 1000.0].join(",");
	}

	static function color(mesh:Mesh3D):String
	{
		var start = mesh.vertexData.getVertexOffset(0) + Mesh3D.COLOR_OFFSET;
		return [for (channel in 0...3) Math.round(mesh.vertexData.rawData[start + channel] * 255.0)].join(",");
	}

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}
