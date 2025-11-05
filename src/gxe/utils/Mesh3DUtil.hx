package gxe.utils;

import gx.math.Vector3D;
import gx.rendering.VertexDataFormat;
import gxe.display3d.Mesh3D;

/**
 * Geometry helpers for mutable `Mesh3D` instances.
 */
class Mesh3DUtil
{
	/**
	 * Translates all mesh vertex positions by a world-space offset.
	 *
	 * @param mesh Mesh whose geometry should be edited.
	 * @param offset Offset to add to each vertex position.
	 * @return The same mesh instance for chaining.
	 */
	public static function translateGeometry(mesh:Mesh3D, offset:Vector3D):Mesh3D
	{
		if (mesh == null || mesh.vertexData == null || mesh.vertexData.numVertices == 0 || offset == null) return mesh;

		var vertexData = mesh.vertexData;
		var position = vertexData.format.getAttribute(VertexDataFormat.ATTRIBUTE_POSITION);
		if (position == null || position.size < 3) return mesh;

		for (vertexID in 0...vertexData.numVertices)
		{
			var rawOffset = vertexData.getVertexOffset(vertexID) + position.offset;
			vertexData.rawData[rawOffset] += offset.x;
			vertexData.rawData[rawOffset + 1] += offset.y;
			vertexData.rawData[rawOffset + 2] += offset.z;
		}

		mesh.setVertexDataChanged();
		return mesh;
	}
}
