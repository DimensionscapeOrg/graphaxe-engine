package;

import gx.events.KeyboardEvent;
import gxe.game.GameApplication;
import gxe.input.InputManager;
import gxe.state.GameState;

/**
	Key edges between two input snapshots, and presses that switched states. Each case sends keys through the
	manager's own keyboard handlers, as the stage delivers them, and advances the engine one frame at a time.
	Run with `-cp tests -lib graphaxe-engine -main InputEdgeSmoke` on Neko.
**/
@:access(gxe.input.InputManager)
class InputEdgeSmoke
{
	static inline var ENTER = 13;
	static inline var FRAME = 1 / 60;

	static var checks = 0;
	static var failures:Array<String> = [];

	public static function main():Void
	{
		tapBetweenSnapshots();
		queuedSwitchKeepsItsPress();
		switchOutsideUpdateHidesThePress();
		popHidesThePressFromTheStateBelow();
		consumePressesHidesEarlierPresses();
		if (failures.length > 0) throw failures.join("\n");
		Sys.println('InputEdgeSmoke: $checks checks passed');
	}

	/** A key pressed and released between two updates still reads as pressed, released and tapped for one frame. */
	static function tapBetweenSnapshots():Void
	{
		var input = new InputManager();
		input.bindKeyAction("accept", ENTER);
		input.update(FRAME);
		tap(input);
		input.update(FRAME);
		check(input.wasKeyPressed(ENTER) && input.wasKeyReleased(ENTER) && !input.isKeyDown(ENTER), "tap: key pressed and released, not down");
		check(input.wasActionPressed("accept") && input.wasActionReleased("accept") && input.wasActionTapped("accept"), "tap: action pressed, released, tapped");
		input.update(FRAME);
		check(!input.wasActionPressed("accept") && !input.wasActionReleased("accept"), "tap: the edges last one frame");
		input.destroy();
	}

	/** The press that switches from inside an update is seen once, by the state that acted on it. */
	static function queuedSwitchKeepsItsPress():Void
	{
		var game = newGame();
		var next = new CountingState(null);
		var menu = new CountingState(next);
		game.engine.switchState(menu);
		frame(game);
		tap(game.engine.input);
		frame(game);
		check(menu.presses == 1, "queued switch: the menu saw its press");
		frame(game);
		check(next.updates > 0 && next.presses == 0, "queued switch: the next state did not see it");
		tap(game.engine.input);
		frame(game);
		check(next.presses == 1, "queued switch: a press after entering is seen");
		game.engine.destroy();
	}

	/**
		A switch made outside the state update (a button handler, a timer) applies at once; the press that caused it
		is latched by the next update, which the new state must not act on.
	**/
	static function switchOutsideUpdateHidesThePress():Void
	{
		var game = newGame();
		var menu = new CountingState(null);
		var next = new CountingState(null);
		game.engine.switchState(menu);
		frame(game);
		game.engine.input.onKeyDown(new KeyboardEvent(KeyboardEvent.KEY_DOWN, ENTER));
		game.engine.switchState(next);
		frame(game);
		check(next.updates == 1 && next.presses == 0, "outside switch: the next state did not see the press");
		check(next.downFrames == 1, "outside switch: the key still held reads as down");
		game.engine.input.onKeyUp(new KeyboardEvent(KeyboardEvent.KEY_UP, ENTER));
		frame(game);
		check(next.releases == 0, "outside switch: the release of an earlier press is hidden too");
		tap(game.engine.input);
		frame(game);
		check(next.presses == 1 && next.releases == 1, "outside switch: a press after entering is seen");
		game.engine.destroy();
	}

	/** Closing a pushed state with a press must not act again in the state below, which resumes. */
	static function popHidesThePressFromTheStateBelow():Void
	{
		var game = newGame();
		var menu = new CountingState(null);
		var dialog = new CountingState(null);
		game.engine.switchState(menu);
		game.engine.pushState(dialog);
		frame(game);
		game.engine.input.onKeyDown(new KeyboardEvent(KeyboardEvent.KEY_DOWN, ENTER));
		game.engine.popState();
		var before = menu.presses;
		frame(game);
		check(menu.presses == before, "pop: the resumed state did not see the press that closed the dialog");
		game.engine.destroy();
	}

	/** `consumePresses` hides presses made so far for every reader; later presses show. */
	static function consumePressesHidesEarlierPresses():Void
	{
		var input = new InputManager();
		input.update(FRAME);
		tap(input);
		input.consumePresses();
		input.update(FRAME);
		check(!input.wasKeyPressed(ENTER) && !input.wasKeyReleased(ENTER), "consume: earlier press hidden");
		tap(input);
		input.update(FRAME);
		check(input.wasKeyPressed(ENTER), "consume: a later press shows");
		input.destroy();
	}

	static function newGame():GameApplication
	{
		var game = new GameApplication(null, 64, 64);
		game.engine.input.bindKeyAction("accept", ENTER);
		return game;
	}

	static function frame(game:GameApplication):Void
	{
		game.engine.update(FRAME);
	}

	static function tap(input:InputManager):Void
	{
		input.onKeyDown(new KeyboardEvent(KeyboardEvent.KEY_DOWN, ENTER));
		input.onKeyUp(new KeyboardEvent(KeyboardEvent.KEY_UP, ENTER));
	}

	static function check(ok:Bool, label:String):Void
	{
		checks++;
		if (!ok) failures.push(label);
	}
}

/** Counts what it sees of "accept"; switches to `next` from its update when it sees a press. */
private class CountingState extends GameState
{
	public var presses = 0;
	public var releases = 0;
	public var downFrames = 0;
	public var updates = 0;

	var next:GameState;

	public function new(next:GameState)
	{
		super();
		this.next = next;
	}

	override public function update(delta:Float):Void
	{
		super.update(delta);
		updates++;
		var input = context.input;
		if (input.isActionDown("accept")) downFrames++;
		if (input.wasActionReleased("accept")) releases++;
		if (input.wasActionPressed("accept"))
		{
			presses++;
			if (next != null) context.switchState(next);
		}
	}
}
