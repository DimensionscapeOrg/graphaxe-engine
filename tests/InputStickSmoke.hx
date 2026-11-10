package;

import gx.events.GamepadEvent;
import gxe.input.InputButtonBinding;
import gxe.input.InputGamepadStick;
import gxe.input.InputHatDirection;
import gxe.input.InputManager;

/**
	Gamepad sticks bound as buttons: thresholds and hysteresis, edges from a flick between two updates, hold time,
	diagonals, the right stick, binding a stick already pushed, and gamepad filtering. Axis events go through the
	manager's own handler, as the stage delivers them. Run with `-cp tests -lib graphaxe-engine -main InputStickSmoke` on Neko.
**/
@:access(gxe.input.InputManager)
class InputStickSmoke
{
	static inline var FRAME = 1 / 60;

	static var checks = 0;
	static var failures:Array<String> = [];

	public static function main():Void
	{
		thresholdsAndHysteresis();
		aFlickBetweenUpdatesIsPressedAndReleased();
		holdTimeAndTheRightStick();
		diagonalsNeedBothComponents();
		bindingAStickAlreadyPushed();
		gamepadFilteringAndEquality();
		if (failures.length > 0) throw failures.join("\n");
		Sys.println('InputStickSmoke: $checks checks passed');
	}

	static function thresholdsAndHysteresis():Void
	{
		var input = new InputManager();
		input.bindGamepadStickAction("up", InputGamepadStick.LEFT, InputHatDirection.UP, 0.5, 0.35);
		input.update(FRAME);
		move(input, 0, 1, -0.3);
		input.update(FRAME);
		check(!input.isActionDown("up"), "below the press threshold: up");
		move(input, 0, 1, -0.6);
		input.update(FRAME);
		check(input.wasActionPressed("up") && input.isActionDown("up"), "past it: pressed");
		move(input, 0, 1, -0.4);
		input.update(FRAME);
		check(input.isActionDown("up") && !input.wasActionReleased("up"), "between the thresholds: still down");
		move(input, 0, 1, -0.2);
		input.update(FRAME);
		check(input.wasActionReleased("up") && !input.isActionDown("up"), "below the release threshold: released");
		move(input, 0, 1, 0.8);
		input.update(FRAME);
		check(!input.isActionDown("up"), "pushed the other way: not up");
		input.destroy();
	}

	static function aFlickBetweenUpdatesIsPressedAndReleased():Void
	{
		var input = new InputManager();
		input.bindGamepadStickAction("down", InputGamepadStick.LEFT, InputHatDirection.DOWN);
		input.update(FRAME);
		move(input, 0, 1, 0.9);
		move(input, 0, 1, 0.0);
		input.update(FRAME);
		check(input.wasActionPressed("down") && input.wasActionReleased("down") && input.wasActionTapped("down"), "a flick: pressed, released, tapped");
		input.update(FRAME);
		check(!input.wasActionPressed("down"), "for one frame");
		input.destroy();
	}

	static function holdTimeAndTheRightStick():Void
	{
		var input = new InputManager();
		var right = input.bindGamepadStickAction("right", InputGamepadStick.RIGHT, InputHatDirection.RIGHT);
		input.update(FRAME);
		move(input, 0, 0, 0.9);
		input.update(FRAME);
		check(!input.isActionDown("right"), "the left stick's x is not the right stick");
		move(input, 0, 2, 0.9);
		for (_ in 0...30) input.update(FRAME);
		check(input.isActionDown("right"), "the right stick's x");
		check(Math.abs(input.getBindingHoldDuration(right) - 29 * FRAME) < FRAME, "held for 29 frames: " + input.getBindingHoldDuration(right));
		input.destroy();
	}

	static function diagonalsNeedBothComponents():Void
	{
		var input = new InputManager();
		input.bindGamepadStickAction("upRight", InputGamepadStick.LEFT, InputHatDirection.UP_RIGHT);
		input.update(FRAME);
		move(input, 0, 0, 0.7);
		input.update(FRAME);
		check(!input.isActionDown("upRight"), "right alone is not up-right");
		move(input, 0, 1, -0.7);
		input.update(FRAME);
		check(input.isActionDown("upRight"), "right and up is");
		input.destroy();
	}

	static function bindingAStickAlreadyPushed():Void
	{
		var input = new InputManager();
		input.update(FRAME);
		move(input, 0, 0, -0.9);
		input.bindGamepadStickAction("left", InputGamepadStick.LEFT, InputHatDirection.LEFT);
		input.update(FRAME);
		check(input.isActionDown("left"), "a stick pushed before it was bound reads as down");
		// A query of a binding never bound starts following its stick too
		var looser = InputButtonBinding.gamepadStick(InputGamepadStick.LEFT, InputHatDirection.LEFT, 0.95, 0.5);
		check(!input.isBindingDown(looser), "a threshold it has not reached");
		input.destroy();
	}

	static function gamepadFilteringAndEquality():Void
	{
		var input = new InputManager();
		input.bindAction("p2up", InputButtonBinding.gamepadStick(InputGamepadStick.LEFT, InputHatDirection.UP, 0.5, 0.35, 2));
		input.update(FRAME);
		move(input, 1, 1, -0.9);
		input.update(FRAME);
		check(!input.isActionDown("p2up"), "another gamepad's stick");
		move(input, 2, 1, -0.9);
		input.update(FRAME);
		check(input.isActionDown("p2up"), "its own gamepad's stick");
		var a = InputButtonBinding.gamepadStick(InputGamepadStick.LEFT, InputHatDirection.UP);
		check(a.matches(InputButtonBinding.gamepadStick(InputGamepadStick.LEFT, InputHatDirection.UP)), "equal bindings match");
		check(!a.matches(InputButtonBinding.gamepadStick(InputGamepadStick.LEFT, InputHatDirection.UP, 0.8)), "other thresholds do not");
		check(InputButtonBinding.gamepadStick(InputGamepadStick.LEFT, InputHatDirection.UP, 0.5, 0.9).releaseThreshold == 0.5,
			"a release threshold above the press one is lowered to it");
		input.destroy();
	}

	static function move(input:InputManager, gamepad:Int, axis:Int, value:Float):Void
	{
		input.onGamepadAxisMove(new GamepadEvent(GamepadEvent.AXIS_MOVE, gamepad, null, null, axis, -1, value));
	}

	static function check(ok:Bool, label:String):Void
	{
		checks++;
		if (!ok) failures.push(label);
	}
}
