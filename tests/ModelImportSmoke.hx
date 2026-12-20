package;

import gxe.display3d.Mesh3D;
import gxe.display3d.Model3D;

/**
	What `Model3D` makes of OBJ and glTF files, vertex by vertex. Run with
	`-cp tests -lib graphaxe-engine -main ModelImportSmoke` on Neko.
**/
class ModelImportSmoke
{
	public static function main():Void
	{
		relativeObjIndices();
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

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}
