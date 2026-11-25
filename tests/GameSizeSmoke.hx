package;

import gx.display.Stage;
import gx.events.ResizeEvent;
import gxe.game.GameApplication;
import gxe.state.GameState;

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
		Sys.println("GameSizeSmoke: passed");
	}

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}
