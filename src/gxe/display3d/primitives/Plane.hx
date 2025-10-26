package gxe.display3d.primitives;

import gxe.display3d.Mesh3D;

/**
 * Low-level rectangular 3D mesh primitive.
 */
class Plane extends Mesh3D
{
	/** Tint color multiplied into the plane vertices. */
	public var color(get, set):Int;
	/** Logical plane height. */
	public var height(get, set):Float;
	/** Logical plane width. */
	public var width(get, set):Float;

	private var _color:Int = 0xFFFFFF;
	private var _height:Float = 0.0;
	private var _width:Float = 0.0;

	/**
	 * Creates a rectangular mesh on the local XY plane.
	 *
	 * @param width Logical width.
	 * @param height Logical height.
	 */
	public function new(width:Float = 0.0, height:Float = 0.0)
	{
		super();
		_width = width > 0.0 ? width : 0.0;
		_height = height > 0.0 ? height : 0.0;
		rebuildPlaneGeometry();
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

	private inline function get_height():Float
	{
		return _height;
	}

	private function set_height(value:Float):Float
	{
		var resolved = value > 0.0 ? value : 0.0;
		if (_height == resolved) return resolved;
		_height = resolved;
		rebuildPlaneGeometry();
		return resolved;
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
		rebuildPlaneGeometry();
		return resolved;
	}

	private function rebuildPlaneGeometry():Void
	{
		vertexData.setNumVertices(4);
		indexData.setNumIndices(6);

		vertexData.setFloat3(0, Mesh3D.POSITION_OFFSET, 0.0, 0.0, 0.0);
		vertexData.setFloat3(1, Mesh3D.POSITION_OFFSET, _width, 0.0, 0.0);
		vertexData.setFloat3(2, Mesh3D.POSITION_OFFSET, _width, _height, 0.0);
		vertexData.setFloat3(3, Mesh3D.POSITION_OFFSET, 0.0, _height, 0.0);

		vertexData.setTexCoords(0, 0.0, 0.0);
		vertexData.setTexCoords(1, 1.0, 0.0);
		vertexData.setTexCoords(2, 1.0, 1.0);
		vertexData.setTexCoords(3, 0.0, 1.0);
		vertexData.setFloat3(0, Mesh3D.NORMAL_OFFSET, 0.0, 0.0, 1.0);
		vertexData.setFloat3(1, Mesh3D.NORMAL_OFFSET, 0.0, 0.0, 1.0);
		vertexData.setFloat3(2, Mesh3D.NORMAL_OFFSET, 0.0, 0.0, 1.0);
		vertexData.setFloat3(3, Mesh3D.NORMAL_OFFSET, 0.0, 0.0, 1.0);

		indexData.setIndex(0, 0);
		indexData.setIndex(1, 1);
		indexData.setIndex(2, 2);
		indexData.setIndex(3, 0);
		indexData.setIndex(4, 2);
		indexData.setIndex(5, 3);

		applyVertexColor();
		setVertexDataChanged();
		setIndexDataChanged();
	}

	private function applyVertexColor():Void
	{
		for (vertexID in 0...4)
		{
			vertexData.setColor(vertexID, _color);
			vertexData.setAlpha(vertexID, 1.0);
		}
		setVertexDataChanged();
	}
}
