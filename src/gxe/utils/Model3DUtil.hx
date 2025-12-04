package gxe.utils;

import gx.math.Vector3D;
import gx.rendering.VertexDataFormat;
import gxe.display3d.Mesh3D;
import gxe.display3d.Model3D;

/**
 * Geometry-space helpers for `Model3D`.
 */
class Model3DUtil
{
	/**
	 * Recenters model geometry around its local origin.
	 *
	 * `rearPivotShiftRatio` nudges the resulting pivot backward along local `+Z`,
	 * which is useful for ship-like models that should rotate around a point closer
	 * to their rear mass rather than their exact center.
	 *
	 * @param model Model whose geometry should be recentered.
	 * @param rearPivotShiftRatio Fraction of depth used to shift the pivot backward.
	 * @return The same model instance for chaining.
	 */
	public static function centerGeometry(model:Model3D, rearPivotShiftRatio:Float = 0.0):Model3D
	{
		if (model == null) return model;

		var min = new Vector3D();
		var max = new Vector3D();
		if (!getGeometryBounds(model, min, max)) return model;

		var center = new Vector3D(
			(min.x + max.x) * 0.5,
			(min.y + max.y) * 0.5,
			(min.z + max.z) * 0.5
		);
		center.z -= (max.z - min.z) * rearPivotShiftRatio;
		return translateGeometry(model, new Vector3D(-center.x, -center.y, -center.z));
	}

	/**
	 * Translates all mesh geometry in a model by an offset.
	 *
	 * @param model Model whose geometry should be edited.
	 * @param offset Offset to add to every mesh vertex.
	 * @return The same model instance for chaining.
	 */
	public static function translateGeometry(model:Model3D, offset:Vector3D):Model3D
	{
		if (model == null || offset == null) return model;
		for (mesh in model.getMeshes())
		{
			Mesh3DUtil.translateGeometry(mesh, offset);
		}
		return model;
	}

	/**
	 * Computes an axis-aligned bounding box around all model geometry.
	 *
	 * @param model Model to inspect.
	 * @param minOut Optional vector that receives minimum bounds.
	 * @param maxOut Optional vector that receives maximum bounds.
	 * @return `true` when at least one vertex was found.
	 */
	public static function getGeometryBounds(model:Model3D, ?minOut:Vector3D, ?maxOut:Vector3D):Bool
	{
		if (model == null)
		{
			if (minOut != null) minOut.setTo(0.0, 0.0, 0.0);
			if (maxOut != null) maxOut.setTo(0.0, 0.0, 0.0);
			return false;
		}

		var minX = Math.POSITIVE_INFINITY;
		var minY = Math.POSITIVE_INFINITY;
		var minZ = Math.POSITIVE_INFINITY;
		var maxX = Math.NEGATIVE_INFINITY;
		var maxY = Math.NEGATIVE_INFINITY;
		var maxZ = Math.NEGATIVE_INFINITY;
		var foundVertex = false;

		for (mesh in model.getMeshes())
		{
			if (!accumulateMeshBounds(mesh, function(x:Float, y:Float, z:Float):Void
			{
				if (x < minX) minX = x;
				if (y < minY) minY = y;
				if (z < minZ) minZ = z;
				if (x > maxX) maxX = x;
				if (y > maxY) maxY = y;
				if (z > maxZ) maxZ = z;
				foundVertex = true;
			})) {}
		}

		if (!foundVertex)
		{
			if (minOut != null) minOut.setTo(0.0, 0.0, 0.0);
			if (maxOut != null) maxOut.setTo(0.0, 0.0, 0.0);
			return false;
		}

		if (minOut != null) minOut.setTo(minX, minY, minZ);
		if (maxOut != null) maxOut.setTo(maxX, maxY, maxZ);
		return true;
	}

	private static function accumulateMeshBounds(mesh:Mesh3D, onVertex:Float->Float->Float->Void):Bool
	{
		if (mesh == null || mesh.vertexData == null || mesh.vertexData.numVertices == 0 || onVertex == null) return false;

		var vertexData = mesh.vertexData;
		var position = vertexData.format.getAttribute(VertexDataFormat.ATTRIBUTE_POSITION);
		if (position == null || position.size < 3) return false;

		for (vertexID in 0...vertexData.numVertices)
		{
			var offset = vertexData.getVertexOffset(vertexID) + position.offset;
			onVertex(vertexData.rawData[offset], vertexData.rawData[offset + 1], vertexData.rawData[offset + 2]);
		}

		return true;
	}
}
