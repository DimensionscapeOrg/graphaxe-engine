package;

import gx.display.Quad;
import gx.math.Rectangle;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureData;
import gxe.display3d.DisplayObject3D;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.Model3D;
import gxe.display3d.Sprite3D;
import gxe.display3d.Surface;
import gxe.display3d.primitives.Cube;
import gxe.rendering.Basic3DRenderer;
import haxe.io.Bytes;

/**
	Which meshes the 3D renderer draws last and far to near, as what is behind them shows through. One drawn with the
	opaque ones hides that instead, and one too many here is drawn without instancing or a place in the depth buffer.
	Run with `-cp tests -lib graphaxe-engine -main Transparency3DSmoke` on Neko.
**/
@:access(gxe.rendering.Basic3DRenderer)
@:access(gxe.rendering._internal.SeeThrough)
class Transparency3DSmoke
{
	static var renderer:Basic3DRenderer;

	public static function main():Void
	{
		renderer = new Basic3DRenderer();
		opaque();
		images();
		surfaces();
		vertices();
		oncePerChange();
		renderer.dispose();
		Sys.println("Transparency3DSmoke: passed");
	}

	static function opaque():Void
	{
		expect(new Cube(10.0), false, "a cube");
		expect(new Image3D(null, 8.0, 8.0), false, "an image without a texture");
		expect(new Image3D(Texture.fromColor(4, 4, 0x336699)), false, "an image of an opaque texture");
		expect(new Image3D(Texture.fromColor(4, 4, 0x336699), 0.0, 0.0, 0x00FF00), false, "a tinted one");

		var faded = new Image3D(Texture.fromColor(4, 4, 0x336699));
		faded.alpha = 0.5;
		expect(faded, true, "a faded one");
		faded.alpha = 1.0;
		var parent = new Sprite3D();
		parent.alpha = 0.5;
		parent.addChild(faded);
		expect(parent, true, "one in a faded parent");

		// Much of a model's texture may be left over between its parts, and drawn far to near its own back would show
		var model = new Cube(10.0);
		model.texture = half();
		expect(model, false, "a solid mesh whose texture has empty parts");
	}

	static function images():Void
	{
		expect(new Image3D(half()), true, "an image of a texture with a hole");
		expect(new Image3D(Texture.fromColor(4, 4, 0x336699, 0.9)), true, "an image of a translucent texture");

		var sheet = half();
		expect(new Image3D(sheet.subTexture(new Rectangle(0, 0, 2, 4))), true, "the empty part of a texture");
		expect(new Image3D(sheet.subTexture(new Rectangle(2, 0, 2, 4))), false, "the opaque part of the same");
		expect(new Image3D(Texture.fromTexture(sheet, new Rectangle(2, 0, 2, 4), null, false, true)), false, "the same mirrored");

		var image = new Image3D(sheet);
		expect(image, true, "an image");
		image.texture = Texture.fromColor(4, 4, 0xFFFFFF);
		expect(image, false, "that gets another texture");
		image.texture = null;
		expect(image, false, "or none");

		expect(new Image3D(new RenderTexture(null, 4.0, 4.0, true, true, 1.0)), true, "an image of what is drawn by the game");

		// Only the graphics card can read these. A floor or a wall is the likelier one to have such a texture
		expect(new Image3D(new Texture(new TextureData(4, 4, null))), false, "an image of a texture without pixels");
		var written = new Image3D(half());
		expect(written, true, "one with them");
		written.texture.data.pixels = null;
		@:privateAccess written.texture.data.__revision++;
		expect(written, true, "stays what it was when only the graphics card has them any more");
	}

	static function surfaces():Void
	{
		var surface = new Surface(new Quad(8.0, 8.0), 8.0, 8.0);
		expect(surface, true, "a surface, which is cleared to nothing");
		surface.clearAlpha = 1.0;
		expect(surface, false, "one cleared to a colour");
		surface.clear = false;
		expect(surface, true, "one that isn't cleared");
		surface.dispose();
	}

	static function vertices():Void
	{
		var cube = new Cube(10.0);
		cube.vertexData.setAlpha(5, 0.5);
		cube.setVertexDataChanged();
		expect(cube, true, "a mesh with a translucent vertex");
		cube.vertexData.setAlpha(5, 1.0);
		cube.setVertexDataChanged();
		expect(cube, false, "until it is opaque again");

		// Room for more vertices, which are not there to see yet
		var used = cube.vertexData.numVertices;
		cube.vertexData.setNumVertices(used + 4);
		expect(cube, false, "a mesh with translucent vertices that no triangle has");
		cube.indexData.addTriangle(0, 1, used);
		cube.setIndexDataChanged();
		expect(cube, true, "until one does");

		var model = Model3D.fromObjString("v 0 0 0\nv 1 0 0\nv 0 1 0\nusemtl wood\nf 1 2 3\nusemtl glass\nf 1 2 3");
		model.applyMtlString("newmtl wood\nKd 1 1 1\nnewmtl glass\nKd 1 1 1\nd 0.3");
		check(count(model) == "1 opaque, 1 see-through", "a model's glass, and not its wood: " + count(model));
	}

	/** Finding out reads every pixel, so it is done once for a texture, whatever shows it, and again when that changes. **/
	static function oncePerChange():Void
	{
		var texture = Texture.fromColor(4, 4, 0x336699);
		var first = new Image3D(texture);
		expect(first, false, "an opaque image");
		texture.data.pixels.set(3, 0);
		expect(first, false, "nobody looks at the pixels again");
		expect(new Image3D(texture), false, "not for another image either");
		texture.data.markPixelsChanged();
		expect(first, true, "until they are said to have changed");

		var cube = new Cube(10.0);
		expect(cube, false, "an opaque cube");
		cube.vertexData.setAlpha(0, 0.0);
		expect(cube, false, "nor at the vertices");

		// What is shared is let go after a while, for textures that are gone. Those who have an answer keep it
		texture.data.pixels.set(3, 255);
		for (_ in 0...10000) renderer.seeThrough.beginFrame();
		check(!renderer.seeThrough.textures.keys().hasNext() && !renderer.seeThrough.vertices.keys().hasNext(), "nothing is held on to for ever");
		expect(first, true, "an image keeps what is known of its texture");
	}

	/** Four by four pixels, the left half of which is empty. **/
	static function half():Texture
	{
		var pixels = Bytes.alloc(4 * 4 * 4);
		pixels.fill(0, pixels.length, 255);
		for (y in 0...4) pixels.fill(y * 16, 8, 0);
		return Texture.fromPixels(4, 4, pixels, false);
	}

	static function expect(node:DisplayObject3D, seeThrough:Bool, label:String):Void
	{
		check(count(node) == (seeThrough ? "0 opaque, 1 see-through" : "1 opaque, 0 see-through"), label + ": " + count(node));
	}

	/** Sorts what is in `node` as for a frame. **/
	static function count(node:DisplayObject3D):String
	{
		renderer.opaqueItems.resize(0);
		renderer.transparentItems.resize(0);
		renderer.collectRenderItems(node, identity(), 1.0, identity(), renderer.opaqueItems, renderer.transparentItems, [], [], []);
		return renderer.opaqueItems.length + " opaque, " + renderer.transparentItems.length + " see-through";
	}

	/** The renderer keeps its matrix class to itself. **/
	static function identity():Dynamic
	{
		var matrix:Dynamic = Type.createInstance(Type.resolveClass("gxe.rendering._Basic3DRenderer.Affine3D"), []);
		matrix.identity();
		return matrix;
	}

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}
