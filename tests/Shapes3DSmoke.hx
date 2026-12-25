package;

import gx.math.Vector3D;
import gx.rendering.VertexDataFormat;
import gxe.display3d.Mesh3D;
import gxe.display3d.primitives.Box;
import gxe.display3d.primitives.Cube;
import gxe.display3d.primitives.Plane;
import gxe.display3d.primitives.Sphere;
import gxe.utils.Mesh3DUtil;
import gxe.utils.Vector3DUtil;

/**
	The corners, normals and texture coordinates of the built-in 3D shapes, and what changing one does to them. Run with
	`-cp tests -lib graphaxe-engine -main Shapes3DSmoke` on Neko.
**/
class Shapes3DSmoke
{
	public static function main():Void
	{
		var box = new Box(4.0, 6.0, 8.0);
		check(box.numVertices == 24 && triangles(box) == 12, "a box has six faces of its own corners");
		extent(box, -2.0, -3.0, -4.0, 2.0, 3.0, 4.0);
		facesOutwards(box, true);
		wholeTexture(box, 6);
		box.width = 10.0;
		box.height = 20.0;
		box.depth = 30.0;
		extent(box, -5.0, -10.0, -15.0, 5.0, 10.0, 15.0);
		check(box.width == 10.0 && box.height == 20.0 && box.depth == 30.0, "a box's size");
		colored(box, value -> box.color = value, () -> box.color);
		box.width = -1.0;
		box.height = -1.0;
		box.depth = -1.0;
		check(box.width == 0.0 && box.height == 0.0 && box.depth == 0.0, "none is less than nothing");
		extent(new Box(-1.0, -1.0, -1.0), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
		extent(new Cube(2.0), -1.0, -1.0, -1.0, 1.0, 1.0, 1.0);

		var plane = new Plane(4.0, 6.0);
		check(plane.numVertices == 4 && triangles(plane) == 2, "a plane is two triangles");
		extent(plane, 0.0, 0.0, 0.0, 4.0, 6.0, 0.0);
		facesOutwards(plane, false);
		wholeTexture(plane, 1);
		plane.width = 8.0;
		plane.height = 9.0;
		extent(plane, 0.0, 0.0, 0.0, 8.0, 9.0, 0.0);
		colored(plane, value -> plane.color = value, () -> plane.color);
		plane.width = -1.0;
		plane.height = -1.0;
		check(plane.width == 0.0 && plane.height == 0.0, "nor of a plane");

		var sphere = new Sphere(5.0, 8, 6);
		check(sphere.numVertices == 9 * 7 && triangles(sphere) == 8 * 6 * 2, "a sphere's seam has corners of its own");
		extent(sphere, -5.0, -5.0, -5.0, 5.0, 5.0, 5.0);
		facesOutwards(sphere, true);
		for (vertexID in 0...sphere.numVertices)
		{
			var position = attribute(sphere, vertexID, VertexDataFormat.ATTRIBUTE_POSITION);
			var normal = attribute(sphere, vertexID, VertexDataFormat.ATTRIBUTE_NORMAL);
			check(near(Vector3DUtil.length(position), 5.0) && near(Vector3DUtil.dot(position, normal), 5.0), "every corner is on it and faces away: " + vertexID);
			// Up is less, and the top of a texture is 0
			var top = attribute(sphere, vertexID, VertexDataFormat.ATTRIBUTE_TEX_COORDS).y;
			check(near(position.y, -5.0 * Math.cos(top * Math.PI)), "a texture is upright on it: " + vertexID);
		}
		sphere.segmentsW = 2;
		sphere.segmentsH = 1;
		check(sphere.segmentsW == 3 && sphere.segmentsH == 2 && sphere.numVertices == 4 * 3 && triangles(sphere) == 12, "as few parts as a sphere can have");
		sphere.segmentsW = 16;
		sphere.segmentsH = 12;
		sphere.radius = 3.0;
		extent(sphere, -3.0, -3.0, -3.0, 3.0, 3.0, 3.0);
		colored(sphere, value -> sphere.color = value, () -> sphere.color);
		sphere.radius = -1.0;
		check(sphere.radius == 0.0, "nor of a sphere");

		plane.width = 1.0;
		plane.height = 1.0;
		check(Mesh3DUtil.translateGeometry(plane, new Vector3D(10.0, 20.0, 30.0)) == plane, "moving a mesh's corners gives the mesh");
		extent(plane, 10.0, 20.0, 30.0, 11.0, 21.0, 30.0);
		check(Mesh3DUtil.translateGeometry(null, new Vector3D()) == null && Mesh3DUtil.translateGeometry(plane, null) == plane, "with nothing to move");
		Sys.println("Shapes3DSmoke: passed");
	}

	static function extent(mesh:Mesh3D, left:Float, top:Float, near_:Float, right:Float, bottom:Float, far:Float):Void
	{
		var least = new Vector3D(Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY, Math.POSITIVE_INFINITY);
		var most = new Vector3D(Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY, Math.NEGATIVE_INFINITY);
		for (vertexID in 0...mesh.numVertices)
		{
			var position = attribute(mesh, vertexID, VertexDataFormat.ATTRIBUTE_POSITION);
			least.setTo(Math.min(least.x, position.x), Math.min(least.y, position.y), Math.min(least.z, position.z));
			most.setTo(Math.max(most.x, position.x), Math.max(most.y, position.y), Math.max(most.z, position.z));
		}
		check(near(least.x, left) && near(least.y, top) && near(least.z, near_) && near(most.x, right) && near(most.y, bottom) && near(most.z, far),
			Type.getClassName(Type.getClass(mesh)) + " from " + least + " to " + most);
	}

	/** Every triangle goes round the way its normals point, and away from the middle of a solid. **/
	static function facesOutwards(mesh:Mesh3D, solid:Bool):Void
	{
		var name = Type.getClassName(Type.getClass(mesh));
		var used = [for (_ in 0...mesh.numVertices) false];
		for (triangle in 0...triangles(mesh))
		{
			var ids = [for (corner in 0...3) mesh.indexData.getIndex(triangle * 3 + corner)];
			var corners = [for (id in ids) attribute(mesh, id, VertexDataFormat.ATTRIBUTE_POSITION)];
			for (id in ids) used[id] = true;
			var u = Vector3DUtil.subtract(corners[1], corners[0]);
			var v = Vector3DUtil.subtract(corners[2], corners[0]);
			var face = new Vector3D(u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x);
			// The triangles at a sphere's poles have two corners in one place
			if (Vector3DUtil.length(face) < 0.0001) continue;
			for (id in ids)
			{
				var normal = attribute(mesh, id, VertexDataFormat.ATTRIBUTE_NORMAL);
				check(near(Vector3DUtil.length(normal), 1.0) && Vector3DUtil.dot(face, normal) > 0.0, name + "'s triangle " + triangle + " faces as its normals do");
			}
			if (solid) check(Vector3DUtil.dot(face, corners[0]) > 0.0, name + "'s triangle " + triangle + " faces outwards");
		}
		check(used.indexOf(false) == -1, name + " uses all its corners");
	}

	/** Each face shows the whole texture once. **/
	static function wholeTexture(mesh:Mesh3D, faces:Int):Void
	{
		for (face in 0...faces)
		{
			var corners = [for (corner in 0...4) attribute(mesh, face * 4 + corner, VertexDataFormat.ATTRIBUTE_TEX_COORDS)];
			check([for (corner in corners) corner.x + "," + corner.y].join(" ") == "0,0 1,0 1,1 0,1", "the texture on face " + face + ": " + corners);
		}
	}

	static function colored(mesh:Mesh3D, set:Int->Void, get:Void->Int):Void
	{
		check(get() == 0xFFFFFF, "white at first");
		set(0x336699);
		check(get() == 0x336699, "the colour that was set");
		for (vertexID in 0...mesh.numVertices)
		{
			var color = attribute(mesh, vertexID, VertexDataFormat.ATTRIBUTE_COLOR);
			check(near(color.x, 0.2) && near(color.y, 0.4) && near(color.z, 0.6) && mesh.vertexData.getAlpha(vertexID) == 1.0, "every corner has it: " + color);
		}
	}

	static function triangles(mesh:Mesh3D):Int
	{
		return Std.int(mesh.numIndices / 3);
	}

	/** The first three numbers of it, which is one more than a texture coordinate has. **/
	static function attribute(mesh:Mesh3D, vertexID:Int, name:String):Vector3D
	{
		var offset = mesh.vertexData.getVertexOffset(vertexID) + mesh.vertexData.format.getAttribute(name).offset;
		return new Vector3D(mesh.vertexData.rawData[offset], mesh.vertexData.rawData[offset + 1], mesh.vertexData.rawData[offset + 2]);
	}

	static function near(a:Float, b:Float):Bool
	{
		return Math.abs(a - b) < 0.0001;
	}

	static function check(condition:Bool, message:String):Void
	{
		if (!condition) throw "Expected: " + message;
	}
}
