package gxe.display3d.primitives;

import gxe.display3d.Mesh3D;

/**
 * Centered rectangular box primitive.
 */
class Box extends Mesh3D
{
	public var color(get, set):Int;
	public var depth(get, set):Float;
	public var height(get, set):Float;
	public var width(get, set):Float;

	private var _color:Int = 0xFFFFFF;
	private var _depth:Float = 0.0;
	private var _height:Float = 0.0;
	private var _width:Float = 0.0;

	/**
	 * Creates a centered box primitive.
	 *
	 * @param width Box width.
	 * @param height Box height.
	 * @param depth Box depth.
	 */
	public function new(width:Float = 0.0, height:Float = 0.0, depth:Float = 0.0)
	{
		super();
		_width = width > 0.0 ? width : 0.0;
		_height = height > 0.0 ? height : 0.0;
		_depth = depth > 0.0 ? depth : 0.0;
		rebuildBoxGeometry();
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

	private inline function get_width():Float
	{
		return _width;
	}

	private function set_width(value:Float):Float
	{
		var resolved = value > 0.0 ? value : 0.0;
		if (_width == resolved) return resolved;
		_width = resolved;
		rebuildBoxGeometry();
		return resolved;
	}

	private inline function get_height():Float
	{
		return _height;
	}

	private function set_height(value:Float):Float
	{
		var resolved = value > 0.0 ? value : 0.0;
		if (_height == resolved) return resolved;
		_height = resolved;
		rebuildBoxGeometry();
		return resolved;
	}

	private inline function get_depth():Float
	{
		return _depth;
	}

	private function set_depth(value:Float):Float
	{
		var resolved = value > 0.0 ? value : 0.0;
		if (_depth == resolved) return resolved;
		_depth = resolved;
		rebuildBoxGeometry();
		return resolved;
	}

	private function rebuildBoxGeometry():Void
	{
		vertexData.setNumVertices(24);
		indexData.setNumIndices(36);

		var halfWidth = _width * 0.5;
		var halfHeight = _height * 0.5;
		var halfDepth = _depth * 0.5;
		var vertexID = 0;
		var indexID = 0;

		vertexID = writeFace(vertexID, -halfWidth, -halfHeight, halfDepth, halfWidth, -halfHeight, halfDepth, halfWidth, halfHeight, halfDepth, -halfWidth, halfHeight,
			halfDepth, 0.0, 0.0, 1.0);
		vertexID = writeFace(vertexID, halfWidth, -halfHeight, -halfDepth, -halfWidth, -halfHeight, -halfDepth, -halfWidth, halfHeight, -halfDepth, halfWidth, halfHeight,
			-halfDepth, 0.0, 0.0, -1.0);
		vertexID = writeFace(vertexID, -halfWidth, -halfHeight, -halfDepth, -halfWidth, -halfHeight, halfDepth, -halfWidth, halfHeight, halfDepth, -halfWidth, halfHeight,
			-halfDepth, -1.0, 0.0, 0.0);
		vertexID = writeFace(vertexID, halfWidth, -halfHeight, halfDepth, halfWidth, -halfHeight, -halfDepth, halfWidth, halfHeight, -halfDepth, halfWidth, halfHeight,
			halfDepth, 1.0, 0.0, 0.0);
		vertexID = writeFace(vertexID, -halfWidth, halfHeight, halfDepth, halfWidth, halfHeight, halfDepth, halfWidth, halfHeight, -halfDepth, -halfWidth, halfHeight,
			-halfDepth, 0.0, 1.0, 0.0);
		writeFace(vertexID, -halfWidth, -halfHeight, -halfDepth, halfWidth, -halfHeight, -halfDepth, halfWidth, -halfHeight, halfDepth, -halfWidth, -halfHeight, halfDepth,
			0.0, -1.0, 0.0);

		for (face in 0...6)
		{
			var base = face * 4;
			indexData.setIndex(indexID++, base + 0);
			indexData.setIndex(indexID++, base + 1);
			indexData.setIndex(indexID++, base + 2);
			indexData.setIndex(indexID++, base + 0);
			indexData.setIndex(indexID++, base + 2);
			indexData.setIndex(indexID++, base + 3);
		}

		applyVertexColor();
		setVertexDataChanged();
		setIndexDataChanged();
	}

	private function writeFace(vertexID:Int, ax:Float, ay:Float, az:Float, bx:Float, by:Float, bz:Float, cx:Float, cy:Float, cz:Float, dx:Float, dy:Float, dz:Float,
			nx:Float, ny:Float, nz:Float):Int
	{
		setVertex(vertexID + 0, ax, ay, az, 0.0, 0.0, nx, ny, nz);
		setVertex(vertexID + 1, bx, by, bz, 1.0, 0.0, nx, ny, nz);
		setVertex(vertexID + 2, cx, cy, cz, 1.0, 1.0, nx, ny, nz);
		setVertex(vertexID + 3, dx, dy, dz, 0.0, 1.0, nx, ny, nz);
		return vertexID + 4;
	}

	private inline function setVertex(vertexID:Int, x:Float, y:Float, z:Float, u:Float, v:Float, nx:Float, ny:Float, nz:Float):Void
	{
		vertexData.setFloat3(vertexID, Mesh3D.POSITION_OFFSET, x, y, z);
		vertexData.setTexCoords(vertexID, u, v);
		vertexData.setFloat3(vertexID, Mesh3D.NORMAL_OFFSET, nx, ny, nz);
	}

	private function applyVertexColor():Void
	{
		for (vertexID in 0...24)
		{
			vertexData.setColor(vertexID, _color);
			vertexData.setAlpha(vertexID, 1.0);
		}
		setVertexDataChanged();
	}
}
