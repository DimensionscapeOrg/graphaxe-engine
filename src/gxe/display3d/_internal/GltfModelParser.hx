package gxe.display3d._internal;

import haxe.Json;
import haxe.crypto.Base64;
import haxe.io.Bytes;
import haxe.io.FPHelper;
import haxe.io.Path;
import lime.graphics.Image;
import gx.display.BitmapData;
import gx.math.Vector3D;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.VertexData;
import gx.textures.Texture;
import gxe.display3d.Mesh3D;
import gxe.display3d.Model3D;
import gxe.display3d.ModelFormat;

@:dox(hide)
class GltfModelParser
{
	public static inline var COMPONENT_BYTE:Int = 5120;
	public static inline var COMPONENT_UNSIGNED_BYTE:Int = 5121;
	public static inline var COMPONENT_SHORT:Int = 5122;
	public static inline var COMPONENT_UNSIGNED_SHORT:Int = 5123;
	public static inline var COMPONENT_UNSIGNED_INT:Int = 5125;
	public static inline var COMPONENT_FLOAT:Int = 5126;

	public static inline var MODE_TRIANGLES:Int = 4;
	public static inline var MODE_TRIANGLE_STRIP:Int = 5;
	public static inline var MODE_TRIANGLE_FAN:Int = 6;

	private static inline var GLB_MAGIC:Int = 0x46546C67;
	private static inline var GLB_VERSION:Int = 2;
	private static inline var GLB_CHUNK_JSON:Int = 0x4E4F534A;
	private static inline var GLB_CHUNK_BIN:Int = 0x004E4942;

	public static function parseGltfString(data:String, ?defaultTexture:Texture, color:Int = 0xFFFFFF, source:String = "inline.gltf", ?bufferResolver:String->Bytes,
			?textureResolver:String->Texture):Model3D
	{
		var model = new Model3D(source, ModelFormat.GLTF);
		if (data == null || StringTools.trim(data).length == 0) return model;

		var root:Dynamic = null;
		try
		{
			root = Json.parse(data);
		}
		catch (_:Dynamic)
		{
			return model;
		}

		var context = new GltfParseContext(model, root, source, defaultTexture, color, null, bufferResolver, textureResolver);
		context.build();
		return model;
	}

	public static function parseGlbBytes(bytes:Bytes, ?defaultTexture:Texture, color:Int = 0xFFFFFF, source:String = "inline.glb", ?textureResolver:String->Texture):Model3D
	{
		var model = new Model3D(source, ModelFormat.GLB);
		if (bytes == null || bytes.length < 20) return model;
		if (readUInt32LE(bytes, 0) != GLB_MAGIC || readUInt32LE(bytes, 4) != GLB_VERSION) return model;

		var declaredLength = readUInt32LE(bytes, 8);
		var totalLength = declaredLength > 0 && declaredLength <= bytes.length ? declaredLength : bytes.length;
		var offset = 12;
		var jsonChunk:String = null;
		var binaryChunk:Bytes = null;

		while (offset + 8 <= totalLength)
		{
			var chunkLength = readUInt32LE(bytes, offset);
			var chunkType = readUInt32LE(bytes, offset + 4);
			var chunkOffset = offset + 8;
			if (chunkLength < 0 || chunkOffset + chunkLength > totalLength) break;

			switch (chunkType)
			{
				case GLB_CHUNK_JSON:
					jsonChunk = trimTrailingWhitespace(bytes.getString(chunkOffset, chunkLength));
				case GLB_CHUNK_BIN:
					if (binaryChunk == null) binaryChunk = bytes.sub(chunkOffset, chunkLength);
				default:
			}

			offset = chunkOffset + chunkLength;
		}

		if (jsonChunk == null || jsonChunk.length == 0) return model;

		var root:Dynamic = null;
		try
		{
			root = Json.parse(jsonChunk);
		}
		catch (_:Dynamic)
		{
			return model;
		}

		var context = new GltfParseContext(model, root, source, defaultTexture, color, binaryChunk, null, textureResolver);
		context.build();
		return model;
	}

	private static inline function readUInt32LE(bytes:Bytes, offset:Int):Int
	{
		return bytes.get(offset)
			| (bytes.get(offset + 1) << 8)
			| (bytes.get(offset + 2) << 16)
			| (bytes.get(offset + 3) << 24);
	}

	private static function trimTrailingWhitespace(value:String):String
	{
		if (value == null || value.length == 0) return "";
		var end = value.length;
		while (end > 0)
		{
			var code = value.charCodeAt(end - 1);
			if (code > 32 && code != 0) break;
			end--;
		}
		return end == value.length ? value : value.substr(0, end);
	}
}

private class GltfParseContext
{
	private var accessors:Array<Dynamic>;
	private var buffers:Array<Dynamic>;
	private var bufferViews:Array<Dynamic>;
	private var colorBlue:Float;
	private var colorGreen:Float;
	private var colorRed:Float;
	private var defaultTexture:Texture;
	private var embeddedBinary:Bytes;
	private var images:Array<Dynamic>;
	private var materials:Array<Dynamic>;
	private var meshes:Array<Dynamic>;
	private var model:Model3D;
	private var nodes:Array<Dynamic>;
	private var nodeWorldMatrices:Array<GltfMatrix4> = [];
	private var resolvedBuffers:Array<Bytes> = [];
	private var resolvedImages:Array<Texture> = [];
	private var resolvedSkins:Array<GltfSkin> = [];
	private var resolvedTextures:Array<Texture> = [];
	private var root:Dynamic;
	private var scenes:Array<Dynamic>;
	private var skins:Array<Dynamic>;
	private var source:String;
	private var textureDefs:Array<Dynamic>;
	private var textureResolver:String->Texture;
	private var bufferResolver:String->Bytes;

	public function new(model:Model3D, root:Dynamic, source:String, defaultTexture:Texture, color:Int, embeddedBinary:Bytes, bufferResolver:String->Bytes,
			textureResolver:String->Texture)
	{
		this.model = model;
		this.root = root;
		this.source = source;
		this.defaultTexture = defaultTexture;
		this.embeddedBinary = embeddedBinary;
		this.bufferResolver = bufferResolver;
		this.textureResolver = textureResolver;
		accessors = readArray(field(root, "accessors"));
		buffers = readArray(field(root, "buffers"));
		bufferViews = readArray(field(root, "bufferViews"));
		images = readArray(field(root, "images"));
		materials = readArray(field(root, "materials"));
		meshes = readArray(field(root, "meshes"));
		nodes = readArray(field(root, "nodes"));
		scenes = readArray(field(root, "scenes"));
		skins = readArray(field(root, "skins"));
		textureDefs = readArray(field(root, "textures"));
		colorRed = ((color >> 16) & 0xFF) / 255.0;
		colorGreen = ((color >> 8) & 0xFF) / 255.0;
		colorBlue = (color & 0xFF) / 255.0;
	}

	public function build():Void
	{
		if (model == null || root == null) return;
		if (scenes.length == 0 && nodes.length == 0 && meshes.length == 0) return;

		var sceneIndex = readInt(field(root, "scene"), scenes.length > 0 ? 0 : -1);
		var identity = GltfMatrix4.identity();
		var rootNodeIndices = resolveRootNodeIndices(sceneIndex);

		if (rootNodeIndices.length > 0)
		{
			for (nodeIndex in rootNodeIndices)
			{
				cacheNodeWorld(readInt(nodeIndex, -1), identity);
			}
			for (nodeIndex in rootNodeIndices)
			{
				traverseNode(readInt(nodeIndex, -1));
			}
			return;
		}

		for (meshIndex in 0...meshes.length)
		{
			emitMeshPrimitives(meshIndex, identity, null, -1);
		}
	}

	private function resolveRootNodeIndices(sceneIndex:Int):Array<Int>
	{
		if (sceneIndex >= 0 && sceneIndex < scenes.length)
		{
			return [for (rawNodeIndex in readArray(field(scenes[sceneIndex], "nodes"))) readInt(rawNodeIndex, -1)];
		}

		if (nodes.length == 0) return [];

		var childFlags:Array<Bool> = [];
		for (nodeIndex in 0...nodes.length) childFlags.push(false);
		for (node in nodes)
		{
			for (rawChildIndex in readArray(field(node, "children")))
			{
				var childIndex = readInt(rawChildIndex, -1);
				if (childIndex >= 0 && childIndex < childFlags.length) childFlags[childIndex] = true;
			}
		}

		var roots:Array<Int> = [];
		for (nodeIndex in 0...nodes.length)
		{
			if (!childFlags[nodeIndex]) roots.push(nodeIndex);
		}
		return roots.length > 0 ? roots : [for (nodeIndex in 0...nodes.length) nodeIndex];
	}

	private function cacheNodeWorld(nodeIndex:Int, parentWorld:GltfMatrix4):Void
	{
		if (nodeIndex < 0 || nodeIndex >= nodes.length) return;

		var node = nodes[nodeIndex];
		var world = GltfMatrix4.multiply(parentWorld, readNodeMatrix(node));
		while (nodeWorldMatrices.length <= nodeIndex) nodeWorldMatrices.push(null);
		nodeWorldMatrices[nodeIndex] = world;

		for (rawChildIndex in readArray(field(node, "children")))
		{
			cacheNodeWorld(readInt(rawChildIndex, -1), world);
		}
	}

	private function traverseNode(nodeIndex:Int):Void
	{
		if (nodeIndex < 0 || nodeIndex >= nodes.length) return;

		var node = nodes[nodeIndex];
		var world = nodeIndex < nodeWorldMatrices.length && nodeWorldMatrices[nodeIndex] != null ? nodeWorldMatrices[nodeIndex] : readNodeMatrix(node);
		var nodeName = readString(field(node, "name"), null);

		var meshIndex = readInt(field(node, "mesh"), -1);
		var skinIndex = readInt(field(node, "skin"), -1);
		if (meshIndex >= 0) emitMeshPrimitives(meshIndex, world, nodeName, skinIndex);

		for (rawChildIndex in readArray(field(node, "children")))
		{
			traverseNode(readInt(rawChildIndex, -1));
		}
	}

	private function emitMeshPrimitives(meshIndex:Int, world:GltfMatrix4, nodeName:String, skinIndex:Int):Void
	{
		if (meshIndex < 0 || meshIndex >= meshes.length) return;

		var meshDef = meshes[meshIndex];
		var meshName = readString(field(meshDef, "name"), null);
		var primitiveIndex = 0;
		for (primitive in readArray(field(meshDef, "primitives")))
		{
			var mesh = buildPrimitiveMesh(primitive, world, skinIndex);
			if (mesh == null) continue;
			mesh.name = resolveMeshName(nodeName, meshName, primitiveIndex++);
			model.addMesh(mesh);
		}
	}

	private function buildPrimitiveMesh(primitive:Dynamic, world:GltfMatrix4, skinIndex:Int):Mesh3D
	{
		if (primitive == null) return null;
		var mode = readInt(field(primitive, "mode"), GltfModelParser.MODE_TRIANGLES);
		if (mode != GltfModelParser.MODE_TRIANGLES && mode != GltfModelParser.MODE_TRIANGLE_STRIP && mode != GltfModelParser.MODE_TRIANGLE_FAN) return null;

		var attributes = field(primitive, "attributes");
		if (attributes == null) return null;
		var positionAccessorIndex = readInt(field(attributes, "POSITION"), -1);
		if (positionAccessorIndex < 0 || positionAccessorIndex >= accessors.length) return null;

		var positionAccessor = new GltfAccessor(accessors[positionAccessorIndex], bufferViews, buffers, this);
		if (!positionAccessor.valid || positionAccessor.count <= 0 || positionAccessor.type != "VEC3") return null;
		if (positionAccessor.count > 65535) return null;

		var texCoordAccessorIndex = readInt(field(attributes, "TEXCOORD_0"), -1);
		var normalAccessorIndex = readInt(field(attributes, "NORMAL"), -1);
		var colorAccessorIndex = readInt(field(attributes, "COLOR_0"), -1);
		var jointsAccessorIndex = readInt(field(attributes, "JOINTS_0"), -1);
		var weightsAccessorIndex = readInt(field(attributes, "WEIGHTS_0"), -1);
		var texCoordAccessor = texCoordAccessorIndex >= 0 && texCoordAccessorIndex < accessors.length ? new GltfAccessor(accessors[texCoordAccessorIndex], bufferViews, buffers, this) : null;
		var normalAccessor = normalAccessorIndex >= 0 && normalAccessorIndex < accessors.length ? new GltfAccessor(accessors[normalAccessorIndex], bufferViews, buffers, this) : null;
		var colorAccessor = colorAccessorIndex >= 0 && colorAccessorIndex < accessors.length ? new GltfAccessor(accessors[colorAccessorIndex], bufferViews, buffers, this) : null;
		var jointsAccessor = jointsAccessorIndex >= 0 && jointsAccessorIndex < accessors.length ? new GltfAccessor(accessors[jointsAccessorIndex], bufferViews, buffers, this) : null;
		var weightsAccessor = weightsAccessorIndex >= 0 && weightsAccessorIndex < accessors.length ? new GltfAccessor(accessors[weightsAccessorIndex], bufferViews, buffers, this) : null;
		var skin = resolveSkin(skinIndex);

		var materialDef = resolveMaterial(field(primitive, "material"));
		var mesh = new Mesh3D(new VertexData(positionAccessor.count, Mesh3D.VERTEX_FORMAT), new IndexData(), new Material(defaultTexture));
		mesh.texture = resolveMaterialTexture(materialDef);
		if (mesh.texture == null) mesh.texture = defaultTexture;
		mesh.materialName = readString(field(materialDef, "name"), null);

		var factor = resolveBaseColorFactor(materialDef);
		var worldScaleAlpha = factor.alpha;
		if (worldScaleAlpha < 0.999) mesh.alpha = worldScaleAlpha;

		for (vertexID in 0...positionAccessor.count)
		{
			var position = positionAccessor.readVec3(vertexID);
			var skinnedPosition = position;
			if (skin != null
				&& jointsAccessor != null && jointsAccessor.valid && jointsAccessor.count > vertexID
				&& weightsAccessor != null && weightsAccessor.valid && weightsAccessor.count > vertexID)
			{
				skinnedPosition = skin.transformPoint(position.x, position.y, position.z, jointsAccessor.readInt4(vertexID), weightsAccessor.readFloat4(vertexID));
			}

			var transformedPosition = world.transformPoint(skinnedPosition.x, skinnedPosition.y, skinnedPosition.z);
			mesh.vertexData.setFloat3(vertexID, Mesh3D.POSITION_OFFSET, transformedPosition.x, transformedPosition.y, transformedPosition.z);

			if (texCoordAccessor != null && texCoordAccessor.valid && texCoordAccessor.count > vertexID)
			{
				var texCoord = texCoordAccessor.readVec2(vertexID);
				mesh.vertexData.setTexCoords(vertexID, texCoord.x, texCoord.y);
			}
			else
			{
				mesh.vertexData.setTexCoords(vertexID, 0.0, 0.0);
			}

			if (normalAccessor != null && normalAccessor.valid && normalAccessor.count > vertexID)
			{
				var normal = normalAccessor.readVec3(vertexID);
				var skinnedNormal = normal;
				if (skin != null
					&& jointsAccessor != null && jointsAccessor.valid && jointsAccessor.count > vertexID
					&& weightsAccessor != null && weightsAccessor.valid && weightsAccessor.count > vertexID)
				{
					skinnedNormal = skin.transformDirection(normal.x, normal.y, normal.z, jointsAccessor.readInt4(vertexID), weightsAccessor.readFloat4(vertexID));
				}

				var transformedNormal = world.transformDirection(skinnedNormal.x, skinnedNormal.y, skinnedNormal.z);
				mesh.vertexData.setFloat3(vertexID, Mesh3D.NORMAL_OFFSET, transformedNormal.x, transformedNormal.y, transformedNormal.z);
			}
			else
			{
				mesh.vertexData.setFloat3(vertexID, Mesh3D.NORMAL_OFFSET, 0.0, 0.0, 0.0);
			}

			var finalRed = colorRed * factor.red;
			var finalGreen = colorGreen * factor.green;
			var finalBlue = colorBlue * factor.blue;
			var finalAlpha = 1.0;
			if (colorAccessor != null && colorAccessor.valid && colorAccessor.count > vertexID)
			{
				var vertexColor = colorAccessor.readColor(vertexID);
				finalRed *= vertexColor.red;
				finalGreen *= vertexColor.green;
				finalBlue *= vertexColor.blue;
				finalAlpha *= vertexColor.alpha;
			}

			var colorOffset = mesh.vertexData.getVertexOffset(vertexID) + Mesh3D.COLOR_OFFSET;
			mesh.vertexData.rawData[colorOffset] = finalRed;
			mesh.vertexData.rawData[colorOffset + 1] = finalGreen;
			mesh.vertexData.rawData[colorOffset + 2] = finalBlue;
			mesh.vertexData.rawData[colorOffset + 3] = finalAlpha;
		}

		writePrimitiveIndices(mesh.indexData, primitive, positionAccessor.count, mode);
		mesh.setVertexDataChanged();
		mesh.setIndexDataChanged();
		return mesh.indexData.numIndices > 0 ? mesh : null;
	}

	private function resolveSkin(index:Int):GltfSkin
	{
		if (index < 0 || index >= skins.length) return null;
		while (resolvedSkins.length <= index) resolvedSkins.push(null);
		if (resolvedSkins[index] != null) return resolvedSkins[index];

		var skinDef = skins[index];
		var inverseBindAccessorIndex = readInt(field(skinDef, "inverseBindMatrices"), -1);
		var inverseBindAccessor = inverseBindAccessorIndex >= 0 && inverseBindAccessorIndex < accessors.length
			? new GltfAccessor(accessors[inverseBindAccessorIndex], bufferViews, buffers, this)
			: null;

		var jointMatrices:Array<GltfMatrix4> = [];
		var jointNodeIndices = readArray(field(skinDef, "joints"));
		for (jointIndex in 0...jointNodeIndices.length)
		{
			var jointNodeIndex = readInt(jointNodeIndices[jointIndex], -1);
			var jointWorld = jointNodeIndex >= 0 && jointNodeIndex < nodeWorldMatrices.length && nodeWorldMatrices[jointNodeIndex] != null
				? nodeWorldMatrices[jointNodeIndex]
				: GltfMatrix4.identity();
			var inverseBind = inverseBindAccessor != null && inverseBindAccessor.valid && inverseBindAccessor.type == "MAT4" && inverseBindAccessor.count > jointIndex
				? inverseBindAccessor.readMat4(jointIndex)
				: GltfMatrix4.identity();
			jointMatrices.push(GltfMatrix4.multiply(jointWorld, inverseBind));
		}

		var skin = new GltfSkin(jointMatrices);
		resolvedSkins[index] = skin;
		return skin;
	}

	private function writePrimitiveIndices(indexData:IndexData, primitive:Dynamic, vertexCount:Int, mode:Int):Void
	{
		var indicesAccessorIndex = readInt(field(primitive, "indices"), -1);
		var values:Array<Int> = [];

		if (indicesAccessorIndex >= 0 && indicesAccessorIndex < accessors.length)
		{
			var indicesAccessor = new GltfAccessor(accessors[indicesAccessorIndex], bufferViews, buffers, this);
			if (indicesAccessor.valid && indicesAccessor.type == "SCALAR")
			{
				for (indexID in 0...indicesAccessor.count)
				{
					values.push(indicesAccessor.readIndex(indexID));
				}
			}
		}
		else
		{
			for (vertexID in 0...vertexCount)
			{
				values.push(vertexID);
			}
		}

		switch (mode)
		{
			case GltfModelParser.MODE_TRIANGLE_STRIP:
				for (indexID in 0...values.length - 2)
				{
					var i0 = values[indexID];
					var i1 = values[indexID + 1];
					var i2 = values[indexID + 2];
					if ((indexID & 1) == 0) indexData.addTriangle(i0, i1, i2); else indexData.addTriangle(i1, i0, i2);
				}

			case GltfModelParser.MODE_TRIANGLE_FAN:
				for (indexID in 1...values.length - 1)
				{
					indexData.addTriangle(values[0], values[indexID], values[indexID + 1]);
				}

			default:
				var triangleCount = Std.int(values.length / 3);
				for (triangleID in 0...triangleCount)
				{
					var base = triangleID * 3;
					indexData.addTriangle(values[base], values[base + 1], values[base + 2]);
				}
		}
	}

	public function getBufferBytes(index:Int):Bytes
	{
		if (index < 0 || index >= buffers.length) return null;
		while (resolvedBuffers.length <= index) resolvedBuffers.push(null);
		if (resolvedBuffers[index] != null) return resolvedBuffers[index];

		var bufferDef = buffers[index];
		var uri = readString(field(bufferDef, "uri"), null);
		var bytes:Bytes = null;

		if (uri == null || uri.length == 0)
		{
			if (index == 0) bytes = embeddedBinary;
		}
		else if (StringTools.startsWith(uri, "data:"))
		{
			bytes = decodeDataUri(uri);
		}
		else if (bufferResolver != null)
		{
			bytes = bufferResolver(resolveReferencePath(uri));
		}

		resolvedBuffers[index] = bytes;
		return bytes;
	}

	private function resolveMaterial(rawIndex:Dynamic):Dynamic
	{
		var index = readInt(rawIndex, -1);
		return index >= 0 && index < materials.length ? materials[index] : null;
	}

	private function resolveMaterialTexture(materialDef:Dynamic):Texture
	{
		var textureIndex = -1;
		if (materialDef != null)
		{
			var pbr = field(materialDef, "pbrMetallicRoughness");
			if (pbr != null)
			{
				var baseColorTexture = field(pbr, "baseColorTexture");
				if (baseColorTexture != null)
				{
					textureIndex = readInt(field(baseColorTexture, "index"), -1);
				}
			}
		}

		if (textureIndex < 0 || textureIndex >= textureDefs.length) return defaultTexture;
		while (resolvedTextures.length <= textureIndex) resolvedTextures.push(null);
		if (resolvedTextures[textureIndex] != null) return resolvedTextures[textureIndex];

		var textureDef = textureDefs[textureIndex];
		var imageIndex = readInt(field(textureDef, "source"), -1);
		var texture = resolveImageTexture(imageIndex);
		resolvedTextures[textureIndex] = texture != null ? texture : defaultTexture;
		return resolvedTextures[textureIndex];
	}

	private function resolveImageTexture(imageIndex:Int):Texture
	{
		if (imageIndex < 0 || imageIndex >= images.length) return null;
		while (resolvedImages.length <= imageIndex) resolvedImages.push(null);
		if (resolvedImages[imageIndex] != null) return resolvedImages[imageIndex];

		var imageDef = images[imageIndex];
		var uri = readString(field(imageDef, "uri"), null);
		var texture:Texture = null;

		if (uri != null && uri.length > 0)
		{
			if (StringTools.startsWith(uri, "data:"))
			{
				texture = textureFromEncodedImageBytes(decodeDataUri(uri));
			}
			else if (textureResolver != null)
			{
				texture = textureResolver(resolveReferencePath(uri));
			}
		}
		else
		{
			var bufferViewIndex = readInt(field(imageDef, "bufferView"), -1);
			texture = bufferViewIndex >= 0 ? textureFromEncodedImageBytes(sliceBufferViewBytes(bufferViewIndex)) : null;
		}

		resolvedImages[imageIndex] = texture;
		return texture;
	}

	private function textureFromEncodedImageBytes(bytes:Bytes):Texture
	{
		if (bytes == null || bytes.length == 0) return null;
		try
		{
			var image = Image.fromBytes(bytes);
			if (image == null) return null;
			var bitmapData = BitmapData.fromImage(image, false);
			return bitmapData != null ? Texture.fromBitmapData(bitmapData) : null;
		}
		catch (_:Dynamic)
		{
			return null;
		}
	}

	private function sliceBufferViewBytes(bufferViewIndex:Int):Bytes
	{
		if (bufferViewIndex < 0 || bufferViewIndex >= bufferViews.length) return null;
		var bufferView = bufferViews[bufferViewIndex];
		var bufferBytes = getBufferBytes(readInt(field(bufferView, "buffer"), -1));
		if (bufferBytes == null) return null;

		var byteOffset = readInt(field(bufferView, "byteOffset"), 0);
		var byteLength = readInt(field(bufferView, "byteLength"), 0);
		if (byteOffset < 0 || byteLength <= 0 || byteOffset + byteLength > bufferBytes.length) return null;
		return bufferBytes.sub(byteOffset, byteLength);
	}

	private function resolveBaseColorFactor(materialDef:Dynamic):GltfColorFactor
	{
		// Without the tint, which the vertices get on top of this
		var result = new GltfColorFactor(1.0, 1.0, 1.0, 1.0);
		if (materialDef == null) return result;

		var pbr = field(materialDef, "pbrMetallicRoughness");
		var baseColorFactor = pbr != null ? readArray(field(pbr, "baseColorFactor")) : [];
		if (baseColorFactor.length > 0) result.red = readFloat(baseColorFactor[0], 1.0);
		if (baseColorFactor.length > 1) result.green = readFloat(baseColorFactor[1], 1.0);
		if (baseColorFactor.length > 2) result.blue = readFloat(baseColorFactor[2], 1.0);
		if (baseColorFactor.length > 3) result.alpha = readFloat(baseColorFactor[3], 1.0);
		return result;
	}

	private function resolveReferencePath(uri:String):String
	{
		if (uri == null || uri.length == 0) return uri;
		if (StringTools.startsWith(uri, "data:")) return uri;
		if (uri.indexOf("://") >= 0) return uri;
		if (isWindowsAbsolutePath(uri)) return uri;
		if (StringTools.startsWith(uri, "/") || StringTools.startsWith(uri, "\\")) return uri;

		var directory = source != null ? Path.directory(StringTools.replace(source, "\\", "/")) : null;
		if (directory == null || directory == "." || directory.length == 0) return uri;
		return StringTools.replace(Path.normalize(directory + "/" + uri), "\\", "/");
	}

	private static function resolveMeshName(nodeName:String, meshName:String, primitiveIndex:Int):String
	{
		var parts:Array<String> = [];
		if (nodeName != null && nodeName.length > 0) parts.push(nodeName);
		if (meshName != null && meshName.length > 0 && meshName != nodeName) parts.push(meshName);
		if (primitiveIndex > 0 || parts.length == 0) parts.push("primitive" + primitiveIndex);
		return parts.join(" ");
	}

	private static function readNodeMatrix(node:Dynamic):GltfMatrix4
	{
		if (node == null) return GltfMatrix4.identity();
		var matrixValues = readArray(field(node, "matrix"));
		if (matrixValues.length == 16)
		{
			return GltfMatrix4.fromArray(matrixValues);
		}

		var translation = readArray(field(node, "translation"));
		var rotation = readArray(field(node, "rotation"));
		var scale = readArray(field(node, "scale"));
		return GltfMatrix4.fromTrs(
			translation.length > 0 ? readFloat(translation[0], 0.0) : 0.0,
			translation.length > 1 ? readFloat(translation[1], 0.0) : 0.0,
			translation.length > 2 ? readFloat(translation[2], 0.0) : 0.0,
			rotation.length > 0 ? readFloat(rotation[0], 0.0) : 0.0,
			rotation.length > 1 ? readFloat(rotation[1], 0.0) : 0.0,
			rotation.length > 2 ? readFloat(rotation[2], 0.0) : 0.0,
			rotation.length > 3 ? readFloat(rotation[3], 1.0) : 1.0,
			scale.length > 0 ? readFloat(scale[0], 1.0) : 1.0,
			scale.length > 1 ? readFloat(scale[1], 1.0) : 1.0,
			scale.length > 2 ? readFloat(scale[2], 1.0) : 1.0
		);
	}

	private static function decodeDataUri(uri:String):Bytes
	{
		if (uri == null || uri.length == 0) return null;
		var commaIndex = uri.indexOf(",");
		if (commaIndex < 0) return null;
		var header = uri.substr(0, commaIndex);
		var payload = uri.substr(commaIndex + 1);
		if (header.indexOf(";base64") >= 0) return Base64.decode(payload);
		return Bytes.ofString(StringTools.urlDecode(payload));
	}

	private static inline function field(value:Dynamic, name:String):Dynamic
	{
		return value != null ? Reflect.field(value, name) : null;
	}

	public static function readArray(value:Dynamic):Array<Dynamic>
	{
		return value != null ? cast value : [];
	}

	private static function isWindowsAbsolutePath(value:String):Bool
	{
		if (value == null || value.length < 3) return false;
		var first = value.charCodeAt(0);
		var isLetter = (first >= "A".code && first <= "Z".code) || (first >= "a".code && first <= "z".code);
		if (!isLetter || value.charAt(1) != ":") return false;
		var slash = value.charAt(2);
		return slash == "/" || slash == "\\";
	}

	public static inline function readString(value:Dynamic, fallback:String):String
	{
		return value == null ? fallback : Std.string(value);
	}

	public static inline function readInt(value:Dynamic, fallback:Int):Int
	{
		return value == null ? fallback : Std.int(value);
	}

	public static inline function readFloat(value:Dynamic, fallback:Float):Float
	{
		if (value == null) return fallback;
		var parsed = Std.parseFloat(Std.string(value));
		return Math.isNaN(parsed) ? fallback : parsed;
	}
}

private class GltfAccessor
{
	public var byteOffset(default, null):Int;
	public var componentCount(default, null):Int;
	public var componentSize(default, null):Int;
	public var componentType(default, null):Int;
	public var count(default, null):Int;
	public var normalized(default, null):Bool;
	public var stride(default, null):Int;
	public var type(default, null):String;
	public var valid(default, null):Bool;

	private var bufferBytes:Bytes;
	private var baseOffset:Int;

	public function new(accessorDef:Dynamic, bufferViews:Array<Dynamic>, buffers:Array<Dynamic>, context:GltfParseContext)
	{
		type = accessorDef != null ? GltfParseContext.readString(Reflect.field(accessorDef, "type"), "SCALAR") : "SCALAR";
		count = accessorDef != null ? GltfParseContext.readInt(Reflect.field(accessorDef, "count"), 0) : 0;
		componentType = accessorDef != null ? GltfParseContext.readInt(Reflect.field(accessorDef, "componentType"), 0) : 0;
		normalized = accessorDef != null && Reflect.field(accessorDef, "normalized") == true;
		componentCount = resolveComponentCount(type);
		componentSize = resolveComponentSize(componentType);
		byteOffset = accessorDef != null ? GltfParseContext.readInt(Reflect.field(accessorDef, "byteOffset"), 0) : 0;
		stride = componentCount * componentSize;
		valid = false;

		var bufferViewIndex = accessorDef != null ? GltfParseContext.readInt(Reflect.field(accessorDef, "bufferView"), -1) : -1;
		if (bufferViewIndex < 0 || bufferViewIndex >= bufferViews.length || componentCount <= 0 || componentSize <= 0 || count <= 0) return;

		var bufferView = bufferViews[bufferViewIndex];
		bufferBytes = context.getBufferBytes(GltfParseContext.readInt(Reflect.field(bufferView, "buffer"), -1));
		if (bufferBytes == null) return;

		baseOffset = GltfParseContext.readInt(Reflect.field(bufferView, "byteOffset"), 0) + byteOffset;
		var byteStride = GltfParseContext.readInt(Reflect.field(bufferView, "byteStride"), 0);
		if (byteStride > 0) stride = byteStride;
		valid = baseOffset >= 0 && baseOffset + Math.max(0, count - 1) * stride + componentCount * componentSize <= bufferBytes.length;
	}

	public function readVec2(index:Int):Vector3D
	{
		return new Vector3D(readFloat(index, 0), readFloat(index, 1));
	}

	public function readVec3(index:Int):Vector3D
	{
		return new Vector3D(readFloat(index, 0), readFloat(index, 1), readFloat(index, 2));
	}

	public function readColor(index:Int):GltfColorFactor
	{
		var red = readFloat(index, 0);
		var green = componentCount > 1 ? readFloat(index, 1) : red;
		var blue = componentCount > 2 ? readFloat(index, 2) : red;
		var alpha = componentCount > 3 ? readFloat(index, 3) : 1.0;
		return new GltfColorFactor(red, green, blue, alpha);
	}

	public function readFloat4(index:Int):Array<Float>
	{
		return [
			readFloat(index, 0),
			componentCount > 1 ? readFloat(index, 1) : 0.0,
			componentCount > 2 ? readFloat(index, 2) : 0.0,
			componentCount > 3 ? readFloat(index, 3) : 0.0
		];
	}

	public function readInt4(index:Int):Array<Int>
	{
		return [
			readIntComponent(index, 0),
			componentCount > 1 ? readIntComponent(index, 1) : 0,
			componentCount > 2 ? readIntComponent(index, 2) : 0,
			componentCount > 3 ? readIntComponent(index, 3) : 0
		];
	}

	public function readMat4(index:Int):GltfMatrix4
	{
		var values:Array<Float> = [];
		for (component in 0...16)
		{
			values.push(readFloat(index, component));
		}
		return new GltfMatrix4(values);
	}

	public function readIndex(index:Int):Int
	{
		if (!valid || index < 0 || index >= count) return 0;
		return readIntComponent(index, 0);
	}

	private function readFloat(index:Int, component:Int):Float
	{
		if (!valid || index < 0 || index >= count || component < 0 || component >= componentCount) return 0.0;
		var offset = baseOffset + index * stride + component * componentSize;
		var value = switch (componentType)
		{
			case GltfModelParser.COMPONENT_FLOAT: readFloat32LE(bufferBytes, offset);
			case GltfModelParser.COMPONENT_UNSIGNED_BYTE: bufferBytes.get(offset);
			case GltfModelParser.COMPONENT_UNSIGNED_SHORT: readUInt16LE(bufferBytes, offset);
			case GltfModelParser.COMPONENT_UNSIGNED_INT: readUInt32LE(bufferBytes, offset);
			case GltfModelParser.COMPONENT_BYTE: readInt8(bufferBytes, offset);
			case GltfModelParser.COMPONENT_SHORT: readInt16LE(bufferBytes, offset);
			default: 0.0;
		};

		if (!normalized || componentType == GltfModelParser.COMPONENT_FLOAT) return value;
		return switch (componentType)
		{
			case GltfModelParser.COMPONENT_UNSIGNED_BYTE: value / 255.0;
			case GltfModelParser.COMPONENT_UNSIGNED_SHORT: value / 65535.0;
			case GltfModelParser.COMPONENT_UNSIGNED_INT: value / 4294967295.0;
			case GltfModelParser.COMPONENT_BYTE:
				var signed = value;
				signed < 0.0 ? Math.max(signed / 127.0, -1.0) : signed / 127.0;
			case GltfModelParser.COMPONENT_SHORT:
				var signed = value;
				signed < 0.0 ? Math.max(signed / 32767.0, -1.0) : signed / 32767.0;
			default: value;
		};
	}

	private function readIntComponent(index:Int, component:Int):Int
	{
		if (!valid || index < 0 || index >= count || component < 0 || component >= componentCount) return 0;
		var offset = baseOffset + index * stride + component * componentSize;
		return switch (componentType)
		{
			case GltfModelParser.COMPONENT_UNSIGNED_BYTE: bufferBytes.get(offset);
			case GltfModelParser.COMPONENT_UNSIGNED_SHORT: readUInt16LE(bufferBytes, offset);
			case GltfModelParser.COMPONENT_UNSIGNED_INT: readUInt32LE(bufferBytes, offset);
			case GltfModelParser.COMPONENT_BYTE: readInt8(bufferBytes, offset);
			case GltfModelParser.COMPONENT_SHORT: readInt16LE(bufferBytes, offset);
			default: Std.int(readFloat(index, component));
		};
	}

	private static inline function resolveComponentCount(type:String):Int
	{
		return switch (type)
		{
			case "SCALAR": 1;
			case "VEC2": 2;
			case "VEC3": 3;
			case "VEC4": 4;
			case "MAT4": 16;
			default: 0;
		};
	}

	private static inline function resolveComponentSize(componentType:Int):Int
	{
		return switch (componentType)
		{
			case GltfModelParser.COMPONENT_BYTE, GltfModelParser.COMPONENT_UNSIGNED_BYTE: 1;
			case GltfModelParser.COMPONENT_SHORT, GltfModelParser.COMPONENT_UNSIGNED_SHORT: 2;
			case GltfModelParser.COMPONENT_UNSIGNED_INT, GltfModelParser.COMPONENT_FLOAT: 4;
			default: 0;
		};
	}

	private static inline function readInt8(bytes:Bytes, offset:Int):Int
	{
		var value = bytes.get(offset);
		return value >= 0x80 ? value - 0x100 : value;
	}

	private static inline function readUInt16LE(bytes:Bytes, offset:Int):Int
	{
		return bytes.get(offset) | (bytes.get(offset + 1) << 8);
	}

	private static inline function readInt16LE(bytes:Bytes, offset:Int):Int
	{
		var value = readUInt16LE(bytes, offset);
		return value >= 0x8000 ? value - 0x10000 : value;
	}

	private static inline function readUInt32LE(bytes:Bytes, offset:Int):Int
	{
		return bytes.get(offset)
			| (bytes.get(offset + 1) << 8)
			| (bytes.get(offset + 2) << 16)
			| (bytes.get(offset + 3) << 24);
	}

	private static inline function readFloat32LE(bytes:Bytes, offset:Int):Float
	{
		return FPHelper.i32ToFloat(readUInt32LE(bytes, offset));
	}
}

private class GltfMatrix4
{
	public var raw(default, null):Array<Float>;

	public function new(?raw:Array<Float>)
	{
		this.raw = raw != null ? raw : [
			1.0, 0.0, 0.0, 0.0,
			0.0, 1.0, 0.0, 0.0,
			0.0, 0.0, 1.0, 0.0,
			0.0, 0.0, 0.0, 1.0
		];
	}

	public static function identity():GltfMatrix4
	{
		return new GltfMatrix4();
	}

	public static function fromArray(values:Array<Dynamic>):GltfMatrix4
	{
		var raw:Array<Float> = [];
		for (index in 0...16)
		{
			raw.push(index < values.length ? GltfParseContext.readFloat(values[index], index % 5 == 0 ? 1.0 : 0.0) : (index % 5 == 0 ? 1.0 : 0.0));
		}
		return new GltfMatrix4(raw);
	}

	public static function fromTrs(tx:Float, ty:Float, tz:Float, qx:Float, qy:Float, qz:Float, qw:Float, sx:Float, sy:Float, sz:Float):GltfMatrix4
	{
		var xx = qx * qx;
		var yy = qy * qy;
		var zz = qz * qz;
		var xy = qx * qy;
		var xz = qx * qz;
		var yz = qy * qz;
		var wx = qw * qx;
		var wy = qw * qy;
		var wz = qw * qz;

		return new GltfMatrix4([
			(1.0 - 2.0 * (yy + zz)) * sx,
			(2.0 * (xy + wz)) * sx,
			(2.0 * (xz - wy)) * sx,
			0.0,
			(2.0 * (xy - wz)) * sy,
			(1.0 - 2.0 * (xx + zz)) * sy,
			(2.0 * (yz + wx)) * sy,
			0.0,
			(2.0 * (xz + wy)) * sz,
			(2.0 * (yz - wx)) * sz,
			(1.0 - 2.0 * (xx + yy)) * sz,
			0.0,
			tx,
			ty,
			tz,
			1.0
		]);
	}

	public static function multiply(left:GltfMatrix4, right:GltfMatrix4):GltfMatrix4
	{
		if (left == null) return right != null ? right : identity();
		if (right == null) return left;
		var result:Array<Float> = [];
		for (column in 0...4)
		{
			for (row in 0...4)
			{
				var value = 0.0;
				for (index in 0...4)
				{
					value += left.raw[index * 4 + row] * right.raw[column * 4 + index];
				}
				result[column * 4 + row] = value;
			}
		}
		return new GltfMatrix4(result);
	}

	public function transformPoint(x:Float, y:Float, z:Float):Vector3D
	{
		return new Vector3D(
			raw[0] * x + raw[4] * y + raw[8] * z + raw[12],
			raw[1] * x + raw[5] * y + raw[9] * z + raw[13],
			raw[2] * x + raw[6] * y + raw[10] * z + raw[14]
		);
	}

	public function transformDirection(x:Float, y:Float, z:Float):Vector3D
	{
		var transformedX = raw[0] * x + raw[4] * y + raw[8] * z;
		var transformedY = raw[1] * x + raw[5] * y + raw[9] * z;
		var transformedZ = raw[2] * x + raw[6] * y + raw[10] * z;
		var length = Math.sqrt(transformedX * transformedX + transformedY * transformedY + transformedZ * transformedZ);
		if (length <= 0.000001) return new Vector3D();
		return new Vector3D(transformedX / length, transformedY / length, transformedZ / length);
	}
}

private class GltfSkin
{
	private var jointMatrices:Array<GltfMatrix4>;

	public function new(jointMatrices:Array<GltfMatrix4>)
	{
		this.jointMatrices = jointMatrices != null ? jointMatrices : [];
	}

	public function transformPoint(x:Float, y:Float, z:Float, joints:Array<Int>, weights:Array<Float>):Vector3D
	{
		var blendedX = 0.0;
		var blendedY = 0.0;
		var blendedZ = 0.0;
		var applied = false;

		for (component in 0...4)
		{
			var weight = component < weights.length ? weights[component] : 0.0;
			if (Math.abs(weight) <= 0.000001) continue;

			var jointIndex = component < joints.length ? joints[component] : -1;
			if (jointIndex < 0 || jointIndex >= jointMatrices.length) continue;

			var matrix = jointMatrices[jointIndex];
			blendedX += (matrix.raw[0] * x + matrix.raw[4] * y + matrix.raw[8] * z + matrix.raw[12]) * weight;
			blendedY += (matrix.raw[1] * x + matrix.raw[5] * y + matrix.raw[9] * z + matrix.raw[13]) * weight;
			blendedZ += (matrix.raw[2] * x + matrix.raw[6] * y + matrix.raw[10] * z + matrix.raw[14]) * weight;
			applied = true;
		}

		return applied ? new Vector3D(blendedX, blendedY, blendedZ) : new Vector3D(x, y, z);
	}

	public function transformDirection(x:Float, y:Float, z:Float, joints:Array<Int>, weights:Array<Float>):Vector3D
	{
		var blendedX = 0.0;
		var blendedY = 0.0;
		var blendedZ = 0.0;
		var applied = false;

		for (component in 0...4)
		{
			var weight = component < weights.length ? weights[component] : 0.0;
			if (Math.abs(weight) <= 0.000001) continue;

			var jointIndex = component < joints.length ? joints[component] : -1;
			if (jointIndex < 0 || jointIndex >= jointMatrices.length) continue;

			var matrix = jointMatrices[jointIndex];
			blendedX += (matrix.raw[0] * x + matrix.raw[4] * y + matrix.raw[8] * z) * weight;
			blendedY += (matrix.raw[1] * x + matrix.raw[5] * y + matrix.raw[9] * z) * weight;
			blendedZ += (matrix.raw[2] * x + matrix.raw[6] * y + matrix.raw[10] * z) * weight;
			applied = true;
		}

		if (!applied) return new Vector3D(x, y, z);

		var length = Math.sqrt(blendedX * blendedX + blendedY * blendedY + blendedZ * blendedZ);
		if (length <= 0.000001) return new Vector3D();
		return new Vector3D(blendedX / length, blendedY / length, blendedZ / length);
	}
}

private class GltfColorFactor
{
	public var alpha:Float;
	public var blue:Float;
	public var green:Float;
	public var red:Float;

	public function new(red:Float, green:Float, blue:Float, alpha:Float = 1.0)
	{
		this.red = red;
		this.green = green;
		this.blue = blue;
		this.alpha = alpha;
	}
}
