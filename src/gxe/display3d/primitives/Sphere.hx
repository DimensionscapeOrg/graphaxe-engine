package gxe.display3d.primitives;

import gxe.display3d.Mesh3D;

/**
 * UV sphere primitive centered around the origin.
 */
class Sphere extends Mesh3D
{
	public var color(get, set):Int;
	public var radius(get, set):Float;
	public var segmentsH(get, set):Int;
	public var segmentsW(get, set):Int;

	private var _color:Int = 0xFFFFFF;
	private var _radius:Float = 0.0;
	private var _segmentsH:Int = 12;
	private var _segmentsW:Int = 16;

	/**
	 * Creates a UV sphere primitive centered on the origin.
	 *
	 * @param radius Sphere radius.
	 * @param segmentsW Number of horizontal subdivisions.
	 * @param segmentsH Number of vertical subdivisions.
	 */
	public function new(radius:Float = 0.0, segmentsW:Int = 16, segmentsH:Int = 12)
	{
		super();
		_radius = radius > 0.0 ? radius : 0.0;
		_segmentsW = segmentsW >= 3 ? segmentsW : 3;
		_segmentsH = segmentsH >= 2 ? segmentsH : 2;
		rebuildSphereGeometry();
	}

	private inline function get_color():Int
	{
		return _color;
	}

	private function set_color(value:Int):Int
	{
		if (_color == value) return value;
		_color = value;
		applyVertexColor();
		return value;
	}

	private inline function get_radius():Float
	{
		return _radius;
	}

	private function set_radius(value:Float):Float
	{
		var resolved = value > 0.0 ? value : 0.0;
		if (_radius == resolved) return resolved;
		_radius = resolved;
		rebuildSphereGeometry();
		return resolved;
	}

	private inline function get_segmentsW():Int
	{
		return _segmentsW;
	}

	private function set_segmentsW(value:Int):Int
	{
		var resolved = value >= 3 ? value : 3;
		if (_segmentsW == resolved) return resolved;
		_segmentsW = resolved;
		rebuildSphereGeometry();
		return resolved;
	}

	private inline function get_segmentsH():Int
	{
		return _segmentsH;
	}

	private function set_segmentsH(value:Int):Int
	{
		var resolved = value >= 2 ? value : 2;
		if (_segmentsH == resolved) return resolved;
		_segmentsH = resolved;
		rebuildSphereGeometry();
		return resolved;
	}

	private function rebuildSphereGeometry():Void
	{
		var cols = _segmentsW;
		var rows = _segmentsH;
		var numVertices = (rows + 1) * (cols + 1);
		var numIndices = rows * cols * 6;
		vertexData.setNumVertices(numVertices);
		indexData.setNumIndices(numIndices);

		var vertexID = 0;
		for (row in 0...(rows + 1))
		{
			var v = row / rows;
			var theta = v * Math.PI;
			var sinTheta = Math.sin(theta);
			var cosTheta = Math.cos(theta);

			for (col in 0...(cols + 1))
			{
				var u = col / cols;
				var phi = u * Math.PI * 2.0;
				var sinPhi = Math.sin(phi);
				var cosPhi = Math.cos(phi);
				var nx = sinTheta * cosPhi;
				var ny = cosTheta;
				var nz = sinTheta * sinPhi;

				vertexData.setFloat3(vertexID, Mesh3D.POSITION_OFFSET, nx * _radius, ny * _radius, nz * _radius);
				vertexData.setTexCoords(vertexID, u, 1.0 - v);
				vertexData.setFloat3(vertexID, Mesh3D.NORMAL_OFFSET, nx, ny, nz);
				vertexID++;
			}
		}

		var indexID = 0;
		for (row in 0...rows)
		{
			var rowStart = row * (cols + 1);
			var nextRowStart = (row + 1) * (cols + 1);

			for (col in 0...cols)
			{
				var a = rowStart + col;
				var b = rowStart + col + 1;
				var c = nextRowStart + col + 1;
				var d = nextRowStart + col;

				indexData.setIndex(indexID++, a);
				indexData.setIndex(indexID++, b);
				indexData.setIndex(indexID++, c);
				indexData.setIndex(indexID++, a);
				indexData.setIndex(indexID++, c);
				indexData.setIndex(indexID++, d);
			}
		}

		applyVertexColor();
		setVertexDataChanged();
		setIndexDataChanged();
	}

	private function applyVertexColor():Void
	{
		for (vertexID in 0...vertexData.numVertices)
		{
			vertexData.setColor(vertexID, _color);
			vertexData.setAlpha(vertexID, 1.0);
		}
		setVertexDataChanged();
	}
}
