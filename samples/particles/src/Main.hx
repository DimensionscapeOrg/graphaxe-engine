package;

import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.events.Event;
import gx.events.Pointer;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.ui.CheckBox;
import gx.ui.Label;
import gx.ui.Slider;
import gx.utils.Align;
import gxe.GameObject;
import gxe.game.GameApplication;
import gxe.members.BodyState;
import gxe.members.EffectBehavior;
import gxe.members.Motion;
import gxe.particles.ParticleEffect;
import gxe.particles.ParticleEffectSpec;
import gxe.particles.ParticleWorld;
import gxe.state.GameState;
import lime.ui.KeyCode;
import particles.assets.Assets;
import particles.assets.Bundles;

/**
 * Weather and spells on the particle engine: snow, sand, leaves and rain that share a wind; a campfire from a Particle
 * Designer file; an aura that goes with the hero; and a fireball for every click. Walk with the arrow keys or W, A, S
 * and D, or drag the ground: whatever the weather, its particles stay put on the ground as the camera moves.
 */
class Main extends GameApplication
{
	public function new()
	{
		super(null, 960, 540);
		// The 3D view is above the ground, with nothing in it: taps go through
		view3D.hitTestPassthrough = true;
		// The state loads assets, which need the runtime, and that comes with the stage
		addEventListener(Event.ADDED_TO_STAGE, function(_) engine.switchState(new PlayState()));
	}
}

class PlayState extends GameState
{
	static inline var WORLD_WIDTH:Float = 1920;
	static inline var WORLD_HEIGHT:Float = 1080;
	static inline var WALK:Float = 220;

	static final WEATHER = [
		{name: "Snow", ref: () -> Assets.effects.snow},
		{name: "Sand", ref: () -> Assets.effects.sand},
		{name: "Leaves", ref: () -> Assets.effects.leaves},
		{name: "Rain", ref: () -> Assets.effects.rain}
	];

	var particles:ParticleWorld;
	var ground = new Sprite();
	/** What lies on the ground, under anything that falls. **/
	var spells = new Sprite();
	var skies = new Sprite();
	var hero:Sprite;
	var fireballs:Array<Fireball> = [];
	var playing:Map<String, ParticleEffect> = new Map();
	var wind:Slider;
	var density:Slider;
	var status:TextField;
	var clock = 0.0;
	var frames = 0;
	var since = 0.0;

	override public function create():Void
	{
		status = new TextField(300, 40, "Loading", new TextFormat("", 13, 0xFFFFFF, Align.RIGHT, Align.TOP));
		status.x = camera2D.width - 312;
		status.y = 10;
		status.interactive = false;
		hudRoot.addChild(status);
		context.runtime.assets.prepare(Bundles.everything, null, start, error -> status.text = 'Could not load: $error');
	}

	function start():Void
	{
		var assets = context.runtime.assets;
		particles = setService(ParticleWorld, new ParticleWorld(assets.get(Assets.art.particles)));

		for (row in 0...Math.ceil(WORLD_HEIGHT / 256))
		{
			for (column in 0...Math.ceil(WORLD_WIDTH / 256))
			{
				var tile = new Image(assets.get(Assets.art.ground));
				tile.x = column * 256;
				tile.y = row * 256;
				ground.addChild(tile);
			}
		}
		ground.addEventListener(PointerEvent.POINTER, onPointer);
		contentRoot.addChild(ground);
		contentRoot.addChild(spells);
		contentRoot.addChild(skies);

		hero = new Sprite();
		hero.interactive = false;
		var body = new Quad(22, 30, 0xF4D35E);
		body.x = -11;
		body.y = -30;
		hero.addChild(body);
		hero.x = WORLD_WIDTH * 0.5;
		hero.y = WORLD_HEIGHT * 0.5;
		// Played as the hero's child, an effect goes with the hero, particles and all
		hero.addChild(particles.play(assets.get(Assets.effects.aura), 0, -12));
		spells.addChild(hero);

		var fire = ParticleEffectSpec.fromPex(assets.get(Assets.pex.embers));
		spells.addChild(particles.play(fire, hero.x + 150, hero.y + 20));

		buildPanel();
		var input = context.input;
		input.bindKeyAxis("walkX", KeyCode.LEFT, KeyCode.RIGHT);
		input.bindKeyAxis("walkX", KeyCode.A, KeyCode.D);
		input.bindKeyAxis("walkY", KeyCode.UP, KeyCode.DOWN);
		input.bindKeyAxis("walkY", KeyCode.W, KeyCode.S);
		look();
		setWeather("Snow", true);
	}

	override public function resize(width:Float, height:Float):Void
	{
		if (status != null) status.x = width - 312;
	}

	override public function update(delta:Float):Void
	{
		super.update(delta);
		if (particles == null) return;

		hero.x = clamp(hero.x + context.input.getAxis("walkX") * WALK * delta, 20, WORLD_WIDTH - 20);
		hero.y = clamp(hero.y + context.input.getAxis("walkY") * WALK * delta, 40, WORLD_HEIGHT - 20);
		look();

		var left = fireballs.length - 1;
		while (left >= 0)
		{
			var ball = fireballs[left];
			ball.update(delta);
			if (ball.landed)
			{
				spells.addChild(particles.play(context.runtime.assets.get(Assets.effects.hit), ball.body.x, ball.body.y));
				ball.destroy();
				fireballs.splice(left, 1);
			}
			left--;
		}

		// The wind gusts, and everything that feels it feels it together
		clock += delta;
		var gust = Math.sin(clock * 0.9) * 0.3 + Math.sin(clock * 2.3) * 0.15;
		particles.wind.setTo(wind.value * (1.0 + gust), 0.0);
		particles.density = density.value;
		camera2D.getViewRect(particles.view);
		particles.update(delta);

		frames++;
		since += delta;
		if (since >= 0.5)
		{
			status.text = particles.numParticles + " particles, " + Math.round(frames / since) + " frames a second";
			frames = 0;
			since = 0;
		}
	}

	/** The camera follows the hero, and stops at the world's edges. **/
	function look():Void
	{
		camera2D.setScrollBounds(0, WORLD_WIDTH - camera2D.width, 0, WORLD_HEIGHT - camera2D.height);
		camera2D.focusOn(hero.x, hero.y);
	}

	function setWeather(name:String, on:Bool):Void
	{
		var was = playing.get(name);
		if (on == (was != null)) return;
		if (on)
		{
			for (weather in WEATHER)
			{
				if (weather.name != name) continue;
				var effect = particles.play(context.runtime.assets.get(weather.ref()));
				skies.addChild(effect);
				playing.set(name, effect);
			}
		}
		else
		{
			// What has already fallen lives out its life
			was.stop();
			playing.remove(name);
		}
	}

	function shoot(x:Float, y:Float):Void
	{
		var trail = particles.play(context.runtime.assets.get(Assets.effects.fireball));
		spells.addChild(trail);
		fireballs.push(new Fireball(trail, hero.x, hero.y - 16, x, y));
	}

	/** A tap casts a fireball; a drag walks the hero the other way, so the ground goes with it. **/
	function onPointer(event:PointerEvent):Void
	{
		for (pointer in event.pointers)
		{
			if (pointer.phase == PointerPhase.MOVED)
			{
				hero.x = clamp(hero.x - (pointer.globalX - pointer.previousGlobalX), 20, WORLD_WIDTH - 20);
				hero.y = clamp(hero.y - (pointer.globalY - pointer.previousGlobalY), 40, WORLD_HEIGHT - 20);
			}
			else if (pointer.phase == PointerPhase.ENDED && !dragged(pointer))
			{
				var at = contentRoot.globalToLocal(pointer.globalX, pointer.globalY);
				shoot(at.x, at.y);
			}
		}
	}

	static function dragged(pointer:Pointer):Bool
	{
		return Math.abs(pointer.globalX - pointer.startGlobalX) + Math.abs(pointer.globalY - pointer.startGlobalY) > 10;
	}

	function buildPanel():Void
	{
		var panel = new Sprite();
		panel.x = 12;
		panel.y = 12;
		var back = new Quad(196, 250, 0xEEF1E6);
		back.alpha = 0.85;
		panel.addChild(back);
		var y = 10.0;
		for (weather in WEATHER)
		{
			var name = weather.name;
			var box = new CheckBox(name);
			box.selected = name == "Snow";
			box.x = 10;
			box.y = y;
			box.addEventListener(Event.CHANGE, function(_) setWeather(name, box.selected));
			panel.addChild(box);
			y += 34;
		}
		wind = slider(panel, "Wind", y + 4, -160, 160, 50);
		density = slider(panel, "How many", y + 52, 0.1, 1, 1);
		hudRoot.addChild(panel);

		var help = new TextField(400, 24, "Arrow keys or drag to walk. Click or tap for a fireball.", new TextFormat("", 13, 0xFFFFFF, Align.LEFT, Align.TOP));
		help.x = 14;
		help.y = 270;
		help.interactive = false;
		hudRoot.addChild(help);
	}

	function slider(panel:Sprite, name:String, y:Float, minimum:Float, maximum:Float, value:Float):Slider
	{
		var label = new Label(name);
		label.x = 12;
		label.y = y;
		panel.addChild(label);
		var slider = new Slider();
		slider.minimum = minimum;
		slider.maximum = maximum;
		slider.value = value;
		slider.setSize(170, 20);
		slider.x = 12;
		slider.y = y + 22;
		panel.addChild(slider);
		return slider;
	}

	static inline function clamp(value:Float, least:Float, most:Float):Float
	{
		return value < least ? least : (value > most ? most : value);
	}
}

/**
 * A game object with an effect for a trail: the effect's source goes where its body does, and the particles already
 * out stay behind.
 */
class Fireball extends GameObject
{
	static inline var SPEED:Float = 460;

	@:member public var body:BodyState = new BodyState();
	@:member public var motion:Motion = new Motion();
	@:member public var trail:EffectBehavior = new EffectBehavior();

	/** Whether it has got where it was sent. **/
	public var landed(default, null):Bool = false;

	var left:Float;

	public function new(effect:ParticleEffect, fromX:Float, fromY:Float, toX:Float, toY:Float)
	{
		super();
		body.setPosition(fromX, fromY);
		trail.carry(effect);
		var far = Math.sqrt((toX - fromX) * (toX - fromX) + (toY - fromY) * (toY - fromY));
		left = far / SPEED;
		if (far <= 0) return;
		motion.velocity.x = (toX - fromX) / far * SPEED;
		motion.velocity.y = (toY - fromY) / far * SPEED;
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		left -= elapsed;
		if (left <= 0) landed = true;
	}
}
