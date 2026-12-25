package gxe.display3d;

import gx.errors.NotSupportedError;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderMaterial;
import gx.rendering.VertexData;
import gx.rendering.VertexDataAttribute;
import gx.rendering.VertexDataFormat;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gxe.rendering._internal.SeeThrough;

/**
 * Explicit 3D geometry node backed by vertex data, index data, and a core material.
 *
 * Coordinate convention: graphaxe 3D is **Y-DOWN** - author vertex positions with
 * up = `-Y` (peaks have a smaller Y than valleys). Y-up geometry renders upside down.
 * See `gxe.utils.Camera3DUtil` for the full explanation and camera helpers.
 *
 * A mesh with `alpha` below 1, its own or that of what it is in, or with vertices of such an alpha, shows what is behind
 * it. So does an `Image3D` whose texture has see-through pixels. The texture of any other mesh doesn't count: it often
 * has empty parts that no triangle uses, and a solid mesh drawn as a see-through one would show its own back.
 */
class Mesh3D extends DisplayObject3D
{
	/** Float stride of the default 3D vertex format. */
	public static inline var STRIDE:Int = 12;
	/** Offset of the 3D position attribute. */
	public static inline var POSITION_OFFSET:Int = 0;
	/** Offset of the texture-coordinate attribute. */
	public static inline var TEX_COORD_OFFSET:Int = 3;
	/** Offset of the color attribute. */
	public static inline var COLOR_OFFSET:Int = 5;
	/** Offset of the normal attribute. */
	public static inline var NORMAL_OFFSET:Int = 9;
	/** Default 3D vertex format: vec3 position, vec2 UV, vec4 color, vec3 normal. */
	public static var VERTEX_FORMAT(default, null):VertexDataFormat = VertexDataFormat.custom([
		new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_POSITION, POSITION_OFFSET, 3),
		new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS, TEX_COORD_OFFSET, 2),
		new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_COLOR, COLOR_OFFSET, 4),
		new VertexDataAttribute(VertexDataFormat.ATTRIBUTE_NORMAL, NORMAL_OFFSET, 3)
	], STRIDE);

	/** Triangle index data used by the mesh. */
	public var indexData(default, null):IndexData;
	/** Number of active indices currently stored in {@link indexData}. */
	public var numIndices(get, never):Int;
	/** Number of active vertices currently stored in {@link vertexData}. */
	public var numVertices(get, never):Int;
	/** Material used when rendering the mesh. */
	public var material(get, set):Material;
	/** Optional source material tag from imported content such as OBJ `usemtl`. */
	public var materialName:String;
	/** Whether the mesh should respond to scene lighting. */
	public var receivesLight(get, set):Bool;
	/** Optional cap for lighting multiplication; `<= 0` disables the cap. */
	public var lightCeiling(get, set):Float;
	/** Convenience alias for `material.texture`. */
	public var texture(get, set):Texture;
	/** Convenience alias for `material.textureRepeat`. */
	public var textureRepeat(get, set):Bool;
	/** Convenience alias for `material.textureSmoothing`. */
	public var textureSmoothing(get, set):TextureSmoothing;
	/** Vertex data used by the mesh. */
	public var vertexData(default, null):VertexData;

	private var _material:Material;
	private var _receivesLight:Bool = true;
	private var _lightCeiling:Float = 0.0;
	private var vertexAlpha:SeeThroughVertices;

	/**
	 * Creates a mutable mesh node.
	 *
	 * @param vertexData Optional vertex buffer source. Defaults to an empty buffer using `VERTEX_FORMAT`.
	 * @param indexData Optional index buffer source. Defaults to an empty triangle index set.
	 * @param material Optional render material. Defaults to a plain `Material`.
	 */
	public function new(?vertexData:VertexData, ?indexData:IndexData, ?material:Material)
	{
		super();
		this.vertexData = vertexData != null ? vertexData : new VertexData(0, VERTEX_FORMAT);
		this.indexData = indexData != null ? indexData : new IndexData();
		this.material = material != null ? material : new Material();
	}

	/**
	 * Releases material invalidation hooks and removes the mesh from its parent.
	 */
	public override function dispose():Void
	{
		if (_material != null)
		{
			_material.__setOwnerMaterialInvalidation(null);
		}

		_material = null;
		super.dispose();
	}

	/**
	 * Marks the material state dirty so the mesh will be redrawn.
	 */
	public inline function setMaterialChanged():Void
	{
		invalidate();
	}

	/**
	 * Marks the vertex data dirty after external edits.
	 */
	public inline function setVertexDataChanged():Void
	{
		if (vertexData != null) vertexData.__markChanged();
		invalidate();
	}

	/**
	 * Marks the index data dirty after external edits.
	 */
	public inline function setIndexDataChanged():Void
	{
		if (indexData != null) indexData.__markChanged();
		invalidate();
	}

	/**
	 * Installs a shader effect on the mesh, promoting the material to `ShaderMaterial` when needed.
	 *
	 * The engine's own 3D renderer doesn't draw custom effects: it draws the mesh with its texture and vertex colours, as
	 * if there were none. The effect is there for a renderer of your own, given to `View3D.renderer`.
	 *
	 * @param effect Shader effect to assign to the mesh.
	 * @return The `ShaderMaterial` now driving the mesh.
	 * @throws gx.errors.NotSupportedError If the current material type cannot be promoted automatically.
	 */
	public function useShaderEffect(effect:ShaderEffect):ShaderMaterial
	{
		if (_material == null || _material.hasExactMaterialClass(Material))
		{
			var shaderMaterial = new ShaderMaterial();
			if (_material != null) shaderMaterial.copyFrom(_material);
			shaderMaterial.effect = effect;
			material = shaderMaterial;
			return shaderMaterial;
		}

		if (_material.hasExactMaterialClass(ShaderMaterial))
		{
			var currentShaderMaterial:ShaderMaterial = cast _material;
			currentShaderMaterial.effect = effect;
			setMaterialChanged();
			return currentShaderMaterial;
		}

		throw new NotSupportedError("Mesh3D.useShaderEffect() only supports Material or ShaderMaterial. Assign a ShaderMaterial directly for specialized materials.");
	}

	/**
	 * Removes a shader effect by replacing a shader material with a plain material copy.
	 *
	 * @return The material now assigned to the mesh.
	 */
	public function clearShaderEffect():Material
	{
		if (_material == null || !_material.hasExactMaterialClass(ShaderMaterial))
		{
			return _material;
		}

		var clearedMaterial = new Material();
		clearedMaterial.copyFrom(_material);
		material = clearedMaterial;
		return clearedMaterial;
	}

	/** Whether what is behind the mesh shows through it, apart from what `alpha` does. */
	@:allow(gxe.rendering.Basic3DRenderer)
	private function __isSeeThrough(known:SeeThrough):Bool
	{
		if (vertexAlpha == null) vertexAlpha = known.ofVertices(vertexData, indexData);
		return vertexAlpha.get();
	}

	private inline function get_numIndices():Int
	{
		return indexData != null ? indexData.numIndices : 0;
	}

	private inline function get_numVertices():Int
	{
		return vertexData != null ? vertexData.numVertices : 0;
	}

	private inline function get_material():Material
	{
		return _material;
	}

	private function set_material(value:Material):Material
	{
		var resolved = value != null ? value : new Material();
		if (_material == resolved) return resolved;
		if (_material != null) _material.__setOwnerMaterialInvalidation(null);
		_material = resolved;
		_material.__setOwnerMaterialInvalidation(setMaterialChanged);
		setMaterialChanged();
		return _material;
	}

	private inline function get_receivesLight():Bool
	{
		return _receivesLight;
	}

	private function set_receivesLight(value:Bool):Bool
	{
		if (_receivesLight == value) return value;
		_receivesLight = value;
		invalidate();
		return value;
	}

	private inline function get_lightCeiling():Float
	{
		return _lightCeiling;
	}

	private function set_lightCeiling(value:Float):Float
	{
		var resolved = value > 0.0 ? value : 0.0;
		if (_lightCeiling == resolved) return resolved;
		_lightCeiling = resolved;
		invalidate();
		return resolved;
	}

	private inline function get_texture():Texture
	{
		return _material != null ? _material.texture : null;
	}

	private function set_texture(value:Texture):Texture
	{
		if (_material != null) _material.texture = value;
		return value;
	}

	private inline function get_textureRepeat():Bool
	{
		return _material != null ? _material.textureRepeat : false;
	}

	private function set_textureRepeat(value:Bool):Bool
	{
		if (_material != null) _material.textureRepeat = value;
		return value;
	}

	private inline function get_textureSmoothing():TextureSmoothing
	{
		return _material != null ? _material.textureSmoothing : null;
	}

	private function set_textureSmoothing(value:TextureSmoothing):TextureSmoothing
	{
		if (_material != null) _material.textureSmoothing = value;
		return value;
	}
}
