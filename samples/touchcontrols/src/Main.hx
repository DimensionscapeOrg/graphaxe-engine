package;

import gx.display.Quad;
import gx.ui.Label;
import gx.ui.VirtualButton;
import gx.ui.VirtualDPad;
import gx.ui.VirtualStick;
import gxe.game.GameApplication;
import gxe.input.InputManager;
import gxe.state.GameState;
import lime.ui.KeyCode;

/**
 * On-screen controls: a D-pad and a stick move a square, one button makes it bigger while it is held, and another
 * changes its colour. They work by touch and with the mouse, and the arrow keys, W, A, S, D, J and K drive the same
 * actions: the program reads only actions and axes.
 */
class Main extends GameApplication
{
	public function new()
	{
		super(null, 960, 540);
		engine.switchState(new ControlsState());
	}
}

class ControlsState extends GameState
{
	static inline var WIDTH:Float = 960;
	static inline var HEIGHT:Float = 540;
	static inline var SPEED:Float = 260;
	static inline var SIZE:Float = 48;
	static final COLORS = [0xF4D35E, 0x7FD8BE, 0xEE6352, 0x8AB6F9];

	var square:Quad;
	var color:Int = 0;
	var centerX:Float = WIDTH * 0.5;
	var centerY:Float = HEIGHT * 0.5;

	override public function create():Void
	{
		contentRoot.addChild(new Quad(WIDTH, HEIGHT, 0x18222E));
		square = new Quad(SIZE, SIZE, COLORS[0]);
		contentRoot.addChild(square);

		var input = context.input;

		var dpad = new VirtualDPad();
		dpad.setSize(176, 176);
		dpad.x = 32;
		dpad.y = HEIGHT - 176 - 32;
		hudRoot.addChild(dpad);
		input.connectDPad(dpad, "pad");

		var stick = new VirtualStick();
		stick.x = 232;
		stick.y = HEIGHT - 144 - 48;
		hudRoot.addChild(stick);
		input.connectStick(stick, "stick");

		addButton("grow", WIDTH - 220, KeyCode.J);
		addButton("color", WIDTH - 116, KeyCode.K);

		// One set of actions, whatever drives them.
		bindMove(input, "moveX", "pad.x", "stick.x", KeyCode.LEFT, KeyCode.RIGHT, KeyCode.A, KeyCode.D);
		bindMove(input, "moveY", "pad.y", "stick.y", KeyCode.UP, KeyCode.DOWN, KeyCode.W, KeyCode.S);

		var help = new Label("Move with the D-pad, the stick or the arrow keys. The buttons, or J and K, grow the square and change its colour.");
		help.textFormat.color = 0xF2F5EA;
		help.textFormat.size = 18;
		help.x = 16;
		help.y = 12;
		hudRoot.addChild(help);
	}

	function addButton(action:String, x:Float, key:Int):Void
	{
		var button = new VirtualButton();
		button.setSize(84, 84);
		button.x = x;
		button.y = HEIGHT - 84 - 56;
		hudRoot.addChild(button);
		context.input.connectButton(button, action);
		context.input.bindVirtualAction(action, action);
		context.input.bindKeyAction(action, key);
	}

	static function bindMove(input:InputManager, axis:String, pad:String, stick:String, negativeKey:Int, positiveKey:Int, negativeAlt:Int,
			positiveAlt:Int):Void
	{
		input.bindVirtualAxis(axis, pad);
		input.bindVirtualAxis(axis, stick);
		input.bindKeyAxis(axis, negativeKey, positiveKey);
		input.bindKeyAxis(axis, negativeAlt, positiveAlt);
	}

	override public function update(delta:Float):Void
	{
		super.update(delta);
		var input = context.input;
		centerX = clamp(centerX + input.getAxisClamped("moveX") * SPEED * delta, SIZE, WIDTH - SIZE);
		centerY = clamp(centerY + input.getAxisClamped("moveY") * SPEED * delta, SIZE, HEIGHT - SIZE);

		if (input.wasActionPressed("color"))
		{
			color = (color + 1) % COLORS.length;
			square.color = COLORS[color];
		}
		square.scaleX = square.scaleY = input.isActionDown("grow") ? 1.6 : 1.0;
		square.x = centerX - square.width * 0.5;
		square.y = centerY - square.height * 0.5;
	}

	static inline function clamp(value:Float, min:Float, max:Float):Float
	{
		return value < min ? min : (value > max ? max : value);
	}
}
