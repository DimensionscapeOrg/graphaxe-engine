package;

import gx.display.Stage;
import gx.events.ResizeEvent;
import gxe.game.GameApplication;
import gxe.scene.GameScene;
import gxe.state.GameState;
import gxe.state.GameStateHost;
import gxe.state.transitions.GameStateTransition;

/**
	A game's size, and its camera's, is its stage's. A resize event tells the size of the view in the window, which in
	a scaled mode is another thing: taking that for the game's put a camera's middle off the screen. Run with
	`-cp tests -lib graphaxe-engine -main GameSizeSmoke` on Neko.
**/
class GameSizeSmoke
{
	public static function main():Void
	{
		var stage = new Stage(960, 540);
		var game = new GameApplication(null, 960, 540);
		stage.addChild(game);
		var state = new GameState();
		game.engine.switchState(state);
		check(game.gameWidth == 960 && state.camera2D.width == 960, "a game begins at its stage's size");

		// The window is twice as big, and the same stage is drawn twice the size
		stage.dispatchEvent(new ResizeEvent(1920, 1080, 1.0));
		check(game.gameWidth == 960 && game.gameHeight == 540, "a bigger view isn't a bigger game: " + game.gameWidth);
		check(state.camera2D.width == 960 && state.camera2D.height == 540, "nor a bigger camera: " + state.camera2D.width);

		// The stage itself grows
		stage.stageWidth = 1200;
		stage.dispatchEvent(new ResizeEvent(2400, 1080, 1.0));
		check(game.gameWidth == 1200 && state.camera2D.width == 1200, "a bigger stage is: " + game.gameWidth);

		game.autoResizeToStage = false;
		stage.stageWidth = 960;
		stage.dispatchEvent(new ResizeEvent(1920, 1080, 1.0));
		check(game.gameWidth == 1200, "unless the game keeps its own size");

		aGameOfItsOwnSize();
		aHostOnItsOwn();
		Sys.println("GameSizeSmoke: passed");
	}

	/** A game that doesn't follow its stage has one size for everything in it, whenever that is made. **/
	static function aGameOfItsOwnSize():Void
	{
		var stage = new Stage(960, 540);
		var game = new GameApplication(null, 320, 180);
		game.autoResizeToStage = false;
		var early = new SizedState();
		game.engine.switchState(early);
		check(early.sizes() == "320x180", "a state is told the game's size before the game is on a stage: " + early.sizes());
		check(early.sizeAtCreate == "320x180", "and its camera has it as it is made: " + early.sizeAtCreate);

		stage.addChild(game);
		check(early.sizes() == "320x180", "and keeps it when it is: " + early.sizes());

		var late = new SizedState();
		game.engine.switchState(late);
		check(late.sizes() == "320x180", "a state that comes later has it too: " + late.sizes());
		check(late.sizeAtCreate == "320x180", "also as it is made: " + late.sizeAtCreate);

		var scene = new SizedScene();
		late.setScene(scene);
		check(scene.size == "320x180", "and a scene: " + scene.size);

		var fade = new SizedTransition();
		game.engine.playTransition(fade);
		check(fade.size == "320x180", "and a transition: " + fade.size);

		game.setGameSize(400, 240);
		check(late.sizes() == "400x240" && fade.size == "400x240", "until the game changes it: " + late.sizes() + " " + fade.size);
		game.dispose();
	}

	/** A host without a game follows its stage, whose size isn't the resize event's either. **/
	static function aHostOnItsOwn():Void
	{
		var stage = new Stage(960, 540);
		var host = new GameStateHost();
		var state = new SizedState();
		host.switchState(state);
		check(state.size == null && state.context.width == 0.0, "nobody knows the size before there is a stage");
		stage.addChild(host);
		check(state.sizes() == "960x540", "a host has its stage's size: " + state.sizes());
		stage.dispatchEvent(new ResizeEvent(1920, 1080, 1.0));
		check(state.sizes() == "960x540", "and not that of the view in the window: " + state.sizes());

		host.autoResize = false;
		host.resize(320, 180);
		var late = new SizedState();
		host.switchState(late);
		check(late.sizes() == "320x180", "or the size that its owner gives it: " + late.sizes());
		host.dispose();
	}

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}

private class SizedState extends GameState
{
	/** What `resize` was told last. **/
	public var size:String;

	/** The camera's in `create`, where a game looks at it to lay things out. **/
	public var sizeAtCreate:String;

	override public function create():Void
	{
		sizeAtCreate = camera2D.width + "x" + camera2D.height;
	}

	/** That, if the camera and the context say the same. **/
	public function sizes():String
	{
		var camera = camera2D.width + "x" + camera2D.height;
		var known = context.width + "x" + context.height;
		return size == camera && size == known ? size : 'told $size, camera $camera, context $known';
	}

	override public function resize(width:Float, height:Float):Void
	{
		size = width + "x" + height;
	}
}

private class SizedScene extends GameScene
{
	public var size:String;

	override public function resize(width:Float, height:Float):Void
	{
		size = width + "x" + height;
	}
}

private class SizedTransition extends GameStateTransition
{
	public var size:String;

	override public function resize(width:Float, height:Float):Void
	{
		size = width + "x" + height;
	}
}
