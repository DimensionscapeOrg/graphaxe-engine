package gxe.display3d;

import gxe.display3d.primitives.Plane;
import gx.textures.Texture;
import gxe.rendering._internal.SeeThrough;

/**
 * Textured rectangular display node in 3D space.
 *
 * What is behind it shows through where its texture lets it. That is found out from the texture's pixels: one that only
 * the graphics card has, a compressed one for example, is taken to be opaque.
 */
class Image3D extends Plane
{
	/** Camera-facing behavior used by the renderer. */
	public var billboardMode(get, set):BillboardMode;

	private var _billboardMode:BillboardMode = BillboardMode.NONE;
	private var textureAlpha:SeeThroughTexture;

	/**
	 * Creates a textured rectangular image node in 3D space.
	 *
	 * When width or height are omitted, the texture's frame size is used when available.
	 *
	 * @param texture Optional texture to display.
	 * @param width Logical width of the quad.
	 * @param height Logical height of the quad.
	 * @param color Vertex tint multiplied into the texture.
	 */
	public function new(?texture:Texture, width:Float = 0.0, height:Float = 0.0, color:Int = 0xFFFFFF)
	{
		super(width > 0.0 ? width : (texture != null ? texture.frameWidth : 0.0), height > 0.0 ? height : (texture != null ? texture.frameHeight : 0.0));
		receivesLight = false;
		this.color = color;
		this.texture = texture;
	}

	override private function __isSeeThrough(known:SeeThrough):Bool
	{
		return super.__isSeeThrough(known) || __isTextureSeeThrough(known);
	}

	private function __isTextureSeeThrough(known:SeeThrough):Bool
	{
		var shown = texture;
		if (textureAlpha == null || textureAlpha.source != shown) textureAlpha = shown != null ? known.ofTexture(shown) : null;
		return textureAlpha != null && textureAlpha.get();
	}

	private inline function get_billboardMode():BillboardMode
	{
		return _billboardMode;
	}

	private function set_billboardMode(value:BillboardMode):BillboardMode
	{
		var resolved = BillboardMode.resolve(value);
		if (_billboardMode == resolved) return resolved;
		_billboardMode = resolved;
		invalidate();
		return resolved;
	}

	override private function set_texture(value:Texture):Texture
	{
		if (material == null) return value;
		if (material.texture == value) return value;
		material.texture = value;
		refreshTextureCoordinates(value);
		return value;
	}

	private function refreshTextureCoordinates(texture:Texture):Void
	{
		if (vertexData == null || vertexData.numVertices < 4) return;
		if (texture != null)
		{
			texture.setupTextureCoordinates(vertexData, 0);
		}
		else
		{
			vertexData.setTexCoords(0, 0.0, 0.0);
			vertexData.setTexCoords(1, 1.0, 0.0);
			vertexData.setTexCoords(2, 1.0, 1.0);
			vertexData.setTexCoords(3, 0.0, 1.0);
		}
		setVertexDataChanged();
	}
}
