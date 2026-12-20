package;

import gx.events.Event;
import gxe.game.GameApplication;
import gxe.particles.ParticleEffectSpec;
import gxe.particles.ParticleWorld;
import gxe.scene.GameScene;
import gxe.state.GameState;
import gxe.state.GameStateHost;
import gxe.state.transitions.ColorFadeTransition;


/**
	How states, their scenes and transitions behave at the edges: when one throws, before the stage is there, when the
	game's size isn't the stage's, and when they change each other from inside. Run with
	`-cp tests -lib graphaxe-engine -main StateStackSmoke` on Neko.
**/
@:access(gxe.input.InputManager)
class StateStackSmoke
{
	static inline var FRAME:Float = 1.0 / 60.0;

	public static function main():Void
	{
		updateGoesOnAfterAnError();
		changesGoOnAfterAnError();
		particlesGoOnAfterAnError();
		sceneRootsMadeLater();
		scenesHearOfTheSize();
		scenesReplaceThemselves();
		transitionsStartOver();
		Sys.println("StateStackSmoke: passed");
	}

	/** An error in a state's update reaches the caller, and the next frame is one like any other. **/
	static function updateGoesOnAfterAnError():Void
	{
		var game = new GameApplication(null, 64, 64);
		var input = game.engine.input;
		var state = new ScriptedState();
		var next = new ScriptedState();
		game.engine.switchState(state);
		state.onUpdate = function()
		{
			state.context.switchState(next);
			throw "update";
		}
		check(errorOf(() -> game.engine.update(FRAME)) == "update", "the error comes out of update");

		// Presses from before the state entered are hidden from it, and would now be from everybody
		check(input.edgeClock.floor == 0, "the state's view of the input ends with its update: " + input.edgeClock.floor);

		state.onUpdate = null;
		game.engine.update(FRAME);
		check(state.updates == 2, "it updates in the next frame: " + state.updates);
		check(game.currentState == next, "in which the switch it asked for before the error happens");
		game.engine.update(FRAME);
		check(next.updates == 1, "and the next state updates: " + next.updates);
		game.engine.switchState(null);
		check(game.currentState == null, "and later changes happen at once");
		game.dispose();
	}

	/** The same for the hooks that run while the stack changes. **/
	static function changesGoOnAfterAnError():Void
	{
		for (hook in ["create", "enter", "exit"])
		{
			var host = new GameStateHost();
			var bad = new ScriptedState();
			switch (hook)
			{
				case "create": bad.onCreate = () -> throw hook;
				case "enter": bad.onEnter = () -> throw hook;
				default: bad.onExit = () -> throw hook;
			}
			var error = errorOf(function()
			{
				host.switchState(bad);
				host.switchState(new ScriptedState());
			});
			check(error == hook, "the error in " + hook + " comes out: " + error);
			var good = new ScriptedState();
			bad.onExit = null;
			host.switchState(good);
			check(host.currentState == good && host.numStates == 1, "after an error in " + hook + " states still switch");
			host.update(FRAME);
			check(good.updates == 1, "and update");
			host.dispose();
		}
	}

	/** And for particles, whose endings a game listens to. **/
	static function particlesGoOnAfterAnError():Void
	{
		var world = new ParticleWorld();
		var bad = world.play(new ParticleEffectSpec([]));
		bad.addEventListener(Event.COMPLETE, _ -> throw "complete");
		bad.stop();
		var good = world.play(new ParticleEffectSpec([]));
		good.stop();
		check(errorOf(() -> world.update(FRAME)) == "complete", "the error comes out of the particles' update");
		world.update(FRAME);
		check(good.done && world.numEffects == 0, "and the next one moves every effect on: " + world.numEffects);
		world.destroy();
	}

	/** A scene's optional roots show from when they are first used, also if that is after it became the active one. **/
	static function sceneRootsMadeLater():Void
	{
		var game = new GameApplication(null, 64, 64);
		var state = new GameState();
		game.engine.switchState(state);
		var scene = new GameScene();
		state.setScene(scene);
		check(state.contentRoot.numChildren == 1 && game.stateHost.hudRoot == null, "a scene makes no root that it doesn't use");

		check(scene.hudRoot.parent == state.hudRoot, "the HUD root is in the state's");
		check(scene.overlayRoot.parent == state.overlayRoot, "the overlay root too");
		check(scene.underlayRoot.parent == state.underlayRoot, "and the underlay root");
		check(scene.scene3D.parent == state.scene3D, "and the 3D root");
		check(game.stateHost.hudRoot != null && state.scene3D.parent == game.stage3D, "all of which the game shows");

		var next = new GameScene();
		var hud = next.hudRoot;
		check(hud.parent == null, "a scene that isn't active shows nothing");
		var old = scene.hudRoot;
		state.setScene(next);
		check(hud.parent == state.hudRoot && old.parent == null, "until it is, and the one before it goes");
		game.dispose();
	}

	/** The active scene is told of a new size like its state. **/
	static function scenesHearOfTheSize():Void
	{
		var game = new GameApplication(null, 64, 64);
		var state = new ScriptedState();
		game.engine.switchState(state);
		var scene = new ScriptedScene();
		state.setScene(scene);
		check(scene.sizes.join(" ") == "64x64", "a scene begins with the game's size: " + scene.sizes.join(" "));
		game.setGameSize(320, 180);
		check(scene.sizes.join(" ") == "64x64 320x180", "and hears of a new one, once: " + scene.sizes.join(" "));

		var early = new ScriptedState();
		var earlyScene = new ScriptedScene();
		early.setScene(earlyScene);
		game.engine.switchState(early);
		check(earlyScene.sizes.join(" ") == "320x180", "one set before its state has a game hears when it does: " + earlyScene.sizes.join(" "));

		var usual = new ScriptedState();
		var usualScene = new ScriptedScene();
		usual.onCreate = () -> usual.setScene(usualScene);
		game.engine.switchState(usual);
		check(usualScene.sizes.join(" ") == "320x180", "and one set in create() once: " + usualScene.sizes.join(" "));
		game.dispose();
	}

	/** A scene can ask for the next one from its own update, and is whole until that is over. **/
	static function scenesReplaceThemselves():Void
	{
		var game = new GameApplication(null, 64, 64);
		var state = new GameState();
		game.engine.switchState(state);
		var log:Array<String> = [];
		var title = new ScriptedScene("title", log);
		var play = new ScriptedScene("play", log);
		title.onUpdate = function()
		{
			state.setScene(play);
			log.push(title.contentRoot != null && title.state == state ? "whole" : "gone");
		}
		state.setScene(title);
		check(state.scene == title, "outside an update a scene is set at once");
		log.resize(0);
		game.engine.update(FRAME);
		check(log.join(" ") == "whole title.exit play.enter", "the change waits for the update to end: " + log.join(" "));
		check(state.scene == play && title.destroyed, "and then happens");
		game.engine.update(FRAME);
		check(play.updates == 1, "the next one updates from the next frame on: " + play.updates);

		// The last word counts
		log.resize(0);
		var never = new ScriptedScene("never", log);
		play.onUpdate = function()
		{
			state.setScene(never);
			state.clearScene();
		}
		game.engine.update(FRAME);
		check(state.scene == null && log.join(" ") == "play.exit" && play.destroyed, "a later wish replaces an earlier one: " + log.join(" "));

		log.resize(0);
		var bad = new ScriptedScene("bad", log);
		var good = new ScriptedScene("good", log);
		state.setScene(bad);
		bad.onUpdate = function()
		{
			state.setScene(good);
			throw "scene";
		}
		check(errorOf(() -> game.engine.update(FRAME)) == "scene", "an error in a scene's update comes out");
		bad.onUpdate = null;
		game.engine.update(FRAME);
		check(state.scene == good, "and the change it asked for still comes");
		good.onUpdate = function()
		{
			state.setScene(never);
			throw "scene";
		}
		errorOf(() -> game.engine.update(FRAME));
		state.setScene(good = new ScriptedScene("better", log));
		game.engine.update(FRAME);
		check(state.scene == good, "unless there was another since");

		// A state that goes in the same update takes its scene along
		good.onUpdate = function()
		{
			state.setScene(new ScriptedScene("late", log));
			game.engine.switchState(null);
		}
		game.engine.update(FRAME);
		check(state.destroyed && good.destroyed && game.currentState == null, "a state that ends in its scene's update ends well");
		game.dispose();
	}

	/** Playing the transition that is playing starts it over; another one takes its place. **/
	static function transitionsStartOver():Void
	{
		var host = new GameStateHost();
		host.resize(64, 64);
		var fade = new ColorFadeTransition(0.5);
		host.playTransition(fade);
		host.update(0.4);
		check(fade.overlay.alpha < 0.5, "a fade fades");
		var error = errorOf(() -> host.playTransition(fade));
		check(error == null, "playing it again is no error: " + error);
		check(host.transition == fade && !fade.destroyed && fade.overlay.alpha == 1.0, "and starts it over");
		host.update(0.4);
		var state = new ScriptedState();
		host.transitionTo(state, fade);
		check(host.currentState == state && fade.toState == state && fade.overlay.alpha == 1.0, "also when a state comes with it");
		host.update(0.6);
		check(fade.destroyed && host.transition == null, "it ends as ever");

		var first = new ColorFadeTransition(0.5);
		var second = new ColorFadeTransition(0.5);
		host.playTransition(first);
		host.playTransition(second);
		check(first.destroyed && host.transition == second, "another one takes its place");
		host.dispose();
	}

	static function errorOf(call:Void->Void):Dynamic
	{
		try call() catch (error:Dynamic) return error;
		return null;
	}

	static function check(condition:Bool, label:String):Void
	{
		if (!condition) throw label;
	}
}

/** A state whose hooks a test writes. **/
private class ScriptedState extends GameState
{
	public var onCreate:Void->Void;
	public var onEnter:Void->Void;
	public var onExit:Void->Void;
	public var onUpdate:Void->Void;
	public var updates:Int = 0;

	override public function create():Void
	{
		if (onCreate != null) onCreate();
	}

	override public function enter(previous:GameState):Void
	{
		if (onEnter != null) onEnter();
	}

	override public function exit(next:GameState):Void
	{
		if (onExit != null) onExit();
	}

	override public function update(delta:Float):Void
	{
		super.update(delta);
		updates++;
		if (onUpdate != null) onUpdate();
	}

	// Says nothing of the scene, as an override that only thinks of its own things
	override public function resize(width:Float, height:Float):Void {}
}

private class ScriptedScene extends GameScene
{
	public var sizes:Array<String> = [];
	public var onUpdate:Void->Void;
	public var updates:Int = 0;

	var name:String;
	var log:Array<String>;

	public function new(?name:String, ?log:Array<String>)
	{
		super();
		this.name = name;
		this.log = log;
	}

	override public function enter(previous:GameScene):Void
	{
		if (log != null) log.push(name + ".enter");
	}

	override public function exit(next:GameScene):Void
	{
		if (log != null) log.push(name + ".exit");
	}

	override public function update(delta:Float):Void
	{
		super.update(delta);
		updates++;
		if (onUpdate != null) onUpdate();
	}

	override public function resize(width:Float, height:Float):Void
	{
		sizes.push(width + "x" + height);
	}
}
