package;

import haxe.io.Bytes;
import lime.ui.KeyCode;
import gx.display.Quad;
import gx.display.RenderView;
import gx.display.RenderViewMode;
import gx.display.Sprite;
import gx.display.TileMap;
import gxe.game.Engine;
import gxe.game.GameApplication;
import gxe.input.InputAxisBinding;
import gxe.input.InputButtonBinding;
import gxe.input.InputManager;
import gx.math.Point;
import gx.math.Rectangle;
import gx.math.Vector3D;
import gx.textures.Texture;
import gx.textures.Tileset;
import gxe.camera.Camera;
import gxe.camera.Camera2D;
import gxe.camera.Camera3D;
import gxe.utils.Camera3DUtil;
import gxe.utils.CameraEffects;
import gxe.camera.CameraFollow2D;
import gxe.camera.CameraFollowStyle2D;
import gxe.utils.CameraOrbit3D;
import gxe.BaseObject;
import gxe.GameObject;
import gxe.flags.Axes;
import gxe.flags.CollisionMask;
import gxe.flags.Direction;
import gxe.members.AngularMotion;
import gxe.members.Behavior;
import gxe.members.BodyState;
import gxe.members.CollisionState;
import gxe.members.DisplayState;
import gxe.members.LifeState;
import gxe.members.Member;
import gxe.members.Motion;
import gxe.members.State;
import gxe.physics.two.BodyType2D;
import gxe.physics.two.Material2D;
import gxe.path.AStar;
import gxe.path.Dijkstra;
import gxe.path.grid.TileGridGraph2D;
import gxe.path.nav.NavGraph3D;
import gxe.path.PathResult;
import gxe.physics.two.PhysicsBackendKind2D;
import gxe.physics.two.PhysicsFeature2D;
import gxe.physics.two.World2D;
import gxe.physics.two.WorldOptions2D;
import gxe.state.GameState;
import gxe.state.GameStateHost;
import gxe.state.GameStateLayerType;
import gxe.state.transitions.ColorFadeTransition;
import gxe.tile.TileCollisionUtil;
import gxe.tile.TileMapUtil;
import gxe.display3d.BillboardMode;
import gxe.display3d.Image3D;
import gxe.display3d.Mesh3D;
import gxe.display3d.Model3D;
import gxe.display3d.Sprite3D;
import gxe.display3d.Surface;
import gxe.display3d.View3D;
import gxe.display3d.light.DirectionalLight;
import gxe.display3d.light.PointLight;
import gxe.display3d.light.SpotLight;
import gxe.display3d.primitives.Box;
import gxe.display3d.primitives.Cube;
import gxe.display3d.primitives.Sphere;
import gxe.utils.ArrayUtil;
import gxe.utils.CleanupUtil;
import gxe.utils.ColorUtil;
import gxe.utils.CollisionUtil;
import gxe.utils.DisplayObject3DUtil;
import gxe.utils.MathUtil;
import gxe.utils.Mesh3DUtil;
import gxe.utils.Model3DUtil;
import gxe.utils.MotionUtil;
import gxe.utils.Random;
import gxe.utils.SortUtil;
import gxe.utils.StringUtil;
import gxe.utils.Vector3DUtil;
import gx.display.BitmapData;
import gx.utils.Color;
import gx.utils.BitmapDataUtil;
import gx.utils.GradientUtil;

private class SmokeBaseObject<T = Any> extends BaseObject<T>
{
	public function new()
	{
		super();
	}
}

private class SmokeActor extends GameObject<String>
{
	@:member public var body:BodyState;
	@:member public var motion:Motion;
	@:member public var angularMotion:AngularMotion;
	@:member public var collision:CollisionState;
	@:member public var life:LifeState;
	@:member public var displayState:DisplayState;
	@:display public var model:Model3D;

	public function new()
	{
		super();
	}
}

private class SmokeSpriteActor extends GameObject<String>
{
	@:member public var body:BodyState;
	@:member public var life:LifeState;
	@:member public var displayState:DisplayState;
	@:display public var quad:Quad = new Quad(1.0, 1.0, 0xFFFFFF);

	public function new()
	{
		super();
	}
}

@:shortcutSurface
private class SmokeFacadeActor extends GameObject
{
	@:member public var body:BodyState;
	@:member public var motion:Motion;
	@:member public var angularMotion:AngularMotion;
	@:member public var collision:CollisionState;
	@:member public var life:LifeState;
	@:member public var displayState:DisplayState;

	public function new()
	{
		super();
	}
}

private class SmokeObjectState extends State<Int>
{
	public function new()
	{
		super();
	}
}

private class SmokeBehavior extends Behavior
{
	public function new()
	{
		super();
	}
}

private class SmokeBehaviorExtra extends Behavior
{
	public function new()
	{
		super();
	}
}

private class SmokePhaseState extends State<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("state");
	}
}

private class SmokePhaseBehaviorA extends Behavior<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("behaviorA");
	}
}

private class SmokePhaseBehaviorB extends Behavior<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("behaviorB");
	}
}

private class SmokePhaseBehaviorC extends Behavior<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("behaviorC");
	}
}

private class SmokePhaseBehaviorD extends Behavior<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("behaviorD");
	}
}

private class SmokePhaseActor extends GameObject<Array<String>>
{
	@:member public var state:SmokePhaseState;
	@:member public var behaviorA:SmokePhaseBehaviorA;
	@:member public var behaviorB:SmokePhaseBehaviorB;
	@:member public var behaviorC:SmokePhaseBehaviorC;
	@:member public var behaviorD:SmokePhaseBehaviorD;

	public function new()
	{
		super();
	}
}

private class SmokeCameraTarget
{
	public var x:Float;
	public var y:Float;
	public var width:Float;
	public var height:Float;

	public function new(x:Float, y:Float, width:Float, height:Float)
	{
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
	}
}

private class SmokeState extends GameState
{
	public var createCount:Int = 0;
	public var enterCount:Int = 0;
	public var exitCount:Int = 0;
	public var pauseCount:Int = 0;
	public var resumeCount:Int = 0;
	public var updateCount:Int = 0;
	public var resizeCount:Int = 0;

	public function new()
	{
		super();
	}

	override public function create():Void
	{
		createCount++;
	}

	override public function enter(previous:GameState):Void
	{
		enterCount++;
	}

	override public function exit(next:GameState):Void
	{
		exitCount++;
	}

	override public function pause(coveredBy:GameState):Void
	{
		pauseCount++;
	}

	override public function resume(uncoveredBy:GameState):Void
	{
		resumeCount++;
	}

	override public function update(delta:Float):Void
	{
		updateCount++;
	}

	override public function resize(width:Float, height:Float):Void
	{
		resizeCount++;
	}

	public var hadContextOnDestroy:Bool = false;

	override public function destroy():Void
	{
		hadContextOnDestroy = context != null;
		super.destroy();
	}
}

private class SmokePlainService
{
	public function new() {}
}

private class SmokeStateService extends BaseObject
{
	public var label:String;

	public function new(label:String)
	{
		super();
		this.label = label;
	}
}

class Smoke
{
	public static function main():Void
	{
		objectsAndUtilities();
		tiles();
		tilePathfinding();
		navigationPathfinding();
		physics();
		cameras();
		stateHosts();
		stateServices();
		stateTransitions();
		gameEntryPoint();
		displayObjects3D();
	}

	static function objectsAndUtilities():Void
	{
		var baseObject = new SmokeBaseObject();
		baseObject.inner = "smoke";
		var typedBaseObject = new SmokeBaseObject<Int>();
		typedBaseObject.inner = 7;
		var gameObject = new SmokeActor();
		var spriteActor = new SmokeSpriteActor();
		gameObject.inner = "smoke";
		gameObject.body.setPosition(10.0, 20.0, 30.0);
		gameObject.motion.acceleration.x = 100.0;
		gameObject.angularMotion.angularAcceleration = 180.0;
		gameObject.body.setSize(32.0, 48.0, 12.0);
		gameObject.body.angle = 0.35;
		gameObject.collision.solid = true;
		gameObject.collision.markTouching(CollisionMask.LEFT);
		gameObject.kill();
		gameObject.revive();
		gameObject.visible = true;
		gameObject.alpha = 0.5;
		gameObject.update(0.5);
		gameObject.model.rotationX = 0.1;
		gameObject.model.rotationY = 0.2;
		gameObject.width = 32.0;
		gameObject.height = 48.0;
		gameObject.depth = 12.0;
		spriteActor.x = 15.0;
		spriteActor.y = 25.0;
		spriteActor.angle = 0.75;
		spriteActor.width = 20.0;
		spriteActor.height = 30.0;
		spriteActor.alpha = 0.6;
		spriteActor.visible = true;
		spriteActor.revive();
		spriteActor.update(0.5);

		var objectState = new SmokeObjectState();
		objectState.inner = 42;
		var behavior = new SmokeBehavior();
		behavior.inner = "behavior";
		var extraBehavior = new SmokeBehaviorExtra();
		extraBehavior.inner = "behavior2";
		var facadeObject = new SmokeFacadeActor();
		var phaseLog:Array<String> = [];
		var phaseActor = new SmokePhaseActor();
		phaseActor.inner = phaseLog;
		phaseActor.state.inner = phaseLog;
		phaseActor.behaviorA.inner = phaseLog;
		phaseActor.behaviorB.inner = phaseLog;
		phaseActor.behaviorC.inner = phaseLog;
		phaseActor.behaviorD.inner = phaseLog;
		phaseActor.update(0.016);
		var values = [1, 2, 3];
		ArrayUtil.swapAt(values, 0, 2);
		ArrayUtil.pushOrCreate(values, 4);
		var lastValue = ArrayUtil.last(values);
		var axes = Axes.fromString("xy");
		var direction = Direction.LEFT;
		var rng = new Random(1337);
		rng.shuffle(values);
		var randomInt = rng.int(1, 3);
		var randomBool = rng.bool(75.0);
		var randomPick = rng.pick(["a", "b", "c"]);
		var bounded = MathUtil.bound(12.0, 0.0, 10.0);
		var remapped = MathUtil.remapToRange(0.5, 0.0, 1.0, 10.0, 20.0);
		var angleDegrees = MathUtil.degreesFromOrigin(0.0, 1.0);
		var formattedTime = StringUtil.formatTime(62.34, true);
		var formattedBytes = StringUtil.formatBytes(123456789.0);
		var filteredDigits = StringUtil.filterDigits("A1B2C3");
		var titleCase = StringUtil.toTitleCase("a tale of two cities part ii");
		var snakeCase = StringUtil.toSnakeCase("Hello, Graphaxe Engine!");
		var velocity = MotionUtil.velocityFromDegrees(90.0, 10.0);
		var computedVelocity = MotionUtil.computeAxisVelocity(0.0, 20.0, 0.0, 5.0, 1.0);
		var hslColor = ColorUtil.fromHSL(210.0, 0.5, 0.5);
		var hsbColor = ColorUtil.fromHSB(45.0, 0.8, 1.0);
		var lightened = ColorUtil.lighten(Color.RED, 0.5);
		var gradient = ColorUtil.gradient(Color.BLACK, Color.WHITE, 3);
		var hexColor = ColorUtil.toWebString(hslColor);
		var collisionFlags = CollisionMask.fromBools(true, false, true, false);
		var collisionDegrees = collisionFlags.degrees;
		var collisionDescription = collisionFlags.toString();
		var collisionEntry = CollisionUtil.segmentRectEntry(new Rectangle(0.0, 0.0, 10.0, 10.0), new Point(-5.0, 5.0), new Point(5.0, 5.0));
		var pointInside = CollisionUtil.pointInCoordinates(2.0, 2.0, 0.0, 0.0, 10.0, 10.0);
		var destroyTarget = new SmokeBaseObject();
		CleanupUtil.destroy(destroyTarget);
		var parentSprite = new Sprite();
		var childSprite = new Sprite();
		parentSprite.addChild(childSprite);
		CleanupUtil.detachDisplayObject(childSprite);
		var bitmapData = BitmapDataUtil.createSolid(4, 4, Color.RED);
		var gradientBitmap = GradientUtil.createLinearBitmapData(4, 4, [Color.BLACK, Color.WHITE]);
		BitmapDataUtil.copyInto(bitmapData, gradientBitmap, null, new Point(0.0, 0.0), true);
		var sampledGradient = GradientUtil.createLinearArray(3, [Color.BLACK, Color.WHITE]);
		var disposableBitmap:BitmapData = new BitmapData(2, 2, true, 0xFFFFFFFF);
		CleanupUtil.dispose(disposableBitmap);
		var sorted = [10.0, 5.0, 20.0];
		sorted.sort(function(a, b) return SortUtil.compareNumbers(SortUtil.ASCENDING, a, b));
		if (lastValue == null || randomPick == null || formattedTime.length == 0 || formattedBytes.length == 0 || filteredDigits != "123" || titleCase.length == 0)
		{
			throw "Utility smoke failure.";
		}
		if (!randomBool && randomInt == 0 && bounded == remapped && angleDegrees == 0.0)
		{
			throw "Unexpected utility smoke state.";
		}
		if (velocity == null || computedVelocity != 5.0 || hslColor == 0 || hsbColor == 0 || lightened == 0 || gradient.length != 3 || hexColor.length != 7)
		{
			throw "Color/motion utility smoke failure.";
		}
		if (!axes.x || !axes.y || !direction.horizontal || direction.opposite() != Direction.RIGHT || direction.degrees != 180.0 || snakeCase != "hello_graphaxe_engine_"
			|| destroyTarget.destroyed != true || parentSprite.numChildren != 0 || sampledGradient.length != 3 || bitmapData.getPixel32(0, 0) == 0
			|| disposableBitmap.width != 0 || disposableBitmap.height != 0)
		{
			throw "Axes/direction/cleanup/bitmap utility smoke failure.";
		}
		if (!collisionFlags.left || collisionFlags.right || !collisionFlags.up || collisionDegrees != -135.0 || collisionEntry == null || !pointInside || collisionDescription.length == 0 || sorted[0] != 5.0)
		{
			throw "Collision/sort utility smoke failure.";
		}
		if (objectState.inner != 42 || !Std.isOfType(behavior, Member) || !Std.isOfType(extraBehavior, Member))
		{
			throw "Member naming smoke failure.";
		}
		// Motion applies acceleration to velocity before moving: 0.5 s at 100 takes x from 10 to 35 (velocity 50, moved 25),
		// as the angular motion turns the model before it's read
		if (gameObject.model.x != 35.0 || gameObject.model.y != 20.0 || gameObject.model.z != 30.0
			|| gameObject.model.rotationZ == 0.0
			|| gameObject.model.scaleX != 32.0 || gameObject.model.scaleY != 48.0 || gameObject.model.scaleZ != 12.0
			|| gameObject.model.alpha != 0.5 || !gameObject.model.visible
			|| spriteActor.quad.x != 15.0 || spriteActor.quad.y != 25.0
			|| spriteActor.quad.rotation != 0.75
			|| spriteActor.quad.width != 20.0 || spriteActor.quad.height != 30.0
			|| spriteActor.quad.alpha != 0.6 || !spriteActor.quad.visible)
		{
			throw "Resident display sync smoke failure.";
		}
		if (phaseLog.join(",") != "state,behaviorA,behaviorB,behaviorC,behaviorD")
		{
			throw "GameObject member ordering smoke failure.";
		}
		var explicitX = Reflect.getProperty(gameObject, "x");
		var explicitVelocity = Reflect.getProperty(gameObject, "velocity");
		var facadeX = Reflect.getProperty(facadeObject, "x");
		var facadeVelocity = Reflect.getProperty(facadeObject, "velocity");
		if (explicitX == null || facadeX == null || explicitVelocity != null || facadeVelocity == null)
		{
			throw "Shortcut-surface smoke failure.";
		}
	}

	static function tiles():Void
	{
		var tileTexture = Texture.fromColor(16, 16, Color.WHITE);
		var tileSet = Tileset.fromTextureGrid(tileTexture, 8, 8);
		var tileMap = new TileMap(8, 8, 4, 4);
		tileMap.x = 20.0;
		tileMap.y = 30.0;
		var collisionLayer = tileMap.addLayer("collision", tileSet);
		collisionLayer.setTile(1, 2, 0);
		collisionLayer.setTile(3, 2, 1);
		var tileCenterLocal = TileMapUtil.tileToLocalCenter(tileMap, 1, 2, collisionLayer);
		var tileCenterGlobal = TileMapUtil.tileToGlobalCenter(tileMap, 1, 2, collisionLayer);
		var tileRangeLocal = TileMapUtil.getTileRangeAtLocalRect(tileMap, new Rectangle(8.0, 16.0, 16.0, 8.0), collisionLayer);
		var tileRangeGlobal = TileMapUtil.getTileRangeAtGlobalRect(tileMap, new Rectangle(28.0, 46.0, 16.0, 8.0), collisionLayer);
		var localBoundsFromGlobal = TileMapUtil.globalRectToLocalBounds(tileMap, new Rectangle(28.0, 46.0, 16.0, 8.0));
		var solidTileAtPoint = TileCollisionUtil.pickSolidTileAtLocal(tileMap, 12.0, 20.0, collisionLayer);
		var solidTileAtPointGlobal = TileCollisionUtil.pickSolidTileAtGlobal(tileMap, 32.0, 50.0, collisionLayer);
		var solidTileInRect = TileCollisionUtil.findSolidTileInLocalRect(tileMap, new Rectangle(0.0, 0.0, 32.0, 32.0), collisionLayer);
		var solidPointOverlap = TileCollisionUtil.overlapsLocalPoint(tileMap, 12.0, 20.0, collisionLayer);
		var solidRectOverlap = TileCollisionUtil.overlapsGlobalRect(tileMap, new Rectangle(28.0, 46.0, 8.0, 8.0), collisionLayer);
		var customTileHit = TileCollisionUtil.findSolidTileInLocalRect(tileMap, new Rectangle(24.0, 16.0, 16.0, 8.0), collisionLayer, function(tileId:Int):Bool
		{
			return tileId == 1;
		});
		if (tileCenterLocal.x != 12.0 || tileCenterLocal.y != 20.0 || tileCenterGlobal.x != 32.0 || tileCenterGlobal.y != 50.0
			|| tileRangeLocal.x != 1.0 || tileRangeLocal.y != 2.0 || tileRangeLocal.width != 2.0 || tileRangeLocal.height != 1.0
			|| tileRangeGlobal.x != 1.0 || tileRangeGlobal.y != 2.0 || tileRangeGlobal.width != 2.0 || tileRangeGlobal.height != 1.0
			|| localBoundsFromGlobal.x != 8.0 || localBoundsFromGlobal.y != 16.0 || localBoundsFromGlobal.width != 16.0 || localBoundsFromGlobal.height != 8.0
			|| solidTileAtPoint == null || solidTileAtPoint.tileX != 1 || solidTileAtPoint.tileY != 2 || solidTileAtPoint.tileId != 0
			|| solidTileAtPointGlobal == null || solidTileAtPointGlobal.tileX != 1 || solidTileAtPointGlobal.tileY != 2
			|| solidTileInRect == null || solidTileInRect.tileX != 1 || solidTileInRect.tileY != 2
			|| !solidPointOverlap || !solidRectOverlap || customTileHit == null || customTileHit.tileX != 3 || customTileHit.tileId != 1)
		{
			throw "Tile utility smoke failure.";
		}
	}

	static function tilePathfinding():Void
	{
		var navTexture = Texture.fromColor(40, 40, Color.WHITE);
		var navTileSet = Tileset.fromTextureGrid(navTexture, 8, 8);
		var navTileMap = new TileMap(8, 8, 4, 4);
		var navLayer = navTileMap.addLayer("nav", navTileSet);
		navLayer.setTile(1, 1, 0);
		navLayer.setTile(1, 2, 0);
		navLayer.setTile(1, 3, 0);
		var tileGraph = new TileGridGraph2D(navTileMap, navLayer, 5, 5);
		var tileStart = tileGraph.toNodeId(0, 2);
		var tileGoal = tileGraph.toNodeId(4, 2);
		var tilePath = AStar.find(tileGraph, tileStart, tileGoal);
		var tilePathDijkstra = Dijkstra.find(tileGraph, tileStart, tileGoal);
		var tilePathCenter = tileGraph.getTileCenterLocal(tilePath.nodes[0]);
		if (!tilePath.found || !tilePathDijkstra.found || tilePath.nodes.length != 9 || tilePath.totalCost != 8.0
			|| tilePathDijkstra.totalCost != 8.0 || tileGraph.isTraversable(tileGraph.toNodeId(1, 2))
			|| tileGraph.getTileX(tileGoal) != 4 || tileGraph.getTileY(tileGoal) != 2
			|| tilePath.nodes[0] != tileStart || tilePath.nodes[tilePath.nodes.length - 1] != tileGoal
			|| tilePathCenter.x != 4.0 || tilePathCenter.y != 20.0)
		{
			throw "Tile pathfinding smoke failure.";
		}
	}

	static function navigationPathfinding():Void
	{
		var navGraph = new NavGraph3D();
		var nodeA = navGraph.addNode(0.0, 0.0, 0.0);
		var nodeB = navGraph.addNode(1.0, 0.0, 0.0);
		var nodeC = navGraph.addNode(2.0, 0.0, 0.0);
		var nodeD = navGraph.addNode(1.0, 1.0, 0.0);
		navGraph.connect(nodeA, nodeB);
		navGraph.connect(nodeB, nodeC);
		navGraph.connect(nodeA, nodeD, true, 5.0);
		navGraph.connect(nodeD, nodeC, true, 1.0);
		navGraph.setNodeEnabled(nodeD, false);
		var navPath = AStar.find(navGraph, nodeA, nodeC);
		var navPathDijkstra = Dijkstra.find(navGraph, nodeA, nodeC, new PathResult());
		var navPositions = navGraph.buildPathPositions(navPath.nodes);
		var nodeBPosition = navGraph.getNodePosition(nodeB);
		if (!navPath.found || !navPathDijkstra.found || navPath.totalCost != 2.0 || navPathDijkstra.totalCost != 2.0
			|| navPath.nodes.length != 3 || navPath.nodes[0] != nodeA || navPath.nodes[1] != nodeB || navPath.nodes[2] != nodeC
			|| navPositions.length != 3 || navPositions[2].x != 2.0 || nodeBPosition.x != 1.0 || nodeBPosition.y != 0.0
			|| navGraph.isTraversable(nodeD) || navGraph.estimateTraversalCost(nodeA, nodeC) != 2.0)
		{
			throw "3D pathfinding smoke failure.";
		}
	}

	static function physics():Void
	{
		var nativeBackendCompiled = false;
		#if (cpp && gxe_box2d_native)
		nativeBackendCompiled = true;
		#end

		var fallbackOptions = new WorldOptions2D();
		fallbackOptions.backend = PhysicsBackendKind2D.BOX2DHAXE;
		var fallbackWorld = new World2D(fallbackOptions);
		if (fallbackWorld.backendKind != PhysicsBackendKind2D.BOX2DHAXE || !fallbackWorld.isSupported(PhysicsFeature2D.CONTACT_EVENTS)
			|| !fallbackWorld.isSupported(PhysicsFeature2D.RAYCAST_CLOSEST) || !fallbackWorld.isSupported(PhysicsFeature2D.POINT_PICK)
			|| !fallbackWorld.isSupported(PhysicsFeature2D.OVERLAP_QUERY) || fallbackWorld.isSupported(PhysicsFeature2D.NATIVE_BACKEND))
		{
			throw "2D physics fallback backend smoke failure.";
		}
		fallbackWorld.destroy();

		var autoOptions = new WorldOptions2D();
		autoOptions.backend = PhysicsBackendKind2D.AUTO;
		autoOptions.setGravity(0.0, 0.0);
		var physicsWorld = new World2D(autoOptions);
		var expectedAutoBackend = nativeBackendCompiled ? PhysicsBackendKind2D.BOX2DNATIVE : PhysicsBackendKind2D.BOX2DHAXE;
		if (physicsWorld.backendKind != expectedAutoBackend)
		{
			throw "2D physics auto backend selection smoke failure.";
		}

		var explicitNativeSucceeded = true;
		var explicitNativeBackend:World2D = null;
		try
		{
			var nativeOptions = new WorldOptions2D();
			nativeOptions.backend = PhysicsBackendKind2D.BOX2DNATIVE;
			explicitNativeBackend = new World2D(nativeOptions);
		}
		catch (_:Dynamic)
		{
			explicitNativeSucceeded = false;
		}
		if ((nativeBackendCompiled && !explicitNativeSucceeded) || (!nativeBackendCompiled && explicitNativeSucceeded))
		{
			throw "2D physics explicit native backend selection smoke failure.";
		}
		if (explicitNativeBackend != null) explicitNativeBackend.destroy();

		var beginContacts = 0;
		var endContacts = 0;
		var hadContactPayload = false;
		physicsWorld.onBeginContact(function(contact)
		{
			beginContacts++;
			hadContactPayload = contact.world == physicsWorld && contact.shapeA != null && contact.shapeB != null;
		});
		physicsWorld.onEndContact(function(contact)
		{
			endContacts++;
		});

		var sensorBody = physicsWorld.createBody(BodyType2D.STATIC).setPosition(0.0, 0.0);
		var sensorShape = sensorBody.addBox(10.0, 10.0);
		sensorShape.sensor = true;
		sensorShape.categoryBits = 0x0002;
		sensorShape.maskBits = 0xFFFF;

		var dynamicMaterial = new Material2D(1.0, 0.2, 0.0);
		var dynamicBody = physicsWorld.createBody(BodyType2D.DYNAMIC).setPosition(0.0, 0.0);
		dynamicBody.gravityScale = 1.5;
		dynamicBody.linearDamping = 0.1;
		dynamicBody.angularDamping = 0.05;
		dynamicBody.angularVelocity = 0.25;
		dynamicBody.bullet = true;
		dynamicBody.fixedRotation = false;
		dynamicBody.sleepingAllowed = true;
		dynamicBody.awake = true;
		dynamicBody.enabled = true;
		var dynamicShape = dynamicBody.addCircle(1.0, 0.0, 0.0, dynamicMaterial);
		dynamicShape.categoryBits = 0x0004;
		dynamicShape.maskBits = 0xFFFF;
		dynamicShape.groupIndex = 0;

		var pickedBody = physicsWorld.pickBodyAt(0.0, 0.0);
		var pickedShape = physicsWorld.pickShapeAt(0.0, 0.0);
		var overlappingShapes = physicsWorld.queryAABB(-6.0, -6.0, 12.0, 12.0);
		var raycastHit = physicsWorld.raycastClosest(-20.0, 0.0, 20.0, 0.0);
		var initialMass = dynamicBody.mass;
		dynamicMaterial.density = 2.0;
		var updatedMass = dynamicBody.mass;
		dynamicBody.applyImpulseToCenter(1.0, 0.0);
		dynamicBody.applyForceToCenter(0.5, 0.0);
		dynamicBody.applyTorque(0.1);
		physicsWorld.step(1.0 / 60.0);
		dynamicBody.setPosition(20.0, 0.0);
		physicsWorld.step(1.0 / 60.0);
		var originShapesAfterMove = physicsWorld.queryAABB(-6.0, -6.0, 12.0, 12.0);
		var movedBodyPosition = dynamicBody.getPosition();
		var movedBodyVelocity = dynamicBody.getLinearVelocity();

		if (!physicsWorld.capabilities.circleShapes || !physicsWorld.capabilities.boxShapes
			|| !physicsWorld.isSupported(PhysicsFeature2D.CIRCLE_SHAPES)
			|| !physicsWorld.isSupported(PhysicsFeature2D.BOX_SHAPES)
			|| pickedBody == null || pickedShape == null
			|| overlappingShapes.length < 2 || raycastHit == null || raycastHit.shape == null
			|| beginContacts <= 0 || endContacts <= 0
			|| !hadContactPayload
			|| updatedMass <= initialMass || Math.abs(dynamicBody.gravityScale - 1.5) > 0.0001
			|| Math.abs(dynamicBody.linearDamping - 0.1) > 0.0001 || Math.abs(dynamicBody.angularDamping - 0.05) > 0.0001 || dynamicBody.angularVelocity == 0.0
			|| !dynamicBody.bullet || dynamicBody.fixedRotation || !dynamicBody.sleepingAllowed || !dynamicBody.awake || !dynamicBody.enabled
			|| dynamicBody.velocityX <= 0.0 || Math.abs(movedBodyPosition.x - 20.0) > 0.1 || movedBodyVelocity.x <= 0.0
			|| originShapesAfterMove.length != 1 || originShapesAfterMove[0] != sensorShape
			|| sensorShape.body != sensorBody || dynamicShape.body != dynamicBody)
		{
			throw "2D physics shared API smoke failure.";
		}
		physicsWorld.destroy();
	}

	static function cameras():Void
	{
		var camera2D = new Camera2D(16.0, 24.0, 320.0, 180.0, 2.0);
		var focusCamera = new Camera2D(0.0, 0.0, 320.0, 180.0, 2.0);
		focusCamera.focusOn(200.0, 120.0);
		camera2D.setScrollBounds(0.0, 500.0, 0.0, 400.0);
		camera2D.focusOn(200.0, 120.0);
		camera2D.scrollX = -50.0;
		camera2D.scrollY = 450.0;
		var camera2DRect = camera2D.getViewRect();
		var followCamera = new Camera2D(0.0, 0.0, 320.0, 180.0, 1.0);
		var followHelper = new CameraFollow2D(followCamera);
		var followTarget = new SmokeCameraTarget(320.0, 200.0, 32.0, 32.0);
		followHelper.follow(followTarget, CameraFollowStyle2D.TOPDOWN, 1.0);
		followHelper.snapToTarget();
		followTarget.x = 480.0;
		// TOPDOWN keeps a dead zone 80 square in the middle, from (120, 50), as Flixel's does: the camera moves no further than
		// brings the target's far edge onto the zone's, so 480 + 32 - 200 = 312 and 200 + 32 - 130 = 102
		followHelper.update(1.0 / 60.0);
		var effectsCamera = new Camera2D(10.0, 20.0, 320.0, 180.0, 1.0);
		var effects = new CameraEffects(effectsCamera);
		effects.sampleUnit = function() return 1.0;
		effects.flash(Color.WHITE, 0.5);
		effects.fade(Color.BLACK, 0.5, false);
		effects.shake(0.1, 0.5);
		effects.update(0.25);
		effects.stopFX();
		var camera3D = new Camera3D();
		camera3D.setPosition(0.0, 0.0, -520.0);
		camera3D.setRotation(0.1, 0.2, 0.3);
		camera3D.setScale(1.0, 1.0, 1.0);
		var lookCamera = new Camera3D();
		Camera3DUtil.lookAtPoint(lookCamera, new Vector3D(0.0, 0.0, -520.0), new Vector3D(0.0, 0.0, 720.0));
		var orbitCamera = new Camera3D();
		var orbit = new CameraOrbit3D(orbitCamera);
		orbit.setTarget(0.0, 0.0, 720.0);
		orbit.distance = 1240.0;
		orbit.setAngles(0.0, 0.0);
		orbit.apply();
		var legacyCamera = new Camera();
		legacyCamera.z = -520.0;
		if (focusCamera.scrollX != 40.0 || focusCamera.scrollY != 30.0 || focusCamera.viewX != 120.0 || focusCamera.viewY != 75.0
			|| camera2D.viewWidth != 160.0 || camera2D.viewHeight != 90.0 || camera2D.scrollX != 0.0 || camera2D.scrollY != 400.0
			|| camera2DRect.width != 160.0 || camera2DRect.height != 90.0 || camera2D.viewRight != camera2D.viewX + camera2D.viewWidth
			|| followCamera.scrollX != 312.0 || followCamera.scrollY != 102.0
			|| effectsCamera.x != 10.0 || effectsCamera.y != 20.0 || effects.flashAlpha != 0.0 || effects.fadeAlpha != 0.0 || effects.shakeOffset.x != 0.0 || effects.shakeOffset.y != 0.0
			|| lookCamera.rotationX != 0.0 || lookCamera.rotationY != 0.0
			|| orbitCamera.z != -520.0 || orbitCamera.rotationY != 0.0
			|| camera3D.rotationY != 0.2 || legacyCamera.z != -520.0)
		{
			throw "Camera smoke failure.";
		}
	}

	static function stateHosts():Void
	{
		var stateHost = new GameStateHost();
		var playState = new SmokeState();
		playState.obscuresBelow = true;
		playState.blocksBelowUpdate = true;
		playState.destroyOnExit = false;
		var playFxLayer = playState.createLayer(GameStateLayerType.OVERLAY, "fx");
		var pauseState = new SmokeState();
		pauseState.obscuresBelow = false;
		pauseState.blocksBelowUpdate = true;
		pauseState.destroyOnExit = false;
		stateHost.switchState(playState);
		stateHost.resize(320.0, 180.0);
		playState.camera2D.x = 12.0;
		playState.camera2D.y = 8.0;
		playState.camera2D.setScroll(100.0, 40.0);
		playState.camera2D.zoom = 2.0;
		playState.camera2D.angle = 15.0;
		stateHost.update(1.0 / 60.0);
		stateHost.pushState(pauseState);
		stateHost.update(1.0 / 60.0);
		stateHost.popState();
		stateHost.update(1.0 / 60.0);
		// The middle of the view is the scroll and half the viewport, whatever the zoom: 100 + 160 and 40 + 90
		if (stateHost.currentState != playState || stateHost.numStates != 1 || playState.createCount != 1 || playState.enterCount != 1
			|| playState.pauseCount != 1 || playState.resumeCount != 1 || playState.updateCount != 2 || playState.resizeCount != 1
			|| pauseState.createCount != 1 || pauseState.enterCount != 1 || pauseState.exitCount != 1 || pauseState.updateCount != 1
			|| pauseState.contentRoot.parent != null
			|| stateHost.underlayRoot != null || stateHost.hudRoot != null || stateHost.overlayRoot == null
			|| playState.contentRoot.parent != stateHost.contentRoot
			|| playState.overlayRoot.parent != stateHost.overlayRoot
			|| playFxLayer.parent != playState.overlayRoot
			|| playState.camera2D.width != 320.0 || playState.camera2D.height != 180.0
			|| playState.contentRoot.x != 172.0 || playState.contentRoot.y != 98.0
			|| playState.contentRoot.pivotX != 260.0 || playState.contentRoot.pivotY != 130.0
			|| playState.contentRoot.scaleX != 2.0 || playState.contentRoot.scaleY != 2.0)
		{
			throw "State system smoke failure.";
		}
	}

	static function stateServices():Void
	{
		var serviceHost = new GameStateHost();
		var serviceState = new SmokeState();
		var serviceOverlay = new SmokeState();
		serviceHost.switchState(serviceState);
		serviceHost.resize(320.0, 180.0);
		var stateService = new SmokeStateService("state");
		serviceState.context.setService(SmokeStateService, stateService);
		if (!serviceState.context.hasService(SmokeStateService) || serviceState.context.requireService(SmokeStateService) != stateService)
		{
			throw "State service registration smoke failure.";
		}
		serviceHost.update(1.0 / 60.0);
		serviceHost.pushState(serviceOverlay);
		serviceHost.update(1.0 / 60.0);
		serviceHost.popState();
		serviceHost.update(1.0 / 60.0);
		var removedService = serviceState.context.removeService(SmokeStateService);
		var destroyableService = new SmokeStateService("destroyable");
		serviceState.context.setService(SmokeStateService, destroyableService);
		serviceState.context.clearServices(true);
		if (removedService != stateService || serviceState.context.hasService(SmokeStateService) || !destroyableService.destroyed)
		{
			throw "State service cleanup smoke failure.";
		}
		// Any class is a service, with a destroy() or not
		var plainService = new SmokePlainService();
		serviceState.context.setService(SmokePlainService, plainService);
		var doomedService = serviceState.context.setService(SmokeStateService, new SmokeStateService("doomed"));
		if (serviceState.context.removeService(SmokePlainService, true) != plainService || serviceState.context.hasService(SmokePlainService)
			|| serviceState.context.removeService(SmokeStateService, true) != doomedService || !doomedService.destroyed)
		{
			throw "State service removal smoke failure.";
		}
	}

	static function stateTransitions():Void
	{
		var transitionHost = new GameStateHost();
		var stateA = new SmokeState();
		var stateB = new SmokeState();
		var fade = new ColorFadeTransition(0.5, Color.BLACK);
		transitionHost.switchState(stateA);
		transitionHost.resize(320.0, 180.0);
		transitionHost.update(1.0 / 60.0);
		transitionHost.transitionTo(stateB, fade);
		transitionHost.resize(320.0, 180.0);
		if (transitionHost.currentState != stateB || transitionHost.transition != fade || fade.overlay == null || fade.overlay.width != 320.0 || fade.overlay.height != 180.0
			|| fade.overlay.alpha != 1.0 || fade.root.parent != transitionHost.transitionRoot)
		{
			throw "State transition start smoke failure.";
		}
		transitionHost.update(0.25);
		var midAlpha = fade.overlay.alpha;
		transitionHost.update(0.25);
		if (midAlpha <= 0.0 || midAlpha >= 1.0 || transitionHost.transition != null || !fade.destroyed || fade.overlay != null
			|| transitionHost.transitionRoot.numChildren != 0 || stateB.contentRoot.parent != transitionHost.contentRoot)
		{
			throw "State transition completion smoke failure.";
		}
		// A replaced state is destroyed while it can still reach its context, then unlinked
		if (!stateA.hadContextOnDestroy || stateA.context != null || stateA.host != null)
		{
			throw "State destroy context smoke failure.";
		}
	}

	static function gameEntryPoint():Void
	{
		var entryEngine = new Engine();
		entryEngine.input.bindKeyAction("jump", KeyCode.SPACE);
		entryEngine.input.bindGamepadAction("jump", 0);
		entryEngine.input.bindAxis("moveX", InputAxisBinding.keys(KeyCode.LEFT, KeyCode.RIGHT));
		entryEngine.input.bindMouseDeltaXAxis("lookX", 0.1);
		entryEngine.input.bindMouseWheelYAxis("zoom", 0.05);
		var localInput = new InputManager();
		localInput.bindAction("pause", InputButtonBinding.key(KeyCode.ESCAPE));
		localInput.bindAxis("moveY", InputAxisBinding.buttons(InputButtonBinding.key(KeyCode.UP), InputButtonBinding.key(KeyCode.DOWN)));
		var gameApplication = new GameApplication(entryEngine, 320.0, 180.0);
		var shortGame = new GameApplication(null, 160.0, 90.0);
		var entryState = new SmokeState();
		entryEngine.switchState(entryState);
		gameApplication.setGameSize(400.0, 240.0);
		entryEngine.update(1.0 / 60.0);
		var entryScene3D = entryState.scene3D;
		if (entryEngine.application != gameApplication || gameApplication.engine != entryEngine || gameApplication.stage3D != gameApplication.view3D.stage3D
			|| gameApplication.stateHost.parent != gameApplication.gameStage || entryEngine.gameStage != gameApplication.gameStage
			|| entryEngine.view3D != gameApplication.view3D || entryEngine.stateHost != gameApplication.stateHost
			|| entryEngine.currentState != entryState || gameApplication.currentState != entryState
			|| entryEngine.camera2D != entryState.camera2D || gameApplication.camera2D != entryState.camera2D
			|| entryEngine.camera3D != entryState.camera3D || gameApplication.camera3D != entryState.camera3D
			|| gameApplication.input != entryEngine.input || entryState.context.input != entryEngine.input
			|| entryState.createCount != 1 || entryState.enterCount != 1 || entryState.updateCount != 1
			|| !entryEngine.input.getActionBindings("jump")[0].matches(InputButtonBinding.key(KeyCode.SPACE))
			|| entryEngine.input.getAxisBindings("moveX").length != 1 || localInput.getAxis("moveY") != 0.0 || localInput.isActionDown("pause")
			|| gameApplication.view3D.parent != gameApplication.stateHost
			|| gameApplication.stateHost.underlayRoot != null || gameApplication.stateHost.overlayRoot != null || gameApplication.stateHost.hudRoot != null
			|| gameApplication.stateHost.getChildIndex(gameApplication.stateHost.contentRoot) >= gameApplication.stateHost.getChildIndex(gameApplication.view3D)
			|| gameApplication.stateHost.getChildIndex(gameApplication.view3D) >= gameApplication.stateHost.getChildIndex(gameApplication.stateHost.transitionRoot)
			|| entryScene3D != entryState.scene3D || entryScene3D.parent != gameApplication.stage3D
			|| gameApplication.view3D.viewWidth != 400.0 || gameApplication.view3D.viewHeight != 240.0
			|| shortGame.view3D.viewWidth != 160.0 || shortGame.view3D.viewHeight != 90.0)
		{
			throw "Game entrypoint smoke failure.";
		}
		localInput.destroy();
		gameApplication.dispose();
		shortGame.dispose();
		if (!entryEngine.destroyed)
		{
			throw "Game entrypoint disposal smoke failure.";
		}
	}

	static function displayObjects3D():Void
	{
		var renderView = new RenderView(128.0, 128.0);
		renderView.renderViewMode = RenderViewMode.AUTO;

		var view3D = new View3D(256.0, 256.0);
		view3D.renderViewMode = RenderViewMode.DIRECT;
		view3D.stage3D.ambientLightIntensity = 0.2;
		view3D.add3DChild(new Mesh3D());
		view3D.add3DChild(new DirectionalLight());
		view3D.add3DChild(new PointLight(0x88CCFF, 1.0, 300.0));
		view3D.add3DChild(new SpotLight(0xFFCC88, 1.0, 400.0));
		var model = Model3D.fromObjString("
o smokeMesh
g front
usemtl hull
v -32 -32 0
v 32 -32 0
v 32 32 0
v -32 32 0
vt 0 0
vt 1 0
vt 1 1
vt 0 1
vn 0 0 1
f 1/1/1 2/2/1 3/3/1 4/4/1
		", Texture.fromColor(4, 4, 0xFFAA44));
		model.applyMtlString("
newmtl hull
Kd 0.4 0.8 1.0
d 0.75
		");
		var alphaMapModel = Model3D.fromObjString("
o alphaMesh
g front
usemtl cutout
v -16 -16 0
v 16 -16 0
v 16 16 0
vt 0 0
vt 1 0
vt 1 1
vn 0 0 1
f 1/1/1 2/2/1 3/3/1
		", Texture.fromColor(4, 4, 0xFFFFFF));
		alphaMapModel.applyMtlString("
newmtl cutout
Kd 1.0 1.0 1.0
d 0.0
map_Kd cutout.png
map_d cutout.png
		");
		var modelBoundsMin = new Vector3D();
		var modelBoundsMax = new Vector3D();
		var modelHadBounds = Model3DUtil.getGeometryBounds(model, modelBoundsMin, modelBoundsMax);
		Model3DUtil.centerGeometry(model, 0.1);
		Mesh3DUtil.translateGeometry(model.getMeshes()[0], new Vector3D(1.0, 2.0, 3.0));
		var direction3D = Vector3DUtil.direction(new Vector3D(0.0, 0.0, 0.0), new Vector3D(0.0, 4.0, 0.0));
		var light = new DirectionalLight();
		DisplayObject3DUtil.lookAtPoint(light, new Vector3D(-10.0, 5.0, 0.0), new Vector3D(0.0, 0.0, 0.0));
		var gltfModel = Model3D.fromGltfString('{"asset":{"version":"2.0"}}');
		var glbModel = Model3D.fromGlbBytes(Bytes.alloc(0));
		view3D.add3DChild(model);
		view3D.add3DChild(alphaMapModel);
		view3D.add3DChild(gltfModel);
		view3D.add3DChild(glbModel);
		view3D.add3DChild(new Sprite3D());
		view3D.add3DChild(new Box(40.0, 50.0, 60.0));
		view3D.add3DChild(new Cube(32.0));
		view3D.add3DChild(new Sphere(24.0, 8, 6));
		var image = new Image3D(Texture.fromColor(8, 8, 0x66CCFF), 64.0, 64.0);
		image.billboardMode = BillboardMode.FULL;
		view3D.add3DChild(image);
		view3D.add3DChild(new Surface(new Sprite(), 128.0, 128.0));
		view3D.add3DChild(light);
		var alphaMapMesh = alphaMapModel.getMeshes()[0];
		var alphaMapAlpha = alphaMapMesh != null && alphaMapMesh.vertexData != null ? alphaMapMesh.vertexData.getAlpha(0) : -1.0;
		if (!modelHadBounds || modelBoundsMin.x != -32.0 || modelBoundsMax.y != 32.0 || direction3D.y != 1.0 || alphaMapAlpha != 1.0
			|| light.rotationX == 0.0 && light.rotationY == 0.0)
		{
			throw "3D utility smoke failure.";
		}
	}
}
