package;

import gx.utils.Color;
import gxe.camera.Camera2D;
import gxe.flags.Axes;
import gxe.state.GameState;
import gxe.state.GameStateHost;
import gxe.state.transitions.ColorFadeTransition;
import gxe.utils.CameraEffects;

/**
	What a camera's flash, fade and shake and a state's fade show from frame to frame, and when they say that they are over.
	Run with `-cp tests -lib graphaxe-engine -main EffectsSmoke` on Neko.
**/
class EffectsSmoke
{
	public static function main():Void
	{
		flash();
		fade();
		shake();
		stateFade();
		Sys.println("EffectsSmoke: passed");
	}

	static function flash():Void
	{
		var effects = new CameraEffects();
		var completed = 0;
		effects.flash(Color.RED, 0.5, () -> completed++);
		check(effects.flashAlpha == 1.0 && effects.flashColor == Color.RED, "it begins at its brightest");
		effects.update(0.125);
		check(effects.flashAlpha == 0.75, "a quarter in: " + effects.flashAlpha);
		effects.flash(Color.BLUE, 5.0);
		check(effects.flashColor == Color.RED && effects.flashAlpha == 0.75, "another waits for it to be over");
		effects.update(0.25);
		check(completed == 0, "not over yet");
		effects.update(0.25);
		check(effects.flashAlpha == 0.0 && completed == 1, "over: " + effects.flashAlpha);
		effects.update(1.0);
		check(completed == 1, "which it says once");

		effects.flash(Color.RED, 0.5, () -> completed++);
		effects.flash(Color.BLUE, 1.0, true);
		effects.update(0.5);
		check(effects.flashColor == Color.BLUE && effects.flashAlpha == 0.5, "unless it is forced");
		effects.stopFlash().update(1.0);
		check(effects.flashAlpha == 0.0 && completed == 1, "one that is stopped doesn't say that it is over");
		effects.flash(Color.RED, 0.0, () -> completed++).update(0.001);
		check(effects.flashAlpha == 0.0 && completed == 2, "one that takes no time is over in a frame");
	}

	static function fade():Void
	{
		var effects = new CameraEffects();
		var log:Array<String> = [];
		effects.fade(Color.BLACK, 0.5, false, function()
		{
			log.push("out");
			effects.fade(Color.BLACK, 1.0, true, () -> log.push("in"));
		});
		effects.update(0.25);
		check(near(effects.fadeAlpha, 0.5), "half faded out: " + effects.fadeAlpha);
		effects.fade(Color.WHITE, 9.0, true);
		check(effects.fadeColor == Color.BLACK && near(effects.fadeAlpha, 0.5), "another waits for it to be over");
		effects.update(0.5);
		check(log.join(" ") == "out" && near(effects.fadeAlpha, 1.0), "faded out, and back in from there: " + effects.fadeAlpha);
		effects.update(0.75);
		check(near(effects.fadeAlpha, 0.25), "nearly back: " + effects.fadeAlpha);
		effects.update(0.75);
		check(effects.fadeAlpha == 0.0 && log.join(" ") == "out in", "back: " + log);

		effects.fade(Color.BLACK, 0.5, false, () -> log.push("again")).update(1.0);
		effects.update(1.0);
		check(effects.fadeAlpha == 1.0 && log.length == 3, "faded out it stays so: " + effects.fadeAlpha);
		effects.fade(Color.BLACK, 0.5, false).fade(Color.WHITE, 0.5, true, true);
		check(effects.fadeColor == Color.WHITE && near(effects.fadeAlpha, 1.0), "unless it is forced");
		effects.stopFade().update(1.0);
		check(effects.fadeAlpha == 0.0, "stopped");
	}

	static function shake():Void
	{
		var camera = new Camera2D(10.0, 20.0, 200.0, 100.0, 1.0);
		var effects = new CameraEffects(camera);
		var units = [1.0, 0.0, 0.75, 0.5];
		effects.sampleUnit = () -> units.length > 0 ? units.shift() : 1.0;
		var completed = 0;
		effects.shake(-0.1, 1.0, () -> completed++);
		check(effects.shakeIntensity == 0.1, "as far one way as the other");
		effects.update(0.25);
		check(camera.x == 30.0 && camera.y == 10.0, "as much of the view as it is told: " + camera.x + ", " + camera.y);
		effects.update(0.25);
		check(camera.x == 20.0 && camera.y == 20.0, "from where the camera is, not from the last shake: " + camera.x + ", " + camera.y);
		camera.x += 5.0;
		effects.update(0.25);
		check(camera.x == 35.0 && camera.y == 30.0, "also when it moves meanwhile: " + camera.x + ", " + camera.y);
		effects.shake(0.5, 9.0, false);
		check(effects.shakeIntensity == 0.1, "one that isn't forced waits for it to be over");
		effects.update(0.25);
		check(camera.x == 15.0 && camera.y == 20.0 && completed == 1 && effects.shakeIntensity == 0.0, "over, and the camera is back: " + camera.x + ", " + camera.y);

		effects.pixelPerfectShake = false;
		effects.shake(0.0123, 1.0, Axes.X).update(0.1);
		check(near(camera.x, 15.0 + 2.46) && camera.y == 20.0, "along one axis, between pixels: " + camera.x + ", " + camera.y);
		effects.pixelPerfectShake = true;
		effects.shake(0.0123, 1.0, Axes.Y).update(0.1);
		check(near(camera.x, 15.0) && near(camera.y, 21.0), "or the other, on a pixel: " + camera.x + ", " + camera.y);

		var other = new Camera2D(0.0, 0.0, 100.0, 100.0, 1.0);
		effects.setCamera(other);
		check(near(camera.y, 20.0) && other.y == 0.0, "the camera it leaves is back in place: " + camera.y);
		effects.update(0.1);
		check(other.y != 0.0, "and the next shakes");
		effects.dispose();
		check(other.y == 0.0 && effects.camera == null, "until it is disposed");
		effects.update(0.1);
	}

	/** A colour over a new state that fades away. **/
	static function stateFade():Void
	{
		var host = new GameStateHost();
		host.resize(320.0, 180.0);
		var fade = new ColorFadeTransition(0.5, Color.RED);
		host.playTransition(fade);
		check(fade.overlay.color == Color.RED && !fade.overlay.interactive && !fade.root.interactive, "it lets the mouse through");
		check(fade.overlay.alpha == 1.0 && fade.overlay.width == 320.0 && fade.overlay.height == 180.0, "it covers everything");
		fade.color = Color.BLUE;
		check(fade.overlay.color == Color.BLUE && fade.color == Color.BLUE, "in a colour that can change");
		host.resize(100.0, 50.0);
		check(fade.overlay.width == 100.0 && fade.overlay.height == 50.0, "also when the size does");
		host.update(0.125);
		check(fade.overlay.alpha == 0.75 && !fade.finished, "a quarter gone: " + fade.overlay.alpha);
		host.update(0.375);
		check(fade.finished && fade.destroyed && host.transition == null, "gone");
		fade.update(1.0);

		var none = new ColorFadeTransition(0.0);
		host.playTransition(none);
		check(none.finished && !none.root.visible && none.overlay.alpha == 0.0, "one that takes no time never shows");
		host.update(0.1);
		check(none.destroyed && host.transition == null, "and is gone with the next frame");
		host.playTransition(none);
		check(host.transition == null, "one that is destroyed doesn't play");
		none.destroy();

		var first = new ColorFadeTransition(1.0);
		var second = new ColorFadeTransition(1.0);
		host.transitionTo(new GameState(), first);
		host.playTransition(second);
		check(first.destroyed && host.transition == second && host.transitionRoot.numChildren == 1, "another takes its place");
		host.stopTransition();
		check(second.destroyed && host.transitionRoot.numChildren == 0, "until it is stopped");
		host.dispose();
	}

	static function near(a:Float, b:Float):Bool
	{
		return Math.abs(a - b) < 0.00001;
	}

	static function check(condition:Bool, message:String):Void
	{
		if (!condition) throw "Expected: " + message;
	}
}
