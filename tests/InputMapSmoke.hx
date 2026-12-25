package;

import gx.display.Sprite;
import gx.events.KeyboardEvent;
import gxe.input.InputAxisBinding;
import gxe.input.InputButtonBinding;
import gxe.input.InputManager;
import gxe.input.InputMap;
import gxe.input.InputPressType;
import gxe.state.GameState;
import gxe.state.GameStateLayerType;

/**
	What an input map keeps of its bindings and makes of the keys, and the layers and services that a state keeps. Run with
	`-cp tests -lib graphaxe-engine -main InputMapSmoke` on Neko.
**/
@:access(gxe.input.InputManager)
class InputMapSmoke
{
	static inline var LEFT = 37;
	static inline var RIGHT = 39;
	static inline var A = 65;
	static inline var D = 68;
	static inline var FRAME = 1 / 64;

	public static function main():Void
	{
		bindings();
		keys();
		layers();
		services();
		Sys.println("InputMapSmoke: passed");
	}

	static function bindings():Void
	{
		var map = new InputMap();
		var jump = InputButtonBinding.key(32);
		var given = [jump, InputButtonBinding.mouse(0)];
		map.setActionBindings("jump", given);
		given.pop();
		check(map.getActionBindings("jump").length == 2, "a map keeps a list of its own");
		map.getActionBindings("jump").pop();
		check(map.getActionBindings("jump").length == 2, "and gives out copies");
		check(map.bindAction("jump", InputButtonBinding.gamepad(1)) != null && map.getActionBindings("jump").length == 3, "one more");
		check(map.removeActionBinding("jump", InputButtonBinding.key(32)), "one that is the same goes");
		check(!map.removeActionBinding("jump", InputButtonBinding.key(32)) && !map.removeActionBinding("run", jump) && !map.removeActionBinding("jump", null), "once");
		check(map.getActionBindings("jump").length == 2 && !map.getActionBindings("jump")[0].matches(jump), "and the others stay");
		map.setActionBindings("jump", []);
		check(map.getActionBindings("jump").length == 0, "none at all");
		map.setActionBindings("jump", [jump]);
		map.setActionBindings("jump", null);
		check(map.getActionBindings("jump").length == 0, "or null");
		for (name in [null, ""])
		{
			map.setActionBindings(name, [jump]);
			check(map.bindAction(name, jump) == jump && (name == null || map.getActionBindings(name).length == 0), "an action has a name");
		}

		var move = InputAxisBinding.keys(LEFT, RIGHT);
		map.setAxisBindings("move", [move, InputAxisBinding.keys(A, D)]);
		map.bindAxis("move", InputAxisBinding.gamepad(0));
		check(map.getAxisBindings("move").length == 3, "axes have several too");
		check(map.removeAxisBinding("move", InputAxisBinding.keys(LEFT, RIGHT)) && !map.removeAxisBinding("move", InputAxisBinding.keys(LEFT, RIGHT)), "remove an axis");
		check(!map.removeAxisBinding("look", move) && !map.removeAxisBinding("move", null) && map.getAxisBindings("move").length == 2, "that is there");
		map.setAxisBindings("move", []);
		check(map.getAxisBindings("move").length == 0, "no axis at all");
		for (name in [null, ""])
		{
			map.setAxisBindings(name, [move]);
			check(map.bindAxis(name, move) == move && (name == null || map.getAxisBindings(name).length == 0), "an axis has a name");
		}

		map.bindAction("jump", jump);
		map.bindAction("run", jump);
		map.bindAxis("move", move);
		map.bindAxis("look", move);
		map.clearActionBindings("jump");
		map.clearAxisBindings("move");
		check(map.getActionBindings("jump").length == 0 && map.getActionBindings("run").length == 1, "clear one action");
		check(map.getAxisBindings("move").length == 0 && map.getAxisBindings("look").length == 1, "clear one axis");
		map.clear();
		check(map.getActionBindings("run").length == 0 && map.getAxisBindings("look").length == 0, "clear all of them");
	}

	static function keys():Void
	{
		var input = new InputManager();
		var map = new InputMap();
		map.setAxisBindings("move", [InputAxisBinding.keys(LEFT, RIGHT), InputAxisBinding.keys(A, D, 0.5)]);
		map.setActionBindings("go", [InputButtonBinding.key(RIGHT), InputButtonBinding.key(D)]);
		check(map.getAxis(input, "move") == 0.0 && map.getAxis(input, "look") == 0.0 && map.getAxis(null, "move") == 0.0, "nothing is down");

		press(input, D);
		input.update(FRAME);
		check(map.getAxis(input, "move") == 0.5, "half as strong: " + map.getAxis(input, "move"));
		check(map.matchesActionPress(input, "go", InputPressType.PRESSED), "either key is the action");
		input.update(FRAME);
		press(input, RIGHT);
		input.update(FRAME);
		check(map.getAxis(input, "move") == 1.5 && map.getAxisClamped(input, "move") == 1.0, "they add up: " + map.getAxis(input, "move"));
		check(map.getActionHoldDuration(input, "go") == input.getBindingHoldDuration(InputButtonBinding.key(D))
			&& map.getActionHoldDuration(input, "go") > input.getBindingHoldDuration(InputButtonBinding.key(RIGHT)), "it is held as long as the first of them");
		check(!map.matchesActionPress(input, "stop", InputPressType.PRESSED) && !map.matchesActionPress(null, "go", InputPressType.PRESSED)
			&& map.getActionHoldDuration(input, "stop") == 0.0 && map.getActionHoldDuration(null, "go") == 0.0, "no such action");

		release(input, D);
		release(input, RIGHT);
		press(input, A);
		press(input, LEFT);
		input.update(FRAME);
		check(map.getAxis(input, "move") == -1.5 && map.getAxisClamped(input, "move") == -1.0, "the other way: " + map.getAxis(input, "move"));
		press(input, RIGHT);
		press(input, D);
		input.update(FRAME);
		check(map.getAxis(input, "move") == 0.0, "both ways: " + map.getAxis(input, "move"));
		input.destroy();
	}

	static function layers():Void
	{
		var state = new GameState();
		var back = state.createLayer(GameStateLayerType.CONTENT, "back");
		var front = state.createLayer(GameStateLayerType.CONTENT, "front");
		var between = state.createLayer(GameStateLayerType.CONTENT, "between", 1);
		var first = state.createLayer(GameStateLayerType.CONTENT, "first", -5);
		var last = state.createLayer(GameStateLayerType.CONTENT, "last", 50);
		var names = "first back between front last";
		check([for (layer in state.getLayers(GameStateLayerType.CONTENT)) layer.name].join(" ") == names, "layers are where they were asked for");
		var drawn = [for (index in 0...state.contentRoot.numChildren) state.contentRoot.getChildAt(index)];
		check([for (child in drawn) child.name].join(" ") == names, "and are drawn so");
		check(drawn.indexOf(back) == 1 && drawn.indexOf(between) == 2 && drawn.indexOf(front) == 3 && drawn[0] == first && drawn[4] == last, "those that were returned");
		state.getLayers(GameStateLayerType.CONTENT).pop();
		check(state.getLayers(GameStateLayerType.CONTENT).length == 5 && state.getLayers(GameStateLayerType.HUD).length == 0, "the list is a copy");
		check(state.createLayer(GameStateLayerType.HUD).parent == state.hudRoot, "each kind has its root");
		state.destroy();
	}

	static function services():Void
	{
		var state = new GameState();
		var kept = new CountedService();
		state.setService(CountedService, kept);
		check(state.removeService(CountedService) == kept && kept.destroyed == 0, "a service that is removed lives on");
		check(state.removeService(CountedService) == null, "and is gone");
		state.setService(CountedService, kept);
		check(state.removeService(CountedService, true) == kept && kept.destroyed == 1, "unless it is told to destroy it");
		state.setService(CountedService, kept);
		state.setService(Sprite, new Sprite());
		state.clearServices();
		check(kept.destroyed == 1 && state.getService(CountedService) == null, "clearing them is no different");
		state.setService(CountedService, kept);
		state.setService(Sprite, new Sprite());
		state.clearServices(true);
		check(kept.destroyed == 2 && state.getService(Sprite) == null, "also with one that has nothing to destroy");
		state.destroy();
	}

	static function press(input:InputManager, key:Int):Void
	{
		input.onKeyDown(new KeyboardEvent(KeyboardEvent.KEY_DOWN, key));
	}

	static function release(input:InputManager, key:Int):Void
	{
		input.onKeyUp(new KeyboardEvent(KeyboardEvent.KEY_UP, key));
	}

	static function check(condition:Bool, message:String):Void
	{
		if (!condition) throw "Expected: " + message;
	}
}

private class CountedService
{
	public var destroyed:Int = 0;

	public function new() {}

	@:keep public function destroy():Void
	{
		destroyed++;
	}
}
