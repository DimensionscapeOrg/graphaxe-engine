package;

import gx.display.BitmapData;
import gx.display.Sprite;
import gx.events.Event;
import gx.math.Matrix;
import gx.particles.ParticleBatch;
import gx.particles.ParticleEmitter;
import gx.particles.ParticleEmitterDrawMode;
import gx.textures.Texture;
import gx.utils.TimeTools;
import gxe.particles.ParticleCurve;
import gxe.particles.ParticleEffect;
import gxe.particles.ParticleEffectSpec;
import gxe.particles.ParticleEmitterSpec;
import gxe.particles.ParticleWorld;
import gxe.particles.actions.*;
import gxe.particles.clocks.FillClock;
import gxe.particles.zones.ViewZone;
import gxe.utils.Random;
import lime.utils.Float32Array;

/**
	What particles cost, at several counts: Graphaxe's `ParticleEmitter`; an effect on the engine that does the same
	(gravity, drag, spin, fading, shrinking and turning colour); and the engine doing weather, as the sample's snow
	does. Each line it traces says which, whether they were drawn as instances, how many, and then, in milliseconds:

	- a whole frame, which a native main loop won't take in less than one;
	- moving them on by a frame, and, when batched, building their mesh;
	- writing their instances for the graphics card.

	The last two are timed in a loop, so they are told apart from the frame's waiting. Particles are four pixels
	across, so what is measured is the processor's work more than the filling of pixels.

	Make it the root of a Graphaxe project with the frame rate uncapped (`vsyncMode` off, `MainLoopProfile.UNCAPPED`;
	in Chrome, `--disable-frame-rate-limit --disable-gpu-vsync`), build it for release, and keep its window in front.
	It stops when it is done.
**/
@:access(gx.particles.ParticleBatch)
@:access(gxe.particles.ParticleEffect)
class ParticleFrameProfile extends Sprite
{
	static inline var WARM_UP = 120;
	static inline var FRAMES = 300;
	/** How many times the timed loops go round. **/
	static inline var ROUNDS = 120;
	static inline var WIDTH = 1280;
	static inline var HEIGHT = 720;

	static final COUNTS = [1000, 5000, 10000, 20000, 50000];
	/** More than these is more than a batch holds: not compared. **/
	static inline var MOST_BATCHED = 10000;

	var runs:Array<ProfileRun> = [];
	var current:ProfileRun;
	var dot:Texture;
	var world:ParticleWorld;
	var emitter:ParticleEmitter;
	var frame = 0;
	var started = 0.0;
	var moving = 0.0;
	var writing = 0.0;
	var instances:Float32Array;
	var batch:ParticleBatch;
	var identity = new Matrix();

	public function new()
	{
		super();
		addEventListener(Event.ADDED_TO_STAGE, begin);
	}

	function begin(_):Void
	{
		dot = Texture.fromBitmapData(new BitmapData(4, 4, true, 0xFFFFFFFF));
		runs.push({name: "nothing", count: 0, batched: false});
		for (batched in [false, true])
		{
			for (name in ["gx emitter", "gxe the same", "gxe weather"])
			{
				for (count in COUNTS)
				{
					if (!batched || count <= MOST_BATCHED) runs.push({name: name, count: count, batched: batched});
				}
			}
		}
		say("instancing: " + runtime.supportsParticleInstancing());
		next();
		addEventListener(Event.ENTER_FRAME, onFrame);
	}

	function next():Void
	{
		if (emitter != null)
		{
			emitter.removeFromParent();
			emitter.dispose();
			emitter = null;
		}
		if (world != null) world.destroy();
		world = null;
		batch = null;
		frame = 0;
		current = runs.shift();
		if (current == null)
		{
			removeEventListener(Event.ENTER_FRAME, onFrame);
			say("results: bench (success: true)");
			#if sys
			Sys.exit(0);
			#end
			return;
		}
		switch (current.name)
		{
			case "gx emitter":
				emit();
			case "gxe the same":
				play(same(), current.count);
			case "gxe weather":
				play(weather(), 0);
			default:
		}
	}

	function emit():Void
	{
		emitter = new ParticleEmitter(dot, current.count);
		if (current.batched) emitter.drawMode = ParticleEmitterDrawMode.BATCHED;
		emitter.x = WIDTH * 0.5;
		emitter.y = HEIGHT * 0.5;
		emitter.gravityX = 0.5;
		emitter.gravityY = 0.5;
		emitter.drag = 0.01;
		emitter.fadeCurve = 1.0;
		emitter.colorOverLife = true;
		emitter.endColor = 0x80C0FF;
		emitter.scaleEnd = 0.5;
		emitter.scaleVelocityMin = emitter.scaleVelocityMax = 0.0;
		batch = emitter;
		addChild(emitter);
		emitter.emitBurst(0, 0, current.count, 0xFFC080, 1, 60, 1000, 1000, 0.5, 1.0, 0.6);
		emitter.advanceTime(5);
	}

	/** What the emitter does, as an effect. **/
	function same():ParticleEmitterSpec
	{
		var spec = spec();
		spec.start.life = 1000;
		spec.start.speed = [1, 60];
		spec.start.scale = [0.5, 1];
		spec.start.spin = [-6, 6];
		spec.start.alpha = 0.6;
		spec.start.colors = [0xFFC080];
		spec.actions = [
			new Gravity(0.5, 0.5),
			new Drag(0.01),
			new AlphaOverLife(new ParticleCurve([1, 0])),
			new ScaleOverLife(new ParticleCurve([1, 0.5])),
			new ColorOverLife([0xFFFFFF, 0x80C0FF])
		];
		spec.blend = gx.display.BlendMode.ADD;
		return spec;
	}

	function weather():ParticleEmitterSpec
	{
		var spec = spec();
		spec.clock = new FillClock(current.count);
		spec.zone = new ViewZone(40);
		spec.start.life = [4, 9];
		spec.start.velocityY = [35, 65];
		spec.start.spin = [-1, 1];
		spec.actions = [
			new Gravity(0, 80),
			new Drag(1.6),
			new Wind(),
			new Turbulence(90, 180),
			new KeepInView(40),
			new AlphaOverLife(new ParticleCurve([0, 1, 1, 0], [0, 0.12, 0.88, 1]))
		];
		return spec;
	}

	function spec():ParticleEmitterSpec
	{
		var spec = new ParticleEmitterSpec();
		spec.textures = [dot];
		spec.maxParticles = current.count;
		return spec;
	}

	function play(spec:ParticleEmitterSpec, burst:Int):Void
	{
		world = new ParticleWorld();
		world.random = new Random(1);
		world.view.setTo(0, 0, WIDTH, HEIGHT);
		world.wind.setTo(40, 0);
		var effect:ParticleEffect = world.play(new ParticleEffectSpec([spec]), WIDTH * 0.5, HEIGHT * 0.5);
		batch = effect.simulations[0].batch;
		if (current.batched) batch.drawMode = ParticleEmitterDrawMode.BATCHED;
		addChild(effect);
		if (burst > 0) effect.emit(burst);
		effect.prewarm(5);
	}

	function onFrame(_):Void
	{
		var now = TimeTools.nowSeconds();
		if (frame == WARM_UP)
		{
			time();
			started = TimeTools.nowSeconds();
		}
		if (frame == WARM_UP + FRAMES)
		{
			var each = (now - started) / FRAMES * 1000;
			say([current.name, current.batched ? "batched" : "instanced", Std.string(current.count), round(each), round(moving), round(writing)].join("	"));
			next();
			return;
		}
		frame++;
		step();
	}

	function step():Void
	{
		if (emitter != null) emitter.advanceTime(1 / 600);
		if (world == null) return;
		world.wind.x = 40 + Math.sin(frame * 0.05) * 20;
		world.update(1 / 600);
	}

	function time():Void
	{
		moving = writing = 0.0;
		if (batch == null) return;
		// The quickest of a few, with whatever else the machine was doing left out
		moving = writing = 1e9;
		if (instances == null) instances = new Float32Array(ParticleBatch.INSTANCE_FLOATS * COUNTS[COUNTS.length - 1]);
		for (_ in 0...4)
		{
			var now = TimeTools.nowSeconds();
			for (_ in 0...ROUNDS >> 2) step();
			moving = Math.min(moving, (TimeTools.nowSeconds() - now) / (ROUNDS >> 2) * 1000);
			now = TimeTools.nowSeconds();
			for (_ in 0...ROUNDS >> 2) batch.__writeInstanceData(instances, 0, identity, 1.0);
			writing = Math.min(writing, (TimeTools.nowSeconds() - now) / (ROUNDS >> 2) * 1000);
		}
	}

	static function round(value:Float):String
	{
		return Std.string(Math.round(value * 1000) / 1000);
	}

	static function say(line:String):Void
	{
		#if js
		js.html.Console.log(line);
		#elseif android
		trace(line);
		#else
		Sys.println(line);
		#end
	}
}

private typedef ProfileRun =
{
	var name:String;
	var count:Int;
	var batched:Bool;
}
