package gxe.rendering._internal;

import gx.rendering.VertexData;
import gx.rendering.VertexDataFormat;
import gx.textures.Texture;
import gx.textures.TextureData;
import haxe.ds.ObjectMap;

/**
 * Finds out which vertices and textures show what is behind them.
 *
 * That takes a look at every vertex or pixel, so there is one answer for all that share them, which each mesh keeps and
 * which is only looked for again once they have changed. This hands out the answers, and holds on to them for a while.
 */
class SeeThrough
{
	/** Frames after which answers that no mesh keeps are let go, and with them the textures they are of. */
	private static inline var KEPT_FRAMES:Int = 600;

	private var vertices:ObjectMap<VertexData, SeeThroughVertices> = new ObjectMap();
	private var textures:ObjectMap<Texture, SeeThroughTexture> = new ObjectMap();
	private var frames:Int = 0;

	public function new() {}

	public function beginFrame():Void
	{
		if (++frames >= KEPT_FRAMES) clear();
	}

	public function clear():Void
	{
		frames = 0;
		vertices.clear();
		textures.clear();
	}

	public function ofVertices(source:VertexData):SeeThroughVertices
	{
		var answer = vertices.get(source);
		if (answer == null)
		{
			answer = new SeeThroughVertices(source);
			vertices.set(source, answer);
		}
		return answer;
	}

	public function ofTexture(source:Texture):SeeThroughTexture
	{
		var answer = textures.get(source);
		if (answer == null)
		{
			answer = new SeeThroughTexture(source);
			textures.set(source, answer);
		}
		return answer;
	}
}

/** Whether any vertex has less than full alpha. */
@:access(gx.rendering.VertexData)
class SeeThroughVertices
{
	public var source(default, null):VertexData;

	private var answer:Bool = false;
	private var revision:Int = -1;

	public function new(source:VertexData)
	{
		this.source = source;
	}

	public inline function get():Bool
	{
		return revision == source._revision ? answer : look();
	}

	private function look():Bool
	{
		revision = source._revision;
		answer = false;
		var color = source.format.getAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		if (color == null || color.size < 4) return false;
		for (vertexID in 0...source.numVertices)
		{
			// As little as makes a mesh itself faded
			if (source.rawData[source.getVertexOffset(vertexID) + color.offset + 3] >= 0.999) continue;
			answer = true;
			break;
		}
		return answer;
	}
}

/** Whether any pixel of a texture, or of the part that it is of another, has less than full alpha. */
class SeeThroughTexture
{
	public var source(default, null):Texture;

	private var answer:Bool = false;
	private var data:TextureData;
	private var contentRevision:Int = -1;
	private var placementRevision:Int = -1;

	public function new(source:Texture)
	{
		this.source = source;
	}

	public inline function get():Bool
	{
		var current = source.data;
		return current != null && current == data && current.contentRevision == contentRevision && source.placementRevision == placementRevision
			? answer
			: look(current);
	}

	private function look(current:TextureData):Bool
	{
		var known = data != null && data == current && source.placementRevision == placementRevision;
		data = current;
		if (current == null) return answer = false;
		contentRevision = current.contentRevision;
		placementRevision = source.placementRevision;

		// What is drawn into one is usually drawn on nothing
		if (current.isRenderTarget()) return answer = true;

		var pixels = current.pixels;
		if (pixels == null)
		{
			// Only the graphics card has them, compressed or not. Unless they were seen before they went there, take them for
			// opaque: that is wrong for an image with holes, but the other way a floor would be drawn over what stands on it
			return answer = known && answer;
		}

		var left = Math.floor(Math.min(source.u1, source.u2) * current.width + 0.001);
		var right = Math.ceil(Math.max(source.u1, source.u2) * current.width - 0.001);
		var top = Math.floor(Math.min(source.v1, source.v2) * current.height + 0.001);
		var bottom = Math.ceil(Math.max(source.v1, source.v2) * current.height - 0.001);
		if (left < 0) left = 0;
		if (top < 0) top = 0;
		if (right > current.width) right = current.width;
		if (bottom > current.height) bottom = current.height;
		answer = false;
		for (y in top...bottom)
		{
			for (x in left...right)
			{
				if (pixels.get((y * current.width + x) * 4 + 3) != 255) return answer = true;
			}
		}
		return false;
	}
}
