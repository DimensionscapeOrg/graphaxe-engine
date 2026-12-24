package gxe.display3d;

import haxe.ds.StringMap;
import haxe.io.Bytes;
import gx.math.Vector3D;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.VertexData;
import gx.rendering.VertexDataFormat;
import gx.textures.Texture;
import gxe.display3d._internal.GltfModelParser;

/**
 * 3D model container that owns one or more renderable meshes.
 *
 * The built-in loaders are intentionally conservative and focused on static
 * content, which keeps the scene graph predictable and easy to document.
 *
 * They keep a file's coordinates. glTF is Y-up, and so is an OBJ file as most
 * tools write it, while the engine's 3D is Y-down (see `gxe.utils.Camera3DUtil`),
 * so such a model stands on its head until it is turned: `model.rotationX = Math.PI`.
 * That half turn also makes its front, which is +Z in glTF, face a camera at
 * negative Z.
 */
class Model3D extends DisplayObjectContainer3D
{
	/** Model data format. */
	public var format:ModelFormat;
	/** Material library names referenced by the source payload. */
	public var materialLibraries(default, null):Array<String>;
	/** Asset id, URL, or path for the model. */
	public var source:String;

	/**
	 * Creates an empty model container.
	 *
	 * @param source Optional asset id, path, or URL associated with the model.
	 * @param format Optional source format. Defaults to `ModelFormat.OBJ`.
	 */
	public function new(source:String = null, format:ModelFormat = null)
	{
		super();
		this.source = source;
		this.format = format != null ? format : ModelFormat.OBJ;
		materialLibraries = [];
	}

	/**
	 * Adds a renderable mesh to the model.
	 *
	 * @param mesh Mesh to add as a child.
	 * @return The mesh instance for chaining.
	 */
	public function addMesh(mesh:Mesh3D):Mesh3D
	{
		return cast addChild(mesh);
	}

	/**
	 * Returns the renderable meshes currently attached to the model.
	 *
	 * @return Snapshot array of attached `Mesh3D` children.
	 */
	public function getMeshes():Array<Mesh3D>
	{
		var meshes:Array<Mesh3D> = [];
		for (child in getChildren())
		{
			var mesh:Mesh3D = Std.downcast(child, Mesh3D);
			if (mesh != null) meshes.push(mesh);
		}
		return meshes;
	}

	/**
	 * Removes all attached meshes.
	 *
	 * @param disposeChildren When `true`, calls `dispose()` on each removed child.
	 */
	public function clearMeshes(disposeChildren:Bool = true):Void
	{
		var snapshot = getChildren();
		for (child in snapshot)
		{
			removeChild(child);
			if (disposeChildren && child != null) child.dispose();
		}
	}

	/**
	 * Applies a simple OBJ material library to the model's section meshes.
	 *
	 * This pass supports `newmtl`, `Kd`, `d`, `Tr`, `map_Kd`, and `map_d`.
	 *
	 * @param data Raw `.mtl` payload.
	 * @param textureResolver Optional callback used to resolve `map_Kd` texture paths.
	 */
	public function applyMtlString(data:String, ?textureResolver:String->Texture):Void
	{
		if (data == null || StringTools.trim(data).length == 0) return;

		var materials = parseMtlString(data);
		if (materials == null) return;

		for (mesh in getMeshes())
		{
			if (mesh == null || mesh.materialName == null || mesh.materialName.length == 0) continue;

			var definition = materials.get(mesh.materialName);
			if (definition == null) continue;

			applyMaterialDefinition(mesh, definition);

			if (textureResolver != null)
			{
				var texturePath = definition.diffuseMapPath != null && definition.diffuseMapPath.length > 0 ? definition.diffuseMapPath : definition.alphaMapPath;
				var texture = texturePath != null && texturePath.length > 0 ? textureResolver(texturePath) : null;
				if (texture != null) mesh.texture = texture;
			}
		}
	}

	/**
	 * Creates a model from a single mesh.
	 *
	 * @param mesh Mesh to wrap in a `Model3D`.
	 * @param source Optional asset id, path, or URL associated with the model.
	 * @param format Optional source format hint.
	 * @return New model containing the provided mesh when non-null.
	 */
	public static function fromMesh(mesh:Mesh3D, source:String = null, format:ModelFormat = null):Model3D
	{
		var model = new Model3D(source, format);
		if (mesh != null) model.addMesh(mesh);
		return model;
	}

	/**
	 * Parses a simple OBJ payload into a renderable model.
	 *
	 * This pass supports `o`, `g`, `usemtl`, `v`, `vt`, `vn`, and triangulated or
	 * fan-triangulated `f` records. Faces are split into separate `Mesh3D` children by
	 * object/group/material signature.
	 *
	 * Coordinates stay as they are in the file, which is usually Y-up: see `Model3D` for turning the model upright.
	 *
	 * @param data Raw OBJ text payload.
	 * @param texture Optional fallback texture applied to generated meshes.
	 * @param color Vertex tint applied to generated geometry.
	 * @param source Optional logical source label stored on the model.
	 * @return Parsed model containing one mesh per section signature.
	 */
	public static function fromObjString(data:String, ?texture:Texture, color:Int = 0xFFFFFF, source:String = "inline.obj"):Model3D
	{
		var model = new Model3D(source, ModelFormat.OBJ);
		if (data == null || StringTools.trim(data).length == 0) return model;

		var positions:Array<Vector3D> = [];
		var texCoords:Array<ObjTexCoord> = [];
		var normals:Array<Vector3D> = [];
		var sectionsBySignature = new StringMap<ObjSection>();
		var orderedSections:Array<ObjSection> = [];
		var currentObjectName:String = null;
		var currentGroupName:String = null;
		var currentMaterialName:String = null;

		for (rawLine in data.split("\n"))
		{
			var line = StringTools.trim(rawLine);
			if (line.length == 0 || StringTools.startsWith(line, "#")) continue;

			var parts = splitObjLine(line);
			if (parts.length == 0) continue;

			switch (parts[0])
			{
				case "v":
					if (parts.length >= 4)
					{
						positions.push(new Vector3D(parseObjFloat(parts[1]), parseObjFloat(parts[2]), parseObjFloat(parts[3])));
					}

				case "vt":
					if (parts.length >= 3)
					{
						texCoords.push(new ObjTexCoord(parseObjFloat(parts[1]), 1.0 - parseObjFloat(parts[2])));
					}

				case "vn":
					if (parts.length >= 4)
					{
						normals.push(new Vector3D(parseObjFloat(parts[1]), parseObjFloat(parts[2]), parseObjFloat(parts[3])));
					}

				case "o":
					currentObjectName = joinObjName(parts);

				case "g":
					currentGroupName = joinObjName(parts);

				case "usemtl":
					currentMaterialName = joinObjName(parts);

				case "mtllib":
					var materialLibrary = joinObjName(parts);
					if (materialLibrary != null && materialLibrary.length > 0 && model.materialLibraries.indexOf(materialLibrary) < 0)
					{
						model.materialLibraries.push(materialLibrary);
					}

				case "f":
					if (parts.length >= 4)
					{
						var section = resolveSection(sectionsBySignature, orderedSections, currentObjectName, currentGroupName, currentMaterialName, texture);
						var faceIndices:Array<Int> = [];
						for (index in 1...parts.length)
						{
							var vertexIndex = resolveFaceVertex(parts[index], positions, texCoords, normals, section.vertexLookup, section.vertexData, color);
							if (vertexIndex >= 0) faceIndices.push(vertexIndex);
						}

						for (triangleIndex in 1...faceIndices.length - 1)
						{
							section.indexData.addTriangle(faceIndices[0], faceIndices[triangleIndex], faceIndices[triangleIndex + 1]);
						}
					}

				default:
			}
		}

		for (section in orderedSections)
		{
			if (section.vertexData.numVertices > 0 && section.indexData.numIndices > 0)
			{
				section.mesh.setVertexDataChanged();
				section.mesh.setIndexDataChanged();
				model.addMesh(section.mesh);
			}
			else
			{
				section.mesh.dispose();
			}
		}

		return model;
	}

	/**
	 * Parses a static glTF JSON payload into one or more renderable meshes.
	 *
	 * This first pass supports static mesh primitives, scene-node transforms, materials with
	 * `pbrMetallicRoughness.baseColorFactor`, `baseColorTexture`, external or embedded buffers,
	 * and external or embedded images.
	 *
	 * Coordinates stay as they are in the file, which is Y-up: see `Model3D` for turning the model upright.
	 *
	 * @param data Raw glTF JSON payload.
	 * @param texture Optional fallback texture applied when the source does not resolve one.
	 * @param color Vertex tint applied to generated geometry.
	 * @param source Optional logical source label stored on the model.
	 * @param bufferResolver Optional callback used to resolve external buffer URIs.
	 * @param textureResolver Optional callback used to resolve external image URIs.
	 * @return Parsed model instance.
	 */
	public static function fromGltfString(data:String, ?texture:Texture, color:Int = 0xFFFFFF, source:String = "inline.gltf", ?bufferResolver:String->Bytes,
			?textureResolver:String->Texture):Model3D
	{
		return GltfModelParser.parseGltfString(data, texture, color, source, bufferResolver, textureResolver);
	}

	/**
	 * Parses a binary GLB payload into one or more renderable meshes.
	 *
	 * This first pass supports static meshes, the primary JSON and BIN chunks, and embedded images
	 * that can be decoded into core `Texture` instances.
	 *
	 * Coordinates stay as they are in the file, which is Y-up: see `Model3D` for turning the model upright.
	 *
	 * @param bytes Raw GLB byte payload.
	 * @param texture Optional fallback texture applied when the source does not resolve one.
	 * @param color Vertex tint applied to generated geometry.
	 * @param source Optional logical source label stored on the model.
	 * @param textureResolver Optional callback used to resolve external image URIs.
	 * @return Parsed model instance.
	 */
	public static function fromGlbBytes(bytes:Bytes, ?texture:Texture, color:Int = 0xFFFFFF, source:String = "inline.glb", ?textureResolver:String->Texture):Model3D
	{
		return GltfModelParser.parseGlbBytes(bytes, texture, color, source, textureResolver);
	}

	private static function resolveSection(sectionsBySignature:StringMap<ObjSection>, orderedSections:Array<ObjSection>, objectName:String, groupName:String, materialName:String,
			texture:Texture):ObjSection
	{
		var signature = buildSectionSignature(objectName, groupName, materialName);
		var section = sectionsBySignature.get(signature);
		if (section != null) return section;

		var mesh = new Mesh3D(new VertexData(0, Mesh3D.VERTEX_FORMAT), new IndexData(), new Material(texture));
		mesh.name = resolveSectionName(objectName, groupName, materialName);
		mesh.materialName = materialName;

		section = new ObjSection(signature, mesh, objectName, groupName, materialName);
		sectionsBySignature.set(signature, section);
		orderedSections.push(section);
		return section;
	}

	private static function buildSectionSignature(objectName:String, groupName:String, materialName:String):String
	{
		return (objectName != null ? objectName : "")
			+ "|"
			+ (groupName != null ? groupName : "")
			+ "|"
			+ (materialName != null ? materialName : "");
	}

	private static function resolveSectionName(objectName:String, groupName:String, materialName:String):String
	{
		var parts:Array<String> = [];
		if (objectName != null && objectName.length > 0) parts.push(objectName);
		if (groupName != null && groupName.length > 0 && groupName != objectName) parts.push(groupName);
		if (materialName != null && materialName.length > 0) parts.push("[" + materialName + "]");
		return parts.length > 0 ? parts.join(" ") : "mesh";
	}

	private static function resolveFaceVertex(token:String, positions:Array<Vector3D>, texCoords:Array<ObjTexCoord>, normals:Array<Vector3D>, vertexLookup:StringMap<Int>,
			vertexData:VertexData, color:Int):Int
	{
		if (token == null || token.length == 0) return -1;
		// A negative index counts back from the last one so far, so the same token is another vertex further on
		var relative = token.indexOf("-") >= 0;
		var cached = relative ? null : vertexLookup.get(token);
		if (cached != null) return cached;

		var segments = token.split("/");
		if (segments.length == 0 || segments[0] == null || segments[0].length == 0) return -1;

		var positionIndex = resolveObjIndex(Std.parseInt(segments[0]), positions.length);
		if (positionIndex < 0 || positionIndex >= positions.length) return -1;

		var texCoordIndex = -1;
		if (segments.length > 1 && segments[1] != null && segments[1].length > 0)
		{
			texCoordIndex = resolveObjIndex(Std.parseInt(segments[1]), texCoords.length);
		}

		var normalIndex = -1;
		if (segments.length > 2 && segments[2] != null && segments[2].length > 0)
		{
			normalIndex = resolveObjIndex(Std.parseInt(segments[2]), normals.length);
		}

		var key = token;
		if (relative)
		{
			key = (positionIndex + 1) + "/" + (texCoordIndex + 1) + "/" + (normalIndex + 1);
			cached = vertexLookup.get(key);
			if (cached != null) return cached;
		}

		var vertexIndex = vertexData.numVertices;
		vertexData.setNumVertices(vertexIndex + 1);

		var position = positions[positionIndex];
		vertexData.setFloat3(vertexIndex, Mesh3D.POSITION_OFFSET, position.x, position.y, position.z);

		if (texCoordIndex >= 0 && texCoordIndex < texCoords.length)
		{
			var texCoord = texCoords[texCoordIndex];
			vertexData.setTexCoords(vertexIndex, texCoord.u, texCoord.v);
		}
		else
		{
			vertexData.setTexCoords(vertexIndex, 0.0, 0.0);
		}

		vertexData.setColor(vertexIndex, color);
		vertexData.setAlpha(vertexIndex, 1.0);

		if (normalIndex >= 0 && normalIndex < normals.length)
		{
			var normal = normals[normalIndex];
			vertexData.setFloat3(vertexIndex, Mesh3D.NORMAL_OFFSET, normal.x, normal.y, normal.z);
		}
		else
		{
			vertexData.setFloat3(vertexIndex, Mesh3D.NORMAL_OFFSET, 0.0, 0.0, 0.0);
		}

		vertexLookup.set(key, vertexIndex);
		return vertexIndex;
	}

	private static inline function resolveObjIndex(rawIndex:Null<Int>, count:Int):Int
	{
		if (rawIndex == null || count <= 0) return -1;
		return rawIndex > 0 ? rawIndex - 1 : count + rawIndex;
	}

	private static inline function parseObjFloat(value:String):Float
	{
		var parsed = Std.parseFloat(value);
		return Math.isNaN(parsed) ? 0.0 : parsed;
	}

	private static function splitObjLine(line:String):Array<String>
	{
		var parts:Array<String> = [];
		for (token in line.split(" "))
		{
			if (token != null && token.length > 0) parts.push(token);
		}
		return parts;
	}

	private static function joinObjName(parts:Array<String>):String
	{
		if (parts == null || parts.length <= 1) return null;
		var values:Array<String> = [];
		for (index in 1...parts.length)
		{
			var value = parts[index];
			if (value != null && value.length > 0) values.push(value);
		}
		return values.length > 0 ? values.join(" ") : null;
	}

	private static function applyMaterialDefinition(mesh:Mesh3D, definition:ObjMaterialDefinition):Void
	{
		if (mesh == null || definition == null || mesh.vertexData == null || mesh.vertexData.numVertices == 0) return;

		var vertexData = mesh.vertexData;
		var color = vertexData.format.getAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		if (color == null || color.size < 4) return;
		var resolvedAlpha = resolveMaterialAlpha(definition);

		for (vertexID in 0...vertexData.numVertices)
		{
			var offset = vertexData.getVertexOffset(vertexID) + color.offset;
			vertexData.rawData[offset] = definition.red;
			vertexData.rawData[offset + 1] = definition.green;
			vertexData.rawData[offset + 2] = definition.blue;
			vertexData.rawData[offset + 3] = resolvedAlpha;
		}

		mesh.setVertexDataChanged();
	}

	private static inline function resolveMaterialAlpha(definition:ObjMaterialDefinition):Float
	{
		if (definition == null) return 1.0;
		if (definition.alphaMapPath != null && definition.alphaMapPath.length > 0 && definition.alpha <= 0.0)
		{
			// Some exporters encode cutout/alpha-map materials as `d 0` plus `map_d`.
			// Treat those as texture-driven alpha instead of fully invisible geometry.
			return 1.0;
		}
		return definition.alpha;
	}

	private static function parseMtlString(data:String):StringMap<ObjMaterialDefinition>
	{
		var materials = new StringMap<ObjMaterialDefinition>();
		var current:ObjMaterialDefinition = null;

		for (rawLine in data.split("\n"))
		{
			var line = StringTools.trim(rawLine);
			if (line.length == 0 || StringTools.startsWith(line, "#")) continue;

			var parts = splitObjLine(line);
			if (parts.length == 0) continue;

			switch (parts[0])
			{
				case "newmtl":
					var name = joinObjName(parts);
					if (name != null && name.length > 0)
					{
						current = new ObjMaterialDefinition(name);
						materials.set(name, current);
					}

				case "Kd":
					if (current != null && parts.length >= 4)
					{
						current.red = parseObjFloat(parts[1]);
						current.green = parseObjFloat(parts[2]);
						current.blue = parseObjFloat(parts[3]);
					}

				case "d":
					if (current != null && parts.length >= 2)
					{
						current.alpha = parseObjFloat(parts[1]);
					}

				case "Tr":
					if (current != null && parts.length >= 2)
					{
						current.alpha = 1.0 - parseObjFloat(parts[1]);
					}

				case "map_Kd":
					if (current != null)
					{
						current.diffuseMapPath = joinObjName(parts);
					}

				case "map_d":
					if (current != null)
					{
						current.alphaMapPath = joinObjName(parts);
					}

				default:
			}
		}

		return materials;
	}
}

private class ObjSection
{
	public var groupName(default, null):String;
	public var indexData(default, null):IndexData;
	public var materialName(default, null):String;
	public var mesh(default, null):Mesh3D;
	public var objectName(default, null):String;
	public var signature(default, null):String;
	public var vertexData(default, null):VertexData;
	public var vertexLookup(default, null):StringMap<Int>;

	public function new(signature:String, mesh:Mesh3D, objectName:String, groupName:String, materialName:String)
	{
		this.signature = signature;
		this.mesh = mesh;
		this.objectName = objectName;
		this.groupName = groupName;
		this.materialName = materialName;
		vertexData = mesh.vertexData;
		indexData = mesh.indexData;
		vertexLookup = new StringMap<Int>();
	}
}

private class ObjTexCoord
{
	public var u(default, null):Float;
	public var v(default, null):Float;

	public function new(u:Float, v:Float)
	{
		this.u = u;
		this.v = v;
	}
}

private class ObjMaterialDefinition
{
	public var alpha:Float = 1.0;
	public var alphaMapPath:String;
	public var blue:Float = 1.0;
	public var diffuseMapPath:String;
	public var green:Float = 1.0;
	public var name(default, null):String;
	public var red:Float = 1.0;

	public function new(name:String)
	{
		this.name = name;
	}
}
