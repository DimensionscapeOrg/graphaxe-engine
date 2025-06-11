package;

import lime.ui.KeyCode;
import gxe.input.InputAxisBinding;
import gxe.input.InputButtonBinding;
import gxe.input.InputHatDirection;
import gxe.input.InputMap;
import gxe.input.InputManager;
import gxe.input.InputPressType;

class InputSmoke
{
	public static function main():Void
	{
		var input = new InputManager();

		input.bindKeyAction("jump", KeyCode.SPACE);
		input.bindJoystickAction("jump", 0);
		input.bindJoystickHatAction("menuUp", 0, InputHatDirection.UP);
		input.bindGamepadAction("accept", 0);
		input.bindKeyAxis("moveX", KeyCode.A, KeyCode.D);
		input.bindJoystickAxis("lookX", 2, 1.0, 0.2);
		input.bindJoystickHatXAxis("menuX");
		input.bindMouseDeltaYAxis("lookY", -0.5);

		input.map.setActionBindings("pause", [InputButtonBinding.key(KeyCode.ESCAPE)]);
		input.map.setAxisBindings("moveY", [InputAxisBinding.buttons(InputButtonBinding.key(KeyCode.UP), InputButtonBinding.key(KeyCode.DOWN))]);

		if (input.map == null || !Std.isOfType(input.map, InputMap))
		{
			throw "Input map allocation failure.";
		}

		if (input.getActionBindings("jump").length != 2 || input.getActionBindings("pause").length != 1 || input.getAxisBindings("moveX").length != 1
			|| input.getAxisBindings("moveY").length != 1 || input.getAxisBindings("menuX").length != 1)
		{
			throw "Input mapping registration failure.";
		}

		if (input.matchesActionPress("jump", InputPressType.TAPPED) || input.isActionHeld("jump") || input.wasActionRepeated("jump")
			|| input.getActionHoldDuration("jump") != 0.0 || input.getAxis("moveX") != 0.0 || input.getAxisClamped("lookX") != 0.0
			|| input.getJoystickAxis(0) != 0.0 || input.getJoystickHatPosition() != InputHatDirection.CENTER
			|| input.getJoystickHatXAxis() != 0.0 || input.getJoystickHatYAxis() != 0.0
			|| input.getConnectedGamepadIds().length != 0 || input.getConnectedJoystickIds().length != 0)
		{
			throw "Unexpected input default state.";
		}

		input.removeActionBinding("pause", InputButtonBinding.key(KeyCode.ESCAPE));
		input.clearAxisBindings("menuX");
		input.destroy();
	}
}
