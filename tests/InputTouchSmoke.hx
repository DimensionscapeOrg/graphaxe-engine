package;

import gx.display.Stage;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;
import gx.events.PointerProcessor;
import gx.ui.VirtualButton;
import gx.ui.VirtualDPad;
import gx.ui.VirtualStick;
import gxe.input.InputAxisBinding;
import gxe.input.InputButtonBinding;
import gxe.input.InputManager;
import lime.ui.KeyCode;

/**
	Touch reaching actions and axes: on-screen controls connected to an `InputManager`, driven by touches through a
	`PointerProcessor` as the stage delivers them, several at once; virtual buttons and axes set by code; actions
	pressed by code; and virtual bindings' equality. Run with `-cp tests -lib graphaxe-engine -main InputTouchSmoke`
	on Neko.

	A D-pad on the left, four buttons on the right.
**/
@:access(gxe.input.InputManager)
class InputTouchSmoke
{
	static inline var FRAME = 1 / 60;

	static var checks = 0;
	static var failures:Array<String> = [];

	public static function main():Void
	{
		moveAndPressTogether();
		holdingKeepsTheActionDown();
		aTapBetweenUpdatesIsSeen();
		stickAxesAndDirections();
		dpadAxes();
		codePressesVirtualButtonsAndActions();
		disconnectReleases();
		virtualBindingsCompareByName();
		touchAndKeysShareAnAction();
		if (failures.length > 0) throw failures.join("\n");
		Sys.println('InputTouchSmoke: $checks checks passed');
	}

	static function check(condition:Bool, label:String):Void
	{
		checks++;
		if (!condition) failures.push(label);
	}

	/** A stage 800 by 400 with a D-pad at (16, 240) (centre 88, 312) and buttons up, down, left, right. **/
	static function phone():Phone
	{
		var stage = new Stage(800, 400);
		var phone = new Phone(stage, new PointerProcessor(stage), new InputManager());
		phone.dpad.x = 16;
		phone.dpad.y = 240;
		stage.addChild(phone.dpad);
		var places = [[680, 200], [680, 320], [620, 260], [740, 260]];
		var names = ["buttonUp", "buttonDown", "buttonLeft", "buttonRight"];
		for (index in 0...4)
		{
			var button = new VirtualButton(false);
			button.setSize(56, 56);
			button.x = places[index][0];
			button.y = places[index][1];
			stage.addChild(button);
			phone.buttons.push(button);
			phone.input.connectButton(button, names[index]);
			phone.input.bindVirtualAction(names[index], names[index]);
		}
		phone.input.connectDPad(phone.dpad, "pad");
		phone.input.bindVirtualAction("moveUp", "pad.up");
		phone.input.bindVirtualAction("moveDown", "pad.down");
		phone.input.bindVirtualAction("moveLeft", "pad.left");
		phone.input.bindVirtualAction("moveRight", "pad.right");
		phone.input.update(FRAME);
		return phone;
	}

	static function moveAndPressTogether():Void
	{
		var p = phone();
		p.touch(1, PointerPhase.BEGAN, 88, 250);
		p.touch(2, PointerPhase.BEGAN, 708, 228);
		p.frame();
		check(p.input.wasActionPressed("moveUp") && p.input.isActionDown("moveUp"), "together: move up pressed");
		check(p.input.wasActionPressed("buttonUp") && p.input.isActionDown("buttonUp"), "together: button up pressed");
		check(!p.input.isActionDown("moveDown") && !p.input.isActionDown("buttonDown"), "together: nothing else");

		p.touch(1, PointerPhase.MOVED, 150, 315);
		p.touch(3, PointerPhase.BEGAN, 768, 288);
		p.frame();
		check(p.input.wasActionReleased("moveUp") && p.input.wasActionPressed("moveRight"), "thumb slid: up released, right pressed");
		check(p.input.isActionDown("buttonUp") && p.input.wasActionPressed("buttonRight"), "a third touch: two buttons held");

		p.touch(2, PointerPhase.ENDED, 708, 228);
		p.frame();
		check(p.input.wasActionReleased("buttonUp") && p.input.isActionDown("buttonRight") && p.input.isActionDown("moveRight"),
			"one button lifted, the rest held");

		p.touch(1, PointerPhase.ENDED, 150, 315);
		p.touch(3, PointerPhase.ENDED, 768, 288);
		p.frame();
		check(!p.input.isActionDown("moveRight") && !p.input.isActionDown("buttonRight"), "all lifted");
		p.dispose();
	}

	static function holdingKeepsTheActionDown():Void
	{
		var p = phone();
		p.touch(1, PointerPhase.BEGAN, 20, 312);
		p.frame();
		check(p.input.wasActionPressed("moveLeft"), "hold: pressed");
		for (_ in 0...40) p.frame();
		check(p.input.isActionDown("moveLeft") && !p.input.wasActionPressed("moveLeft"), "hold: still down, no new press");
		check(p.input.isActionHeld("moveLeft") && p.input.getActionHoldDuration("moveLeft") > 0.6, "hold: held past the threshold");
		p.touch(1, PointerPhase.MOVED, 400, 330);
		p.frame();
		check(p.input.isActionDown("moveRight") && !p.input.isActionDown("moveLeft"), "slid far right, beyond the pad");
		check(p.input.wasActionReleased("moveLeft") && !p.input.wasActionTapped("moveLeft"), "hold: a long hold is no tap");
		p.touch(1, PointerPhase.ENDED, 400, 330);
		p.frame();
		check(p.input.wasActionReleased("moveRight") && !p.input.isActionDown("moveRight"), "hold: released");
		p.dispose();
	}

	static function aTapBetweenUpdatesIsSeen():Void
	{
		var p = phone();
		p.touch(5, PointerPhase.BEGAN, 640, 288);
		p.processor.advanceTime(FRAME);
		p.touch(5, PointerPhase.ENDED, 640, 288);
		p.processor.advanceTime(FRAME);
		p.input.update(FRAME);
		check(p.input.wasActionPressed("buttonLeft") && p.input.wasActionReleased("buttonLeft") && p.input.wasActionTapped("buttonLeft"),
			"a tap shorter than a frame: pressed, released and tapped");
		check(!p.input.isActionDown("buttonLeft"), "a tap: not down after");
		p.dispose();
	}

	static function stickAxesAndDirections():Void
	{
		var p = phone();
		var stick = new VirtualStick(false);
		stick.x = 300;
		stick.y = 200;
		stick.deadZone = 0.0;
		p.stage.addChild(stick);
		// 144 across, knob 64: radius 40, centre (372, 272).
		p.input.connectStick(stick, "stick");
		p.input.bindVirtualAxis("moveX", "stick.x");
		p.input.bindVirtualAxis("moveY", "stick.y");
		p.input.bindVirtualAction("stickUp", "stick.up");

		p.touch(1, PointerPhase.BEGAN, 392, 272);
		p.touch(2, PointerPhase.BEGAN, 708, 348);
		p.frame();
		check(near(p.input.getAxis("moveX"), 0.5) && near(p.input.getAxis("moveY"), 0.0), "stick: half right");
		check(p.input.isActionDown("buttonDown"), "stick and button together");
		p.touch(1, PointerPhase.MOVED, 372, 252);
		p.frame();
		check(near(p.input.getAxis("moveY"), -0.5) && p.input.wasActionPressed("stickUp"), "stick: half up presses up");
		p.touch(1, PointerPhase.MOVED, 372, 256);
		p.frame();
		check(p.input.isActionDown("stickUp"), "stick: between thresholds, still up");
		p.touch(1, PointerPhase.MOVED, 372, 270);
		p.frame();
		check(!p.input.isActionDown("stickUp"), "stick: back below release, up released");
		p.touch(1, PointerPhase.ENDED, 372, 270);
		p.frame();
		check(p.input.getAxis("moveX") == 0.0 && p.input.getAxis("moveY") == 0.0, "stick: recentred");
		p.dispose();
	}

	static function dpadAxes():Void
	{
		var p = phone();
		p.input.bindVirtualAxis("walkX", "pad.x");
		p.input.bindVirtualAxis("walkY", "pad.y", 2.0);
		p.touch(1, PointerPhase.BEGAN, 88, 380);
		p.frame();
		check(p.input.getAxis("walkX") == 0.0 && p.input.getAxis("walkY") == 2.0, "pad axes: down, scaled");
		p.dpad.diagonals = true;
		p.touch(1, PointerPhase.MOVED, 30, 254);
		p.frame();
		check(p.input.getAxis("walkX") == -1.0 && p.input.getAxis("walkY") == -2.0 && p.input.isActionDown("moveUp")
			&& p.input.isActionDown("moveLeft"), "pad: diagonal presses both");
		p.dispose();
	}

	static function codePressesVirtualButtonsAndActions():Void
	{
		var input = new InputManager();
		input.bindVirtualAction("jump", "jumpButton");
		input.bindAxis("turn", InputAxisBinding.virtual("wheel", -1.0));
		input.update(FRAME);
		input.pressVirtual("jumpButton");
		input.setVirtualAxis("wheel", 0.25);
		input.update(FRAME);
		check(input.wasActionPressed("jump") && input.isVirtualDown("jumpButton"), "code: virtual press");
		check(input.getAxis("turn") == -0.25 && input.getVirtualAxis("wheel") == 0.25, "code: virtual axis, scaled");
		input.releaseVirtual("jumpButton");
		input.update(FRAME);
		check(input.wasActionReleased("jump") && input.wasActionTapped("jump"), "code: virtual release and tap");

		input.pressAction("menu");
		input.update(FRAME);
		check(input.wasActionPressed("menu") && input.isActionDown("menu"), "code: action pressed without a binding");
		for (_ in 0...40) input.update(FRAME);
		check(input.isActionHeld("menu") && input.getActionHoldDuration("menu") > 0.6, "code: action held");
		input.releaseAction("menu");
		input.update(FRAME);
		check(input.wasActionReleased("menu") && !input.isActionDown("menu"), "code: action released");
		check(input.getActionBindings("menu").length == 0, "code: pressing adds no binding");

		input.pressAction("menu");
		input.consumePresses();
		input.update(FRAME);
		check(input.isActionDown("menu") && !input.wasActionPressed("menu"), "code: consumePresses hides the edge");
		input.destroy();
	}

	static function disconnectReleases():Void
	{
		var p = phone();
		p.touch(1, PointerPhase.BEGAN, 88, 250);
		p.frame();
		check(p.input.isActionDown("moveUp"), "disconnect: held before");
		check(p.input.disconnect(p.dpad), "disconnect: was connected");
		p.input.update(FRAME);
		check(!p.input.isActionDown("moveUp") && p.input.wasActionReleased("moveUp"), "disconnect: released");
		p.touch(1, PointerPhase.MOVED, 20, 312);
		p.frame();
		check(!p.input.isActionDown("moveLeft"), "disconnect: no longer follows");

		p.input.connectDPad(p.dpad, "pad");
		p.input.update(FRAME);
		check(p.input.isActionDown("moveLeft"), "reconnect: picks up what the pad holds");
		check(!p.input.disconnect(new VirtualDPad(false)), "disconnect: unknown control");
		p.dispose();
	}

	static function virtualBindingsCompareByName():Void
	{
		check(InputButtonBinding.virtual("a").matches(InputButtonBinding.virtual("a")), "binding: same name matches");
		check(!InputButtonBinding.virtual("a").matches(InputButtonBinding.virtual("b")), "binding: other name differs");
		check(!InputButtonBinding.virtual("a").matches(InputButtonBinding.key(KeyCode.A)), "binding: not a key");
		check(InputAxisBinding.virtual("x", 2.0).matches(InputAxisBinding.virtual("x", 2.0)), "axis binding: same");
		check(!InputAxisBinding.virtual("x").matches(InputAxisBinding.virtual("y")), "axis binding: other name");
		var input = new InputManager();
		input.bindVirtualAction("fire", "trigger");
		check(input.removeActionBinding("fire", InputButtonBinding.virtual("trigger")), "binding: removed by value");
		check(!input.isActionDown("fire") && !input.isVirtualDown("nothing") && input.getVirtualAxis("nothing") == 0.0, "unknown names");
		input.destroy();
	}

	static function touchAndKeysShareAnAction():Void
	{
		var p = phone();
		p.input.bindKeyAction("moveUp", KeyCode.UP);
		p.input.keyStates.markDown(KeyCode.UP, p.input.elapsedTime);
		p.frame();
		check(p.input.wasActionPressed("moveUp"), "key pressed");
		p.touch(1, PointerPhase.BEGAN, 88, 250);
		p.frame();
		check(p.input.isActionDown("moveUp"), "key and touch on one action");
		p.input.keyStates.markUp(KeyCode.UP, p.input.elapsedTime);
		p.frame();
		check(p.input.isActionDown("moveUp"), "key up, touch still holds it");
		p.touch(1, PointerPhase.ENDED, 88, 250);
		p.frame();
		check(!p.input.isActionDown("moveUp"), "both up");
		p.dispose();
	}

	static inline function near(a:Float, b:Float):Bool
	{
		return Math.abs(a - b) < 1e-6;
	}
}

@:access(gxe.input.InputManager)
private class Phone
{
	public var stage:Stage;
	public var processor:PointerProcessor;
	public var input:InputManager;
	public var dpad:VirtualDPad = new VirtualDPad(false);
	public var buttons:Array<VirtualButton> = [];

	public function new(stage:Stage, processor:PointerProcessor, input:InputManager)
	{
		this.stage = stage;
		this.processor = processor;
		this.input = input;
	}

	public function touch(id:Int, phase:PointerPhase, x:Float, y:Float):Void
	{
		processor.enqueue(id, phase, x, y, PointerDeviceType.TOUCH);
	}

	/** One frame: the stage delivers pointers, then the game reads input. **/
	public function frame():Void
	{
		processor.advanceTime(1 / 60);
		input.update(1 / 60);
	}

	public function dispose():Void
	{
		input.destroy();
		processor.dispose();
		stage.dispose();
	}
}
