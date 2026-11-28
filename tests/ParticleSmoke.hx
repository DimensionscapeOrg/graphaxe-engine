package;

import gx.display.BlendMode;
import gx.errors.ArgumentError;
import gx.errors.LookupError;
import gx.events.Event;
import gx.math.Point;
import gx.math.Rectangle;
import gx.motion.Juggler;
import gx.motion.tween.Ease;
import gx.particles.ParticleEmitterDrawMode;
import gx.textures.Texture;
import gx.textures.TextureAtlas;
import gx.textures.TextureData;
import gxe.GameObject;
import gxe.members.BodyState;
import gxe.members.EffectBehavior;
import gxe.particles.ParticleChild;
import gxe.particles.ParticleCurve;
import gxe.particles.ParticleEffect;
import gxe.particles.ParticleEffectSpec;
import gxe.particles.ParticleEmitterSpec;
import gxe.particles.ParticleFrame;
import gxe.particles.ParticleSimulation;
import gxe.particles.ParticleWorld;
import gxe.particles.actions.*;
import gxe.particles.clocks.*;
import gxe.particles.zones.*;
import gxe.utils.Random;

private class Carrier extends GameObject
{
	@:member public var body:BodyState = new BodyState();
	@:member public var trail:EffectBehavior = new EffectBehavior();

	public function new()
	{
		super();
	}
}

private class Glowing extends GameObject
{
	@:member public var body:BodyState = new BodyState();
	@:display public var glow:ParticleEffect = null;

	public function new(glow:ParticleEffect)
	{
		super();
		this.glow = glow;
	}
}

/** An action a game might write. **/
private class Lift extends ParticleAction
{
	public var strength:Float;

	public function new(strength:Float)
	{
		super(ParticleStage.FORCE);
		this.strength = strength;
	}

	public function run(simulation:ParticleSimulation, step:Float):Void
	{
		for (index in 0...simulation.count) simulation.velocityY[index] -= strength * step;
	}
}

/**
	The particle engine, moved on by hand with a seed: clocks, zones, how particles begin, every action, children,
	worlds (wind, view, cap, density) and effects' lives. `ParticleDataSmoke` covers effects from files. Run with
	`-cp tests -lib graphaxe-engine -main ParticleSmoke` on Neko.
**/
@:access(gxe.particles.ParticleEffect)
@:access(gxe.particles.ParticleWorld)
class ParticleSmoke
{
	static inline var FRAME = 1 / 60;

	static var checks = 0;
	static var failures:Array<String> = [];

	public static function main():Void
	{
		curves();
		steadyClock();
		burstClock();
		fillClock();
		zones();
		howTheyBegin();
		livesEnd();
		forces();
		wind();
		weather();
		dyingInZones();
		bounces();
		looks();
		path();
		children();
		ownChildren();
		theWorldsCap();
		sourcesAndTrails();
		lifecycle();
		endings();
		sameSeedSamePlay();
		longFrames();
		spareSimulations();
		gameObjects();
		textures();
		if (failures.length > 0) throw failures.join("\n");
		Sys.println('ParticleSmoke: $checks checks passed');
	}

	static function check(condition:Bool, label:String):Void
	{
		checks++;
		if (!condition) failures.push(label);
	}

	static function near(actual:Float, expected:Float, label:String, within:Float = 1e-6):Void
	{
		check(Math.abs(actual - expected) <= within, '$label: expected $expected, was $actual');
	}

	static function fails(run:Void->Void, words:String, label:String):Void
	{
		var message:String = null;
		try
		{
			run();
		}
		catch (error:ArgumentError)
		{
			message = error.message;
		}
		catch (error:LookupError)
		{
			message = error.message;
		}
		check(message != null && message.indexOf(words) >= 0, '$label: expected an error saying "$words", was $message');
	}

	static function newWorld():ParticleWorld
	{
		var world = new ParticleWorld();
		world.random = new Random(7);
		return world;
	}

	/** One emitter, with no clock unless given one: particles that stay put and live a second. **/
	static function emitter(?name:String, ?clock:ParticleClock):ParticleEmitterSpec
	{
		var emitter = new ParticleEmitterSpec(name);
		emitter.clock = clock;
		return emitter;
	}

	static function effect(...emitters:ParticleEmitterSpec):ParticleEffectSpec
	{
		return new ParticleEffectSpec(emitters.toArray());
	}

	static function first(effect:ParticleEffect):ParticleSimulation
	{
		return effect.simulations[0];
	}

	static function curves():Void
	{
		var fade = new ParticleCurve([1, 0]);
		near(fade.at(0), 1, "a curve begins at its first value");
		near(fade.at(0.25), 0.75, "a curve is straight between");
		near(fade.at(1), 0, "a curve ends at its last value");
		var keyed = new ParticleCurve([0, 1, 1, 0], [0, 0.25, 0.5, 1]);
		near(keyed.at(0.125), 0.5, "a curve keeps its times");
		near(keyed.at(0.4), 1, "a curve holds");
		near(keyed.at(0.75), 0.5, "a curve keeps its last times");
		near(new ParticleCurve([2, 4], [0.5, 0.5]).at(0.2), 2, "a curve before its first time is its first value");
		near(new ParticleCurve([2, 4], [0.5, 0.5]).at(0.9), 4, "a curve past its last time is its last value");
		near(new ParticleCurve([3]).at(0.7), 3, "a curve of one value is flat");
		near(new ParticleCurve([0, 1], Ease.EASE_IN).at(0.5), Ease.apply(Ease.EASE_IN, 0.5), "a curve eases");
		fails(() -> new ParticleCurve([]), "at least one", "a curve of nothing");
		fails(() -> new ParticleCurve([1, 2], [0.5, 0.2]), "must rise", "a curve whose times fall");
		fails(() -> new ParticleCurve([1, 2], [0.5]), "for each", "a curve missing a time");
	}

	static function steadyClock():Void
	{
		var spec = emitter(new SteadyClock(30, 2.0));
		spec.start.life = 10;
		spec.maxParticles = 500;
		var world = newWorld();
		var playing = world.play(effect(spec));
		for (_ in 0...60) world.update(FRAME);
		near(playing.numParticles, 30, "30 a second for a second", 1);
		for (_ in 0...180) world.update(FRAME);
		near(playing.numParticles, 60, "it stops after its 2 seconds", 1);
		check(!playing.done, "it isn't done while any live");

		var late = new SteadyClock(60);
		late.delay = 0.5;
		playing = world.play(effect(emitter(late)));
		for (_ in 0...29) world.update(FRAME);
		check(playing.numParticles == 0, "it waits for its delay");
		for (_ in 0...11) world.update(FRAME);
		near(playing.numParticles, 10, "and then begins", 1);

		near(new SteadyClock(30).most(2.0), 61, "a steady clock's most is what lives at once");
		near(new SteadyClock(30, 0.5).most(2.0), 16, "or all it makes");
	}

	static function burstClock():Void
	{
		var spec = emitter(new BurstClock(10, 3, 0.5));
		spec.start.life = 10;
		spec.maxParticles = 100;
		var world = newWorld();
		var playing = world.play(effect(spec));
		world.update(FRAME);
		check(playing.numParticles == 10, "a burst goes off at once");
		for (_ in 0...28) world.update(FRAME);
		check(playing.numParticles == 10, "the next waits");
		for (_ in 0...4) world.update(FRAME);
		check(playing.numParticles == 20, "and comes");
		for (_ in 0...120) world.update(FRAME);
		check(playing.numParticles == 30, "three in all");
		near(new BurstClock([4, 8], 1).most(1.0), 8, "a burst's most is its largest");
		near(new BurstClock(10, 0, 0.5).most(1.0), 30, "and as many as overlap");

		world.density = 0.05;
		playing = world.play(effect(emitter(new BurstClock(10))));
		world.update(FRAME);
		check(playing.numParticles == 1, "however thin, a burst is seen");
	}

	static function fillClock():Void
	{
		var spec = emitter(new FillClock(50));
		spec.start.life = [0.2, 0.4];
		var world = newWorld();
		var playing = world.play(effect(spec));
		for (_ in 0...120)
		{
			world.update(FRAME);
			check(playing.numParticles == 50, "a fill clock keeps its number");
		}
		world.density = 0.5;
		for (_ in 0...30) world.update(FRAME);
		check(playing.numParticles == 25, "density thins it");
		spec.essential = true;
		world.update(FRAME);
		check(playing.numParticles == 50, "unless it is essential");
	}

	static function zones():Void
	{
		var world = newWorld();
		var simulation = first(world.play(effect(emitter())));
		var at = new Point();
		var zones:Array<ParticleZone> = [
			new RectangleZone(40, 20, 5, 6),
			new EllipseZone(30, 10, 1, 2),
			new EllipseZone(30, 30, 0, 0, 0.5),
			new SectorZone(10, 20, Math.PI * 0.75, Math.PI * 1.25, 3, 4),
			new LineZone(0, 0, 30, 40),
			new PointZone(7, 8)
		];
		for (zone in zones)
		{
			var name = Type.getClassName(Type.getClass(zone));
			var inside = true;
			for (_ in 0...200)
			{
				zone.place(simulation, at);
				if (!zone.contains(simulation, at.x, at.y)) inside = false;
			}
			check(inside, '$name holds what it places');
			check(!zone.contains(simulation, 500, 500), '$name ends somewhere');
		}
		check(!new EllipseZone(30, 30, 0, 0, 0.5).contains(simulation, 5, 5), "a hollow ellipse has nothing in its middle");
		check(!new SectorZone(10, 20, 0, 1).contains(simulation, 15, -5), "a sector ends at its angles");
		check(new SectorZone(10, 20, -1, 1).contains(simulation, 15, -5), "a sector reaches across the right");

		var edge = new RectangleZone(40, 20, 0, 0, true), sides = [0, 0, 0, 0];
		for (_ in 0...400)
		{
			edge.place(simulation, at);
			if (at.y == -10) sides[0]++;
			else if (at.x == 20) sides[1]++;
			else if (at.y == 10) sides[2]++;
			else if (at.x == -20) sides[3]++;
		}
		check(sides[0] + sides[1] + sides[2] + sides[3] == 400, "a rectangle's edge is its four sides");
		check(sides[0] > sides[1] && sides[2] > sides[3] && sides[1] > 20 && sides[3] > 20, "each by its length");

		world.view.setTo(100, 200, 50, 30);
		var view = new ViewZone(10), held = true;
		for (_ in 0...200)
		{
			view.place(simulation, at);
			if (at.x < 90 || at.x > 160 || at.y < 190 || at.y > 240) held = false;
		}
		check(held && view.inWorld, "the view's zone is where the camera is");
	}

	static function howTheyBegin():Void
	{
		var spec = emitter();
		spec.maxParticles = 200;
		var start = spec.start;
		start.speed = [100, 200];
		start.angle = 0.5;
		start.life = [2, 3];
		start.scale = [0.5, 0.6];
		start.alpha = 0.25;
		start.rotation = [1, 2];
		start.spin = 3;
		start.colors = [0xFF0000, 0x0000FF];
		start.mass = 2;
		var world = newWorld();
		var playing = world.play(effect(spec), 10, 20);
		check(playing.emit(300) == 200, "code can set particles off, as many as there is room for");
		var simulation = first(playing);
		var ranges = true, angles = true, reds = 0;
		for (index in 0...200)
		{
			var vx = simulation.velocityX[index], vy = simulation.velocityY[index], speed = Math.sqrt(vx * vx + vy * vy);
			if (speed < 100 - 1e-6 || speed > 200 + 1e-6 || simulation.life[index] < 2 || simulation.life[index] > 3) ranges = false;
			if (simulation.quads.scaleX[index] < 0.5 || simulation.quads.scaleY[index] > 0.6 || simulation.quads.alpha[index] != 0.25) ranges = false;
			if (simulation.rotation[index] < 1 || simulation.rotation[index] > 2 || simulation.spin[index] != 3 || simulation.mass[index] != 2) ranges = false;
			if (simulation.x[index] != 10 || simulation.y[index] != 20) ranges = false;
			if (Math.abs(Math.atan2(vy, vx) - 0.5) > 1e-6) angles = false;
			if (simulation.quads.red[index] == 1) reds++;
		}
		check(ranges, "every particle is within its ranges");
		check(angles, "and goes the way it should");
		check(reds > 60 && reds < 140, "and is one of its colours");
		var at = simulation.rotation[0];
		world.update(FRAME);
		near(simulation.rotation[0], at + 3 * FRAME, "it spins");
		check(simulation.x[0] > 10, "it moves");

		spec = emitter();
		spec.start.outward = 50;
		spec.zone = new EllipseZone(10, 10, 0, 0, 1);
		playing = world.play(effect(spec), 300, 300);
		playing.emit(50);
		simulation = first(playing);
		var away = true;
		for (index in 0...50)
		{
			var dx = simulation.x[index] - 300, dy = simulation.y[index] - 300;
			if (Math.abs(dx * simulation.velocityX[index] + dy * simulation.velocityY[index] - 500) > 1e-6) away = false;
		}
		check(away, "outward is away from the source");

		spec = emitter();
		spec.start.speed = 80;
		spec.start.angle = 0;
		spec.zone = new PointZone(10, 0);
		playing = world.play(effect(spec));
		playing.sourceAngle = Math.PI * 0.5;
		playing.emit(1);
		simulation = first(playing);
		near(simulation.y[0], 10, "an effect that faces down is born below");
		near(simulation.velocityY[0], 80, "and goes down");
		near(simulation.velocityX[0], 0, "and nowhere else");
	}

	static function livesEnd():Void
	{
		var spec = emitter();
		spec.start.life = [0.1, 0.5];
		spec.start.velocityX = [0, 100];
		var world = newWorld();
		var playing = world.play(effect(spec));
		playing.emit(100);
		var simulation = first(playing);
		for (index in 0...100) simulation.quads.red[index] = simulation.bornRed[index] = simulation.life[index];
		var alive = 100, together = true, alone = true;
		for (_ in 0...40)
		{
			world.update(FRAME);
			if (playing.numParticles > alive) alone = false;
			alive = playing.numParticles;
			for (index in 0...alive)
			{
				// A particle's numbers all move when a gap is closed
				if (simulation.bornRed[index] != simulation.life[index] || simulation.quads.red[index] != simulation.life[index]) together = false;
				if (Math.abs(simulation.x[index] - simulation.velocityX[index] * simulation.age[index]) > 1e-6) together = false;
				if (simulation.age[index] >= simulation.life[index]) alone = false;
			}
		}
		check(together, "closing gaps keeps particles whole");
		check(alone, "no particle outlives its life");
		check(alive == 0 && world.numParticles == 0, "all have ended");
	}

	static function forces():Void
	{
		var simulation = run([new Gravity(10, 100)], 0.5);
		near(simulation.velocityY[0], 50, "gravity speeds them up");
		near(simulation.velocityX[0], 5, "both ways");
		simulation = run([new Drag(2)], 0.5, spec -> spec.start.velocityX = 100);
		near(simulation.velocityX[0], 100 * Math.exp(-1), "drag slows them by its own measure");
		simulation = run([new Drag(2)], 0.5, spec -> spec.start.velocityX = 100, 0.05);
		near(simulation.velocityX[0], 100 * Math.exp(-1), "however long the frames");
		simulation = run([new SpeedLimit(30)], 0.1, spec ->
		{
			spec.start.velocityX = 100;
			spec.start.velocityY = -100;
		});
		near(Math.sqrt(Math.pow(simulation.velocityX[0], 2) + Math.pow(simulation.velocityY[0], 2)), 30, "a limit is a limit");
		check(simulation.velocityX[0] > 0 && simulation.velocityY[0] < 0, "and keeps the way they go");

		simulation = run([new Pull(100)], 0.1, spec -> spec.zone = new PointZone(50, 0));
		check(simulation.velocityX[0] < 0 && Math.abs(simulation.velocityY[0]) < 1e-6, "a pull draws them in");
		simulation = run([new Pull(-100)], 0.1, spec -> spec.zone = new PointZone(50, 0));
		check(simulation.velocityX[0] > 0, "or pushes them off");
		simulation = run([new Pull(0, 100)], 0.1, spec -> spec.zone = new PointZone(50, 0));
		check(simulation.velocityY[0] > 0 && Math.abs(simulation.velocityX[0]) < 1.0, "or swirls them clockwise");
		simulation = run([new Pull(100, 0, 0, 0, 50)], 0.1, spec -> spec.zone = new PointZone(50, 0));
		near(simulation.velocityX[0], -5, "a pull is half as strong at its reach", 0.1);
		simulation = run([new Pull(100)], 0.1, spec ->
		{
			spec.zone = new PointZone(50, 0);
			spec.start.mass = 4;
		});
		near(simulation.velocityX[0], -2.5, "mass resists", 0.01);

		simulation = run([new Turbulence(50)], 1.0, spec ->
		{
			spec.zone = new RectangleZone(400, 400);
			spec.start.life = 9;
		}, FRAME, 100);
		var stirred = 0, fastest = 0.0;
		for (index in 0...100)
		{
			var speed = Math.abs(simulation.velocityX[index]) + Math.abs(simulation.velocityY[index]);
			if (speed > 1) stirred++;
			fastest = Math.max(fastest, speed);
		}
		check(stirred > 90 && fastest < 150, "turbulence stirs them all");
		simulation = run([new Drift(20)], 1.0, spec -> spec.start.life = 9, FRAME, 100);
		var mean = 0.0;
		for (index in 0...100) mean += simulation.velocityX[index] / 100;
		check(Math.abs(mean) < 8 && simulation.velocityX[0] != simulation.velocityX[1], "drift jostles each its own way");

		simulation = run([new Lift(60)], 0.5);
		near(simulation.velocityY[0], -30, "a game can write its own action");
	}

	static function wind():Void
	{
		var light = emitter();
		light.start.velocityY = 40;
		light.start.life = 100;
		light.actions = [new Wind()];
		var heavy = emitter();
		heavy.start.life = 100;
		heavy.start.mass = 2;
		heavy.actions = [new Wind(0.5)];
		var still = emitter();
		still.start.life = 100;
		var world = newWorld();
		var effects = [for (spec in [light, heavy, still]) world.play(effect(spec))];
		world.wind.setTo(60, 0);
		world.update(FRAME);
		for (playing in effects) playing.emit(1);
		world.update(FRAME);
		near(first(effects[0]).velocityX[0], 60, "a particle is born on the wind");
		near(first(effects[0]).velocityY[0], 40, "which leaves the rest of its going alone");
		near(first(effects[1]).velocityX[0], 15, "strength and mass say how much");
		near(first(effects[2]).velocityX[0], 0, "those with no wind feel none");
		world.wind.setTo(-20, 10);
		world.update(FRAME);
		near(first(effects[0]).velocityX[0], -20, "they all feel it change");
		near(first(effects[0]).velocityY[0], 50, "each way");
		near(first(effects[1]).velocityX[0], -5, "together");
		world.wind.setTo(0, 0);
		world.update(FRAME);
		near(first(effects[0]).velocityX[0], 0, "and drop");

		var flake = emitter();
		flake.start.life = 100;
		flake.actions = [new Gravity(0, 60), new Drag(2), new Wind()];
		var playing = world.play(effect(flake));
		world.wind.setTo(80, 0);
		playing.emit(1);
		for (_ in 0...600) world.update(FRAME);
		near(first(playing).velocityX[0], 80, "with drag, it ends up at the wind's speed", 0.01);
		near(first(playing).velocityY[0], 30, "and falls no faster than gravity over drag", 1);
	}

	static function weather():Void
	{
		var spec = emitter(new FillClock(40));
		spec.zone = new ViewZone(10);
		spec.start.life = 100;
		spec.start.velocityX = [-50, 50];
		spec.start.velocityY = 60;
		spec.actions = [new KeepInView(10)];
		var world = newWorld();
		world.view.setTo(0, 0, 200, 100);
		var playing = world.play(effect(spec));
		var simulation = first(playing);
		var full = true, held = true, put = true;
		for (frame in 0...240)
		{
			// The camera walks right, then is somewhere else altogether
			world.view.x = frame < 200 ? frame * 3 : 9000;
			var before = [for (index in 0...simulation.count) simulation.x[index]];
			world.update(FRAME);
			if (playing.numParticles != 40) full = false;
			for (index in 0...simulation.count)
			{
				var x = simulation.x[index], y = simulation.y[index];
				if (x < world.view.x - 10 || x > world.view.x + 210 || y < -10 || y > 110) held = false;
				if (index >= before.length) continue;
				// Any not sent across have gone only as far as they would anyway: the camera doesn't drag them along
				var gone = x - before[index];
				if (Math.abs(gone) < 100 && Math.abs(gone - simulation.velocityX[index] * FRAME) > 1e-6) put = false;
			}
		}
		check(full, "weather keeps its number");
		check(held, "and stays in view wherever the camera goes");
		check(put, "and stays put on the ground");
	}

	static function dyingInZones():Void
	{
		var world = newWorld();
		var spec = emitter();
		spec.start.life = 100;
		spec.start.velocityX = [100, 200];
		spec.actions = [new DieInZone(new RectangleZone(100, 400, 150, 0))];
		var playing = world.play(effect(spec), 1000, 0);
		playing.emit(20);
		for (_ in 0...45) world.update(FRAME);
		var outside = true;
		for (index in 0...playing.numParticles)
		{
			if (first(playing).x[index] > 1100) outside = false;
		}
		check(playing.numParticles > 0 && playing.numParticles < 20 && outside, "they end in a zone about the source");
		spec = emitter();
		spec.start.life = 100;
		spec.start.velocityX = [100, 200];
		spec.actions = [new DieInZone(new EllipseZone(50, 50), true)];
		playing = world.play(effect(spec));
		playing.emit(20);
		for (_ in 0...10) world.update(FRAME);
		check(playing.numParticles == 20, "they live inside a zone");
		for (_ in 0...30) world.update(FRAME);
		check(playing.numParticles == 0, "and end outside it");
	}

	static function bounces():Void
	{
		var simulation = run([new Gravity(0, 500), new BounceOffLine(-100, 50, 100, 50, 0.5)], 3.0, spec -> spec.start.life = 100);
		check(simulation.y[0] <= 50 && simulation.y[0] > 49, "a floor holds what falls on it: " + simulation.y[0]);
		simulation = run([new Gravity(0, 500), new BounceOffLine(-100, 50, 100, 50, 0)], 3.0, spec -> spec.start.life = 100);
		check(simulation.y[0] <= 50 && simulation.y[0] > 49, "even one that doesn't bounce: " + simulation.y[0]);
		simulation = run([new BounceOffLine(-100, 50, 100, 50, 0.5, 0.25)], 0.75, spec ->
		{
			spec.start.velocityX = 40;
			spec.start.velocityY = 100;
		});
		near(simulation.velocityY[0], -50, "a bounce keeps its part of the speed");
		near(simulation.velocityX[0], 30, "and friction takes its part");
		simulation = run([new BounceOffLine(-100, 50, -50, 50)], 0.9, spec -> spec.start.velocityY = 100);
		check(simulation.velocityY[0] == 100, "past a line's end there is nothing to hit");
		simulation = run([new BounceOffLine(20, -50, 80, 50, 1)], 0.9, spec -> spec.start.velocityX = 100);
		check(simulation.velocityX[0] < 100 && simulation.velocityY[0] != 0, "a slope sends them off at an angle");

		simulation = run([new BounceInBox(100, 60, 0, 0, 1)], 3.0, spec ->
		{
			spec.start.speed = [100, 300];
			spec.start.life = 100;
		}, FRAME, 50);
		var boxed = true;
		for (index in 0...50)
		{
			if (Math.abs(simulation.x[index]) > 50 || Math.abs(simulation.y[index]) > 30) boxed = false;
		}
		check(boxed, "a box keeps them in");
		simulation = run([new BounceOffCircle(30, 100, 0, 1)], 0.9, spec -> spec.start.velocityX = 100);
		near(simulation.velocityX[0], -100, "a circle turns them back");
		check(simulation.x[0] < 70, "and keeps them out");
	}

	static function looks():Void
	{
		var simulation = run([
			new AlphaOverLife(new ParticleCurve([1, 0])),
			new ScaleOverLife(new ParticleCurve([1, 3])),
			new ColorOverLife([0xFFFFFF, 0x000000])
		], 0.5, spec ->
		{
			spec.start.alpha = 0.8;
			spec.start.scale = 2;
			spec.start.colors = [0xFF8000];
		});
		near(simulation.quads.alpha[0], 0.4, "alpha is what it was born times the curve", 1e-3);
		near(simulation.quads.scaleX[0], 4, "so is scale", 1e-2);
		near(simulation.quads.scaleY[0], 4, "both ways", 1e-2);
		near(simulation.quads.red[0], 0.5, "so is colour", 1e-3);
		near(simulation.quads.green[0], 0.25, "each part of it", 2e-3);
		near(simulation.quads.blue[0], 0, "whatever it was", 1e-3);

		simulation = run([new FaceTravel(Math.PI * 0.5, 0.01)], 0.1, spec ->
		{
			spec.start.velocityX = 60;
			spec.start.velocityY = 80;
			spec.start.spin = 5;
		});
		near(simulation.rotation[0], Math.atan2(80, 60) - Math.PI * 0.5, "they face the way they go");
		near(simulation.quads.scaleY[0], 2, "and stretch along it");
		near(simulation.quads.scaleX[0], 1, "and not across it");
		simulation = run([new FaceTravel(0, 0.01)], 0.1, spec -> spec.start.velocityX = 100);
		near(simulation.quads.scaleX[0], 2, "the way they are drawn pointing");

		simulation = run([new FaceTravel(0, 0, true)], 0.1, spec ->
		{
			spec.start.velocityX = -60;
			spec.start.velocityY = 80;
			spec.start.scale = 2;
		});
		near(simulation.quads.scaleX[0], -2, "or they turn over to face left");
		near(simulation.quads.scaleY[0], 2, "and stand up still");
		near(simulation.rotation[0], 0, "and don't tilt");
		simulation.velocityX[0] = 2;
		simulation.world.update(FRAME);
		near(simulation.quads.scaleX[0], -2, "until they go right, and not for a wobble");
		simulation.velocityX[0] = 60;
		simulation.world.update(FRAME);
		near(simulation.quads.scaleX[0], 2, "and back again");

		simulation = run([new Pulse(1, 0.2)], 0.0, spec ->
		{
			spec.start.alpha = 0.5;
			spec.start.life = 9;
		}, FRAME, 50);
		var dimmest = 1.0, brightest = 0.0, apart = 0.0;
		for (_ in 0...60)
		{
			simulation.world.update(1 / 60);
			for (index in 0...50)
			{
				dimmest = Math.min(dimmest, simulation.quads.alpha[index]);
				brightest = Math.max(brightest, simulation.quads.alpha[index]);
				apart = Math.max(apart, Math.abs(simulation.quads.alpha[index] - simulation.quads.alpha[0]));
			}
		}
		near(dimmest, 0.1, "a pulse dims to its least", 5e-3);
		near(brightest, 0.5, "and brightens to what they were born", 5e-3);
		check(apart > 0.3, "each in its own time");
		simulation = run([new Pulse([0.5, 2], -1)], 0.5, spec -> spec.start.life = 9, FRAME, 200);
		var out = 0;
		for (index in 0...200) if (simulation.quads.alpha[index] == 0) out++;
		check(out > 70 && out < 130, "or goes out, for half of it: " + out + " of 200");

		var sheet = page(64, 16);
		var frames = [for (index in 0...4) sheet.subTexture(new Rectangle(index * 16, 0, 16, 16))];
		simulation = run([new Flipbook(10)], 0.55, spec -> flipbook(spec, frames));
		check(simulation.quads.frame[0] == 1, "a flipbook goes round: " + simulation.quads.frame[0]);
		simulation = run([new Flipbook(10, false)], 0.55, spec -> flipbook(spec, frames));
		check(simulation.quads.frame[0] == 3, "or stays on its last");
		simulation = run([new Flipbook()], 6, spec -> flipbook(spec, frames));
		check(simulation.quads.frame[0] == 2, "or plays once through a life");
		simulation = run([], 0.1, spec ->
		{
			spec.textures = frames;
			spec.start.frame = ParticleFrame.CYCLE;
		}, FRAME, 6);
		check([for (index in 0...6) simulation.quads.frame[index]].join("") == "012301", "frames can come in turn");
	}

	static function flipbook(spec:ParticleEmitterSpec, frames:Array<Texture>):Void
	{
		spec.textures = frames;
		spec.start.frame = ParticleFrame.FIRST;
		spec.start.life = 10;
	}

	static function path():Void
	{
		var simulation = run([new FollowPath([new Point(100, 0), new Point(100, 100)], 120, 12)], 1.6, spec -> spec.start.life = 100);
		check(simulation.y[0] > 40 && Math.abs(simulation.x[0] - 100) < 25, "they follow a path");
		simulation = run([new FollowPath([new Point(60, 0), new Point(0, 0)], 120, 12, 10, true)], 6.0, spec -> spec.start.life = 100);
		check(simulation.x[0] > -40 && simulation.x[0] < 100, "round and round");
	}

	static function children():Void
	{
		var drop = emitter("drop", new BurstClock(5));
		drop.start.life = 0.5;
		drop.start.velocityY = 100;
		var death = new ParticleChild("splash", ParticleChildMoment.DEATH, 3);
		death.inherit = 0.5;
		drop.children = [death];
		var splash = emitter("splash");
		splash.start.life = 0.25;
		var world = newWorld();
		var playing = world.play(effect(drop, splash), 50, 0);
		for (_ in 0...29) world.update(FRAME);
		check(playing.simulationOf("splash").count == 0, "no splash before a drop lands");
		for (_ in 0...3) world.update(FRAME);
		var splashes = playing.simulationOf("splash");
		check(splashes.count == 15 && playing.simulationOf("drop").count == 0, "three for each that has");
		near(splashes.x[0], 50, "where it landed");
		check(splashes.y[0] > 40, "at the end of its fall");
		near(splashes.velocityY[0], 50, "going some of the way it was");
		for (_ in 0...30) world.update(FRAME);
		check(playing.done, "and then it is done");

		var rocket = emitter("rocket", new BurstClock(1));
		rocket.start.velocityX = 200;
		rocket.children = [
			new ParticleChild("smoke", ParticleChildMoment.LIFE, 60),
			new ParticleChild("flash", ParticleChildMoment.BIRTH, 4)
		];
		var smoke = emitter("smoke");
		smoke.start.life = 5;
		playing = world.play(effect(rocket, smoke, emitter("flash")));
		world.update(FRAME);
		check(playing.simulationOf("flash").count == 4, "a birth can make more");
		for (_ in 0...50) world.update(FRAME);
		var trail = playing.simulationOf("smoke");
		near(trail.count, 50, "a life makes more all the while", 3);
		check(trail.x[0] < 20 && trail.x[trail.count - 1] > 140, "along the way it goes");

		fails(() -> world.play(effect(drop)), "no emitter called 'splash'", "a child with no emitter");
	}

	static function ownChildren():Void
	{
		var spark = emitter("spark", new BurstClock(1));
		spark.start.life = 0.1;
		spark.maxParticles = 20;
		spark.children = [new ParticleChild("spark", ParticleChildMoment.DEATH, 2)];
		var world = newWorld();
		var playing = world.play(effect(spark));
		for (_ in 0...8) world.update(FRAME);
		check(playing.numParticles == 2, "an emitter can be its own child");
		for (_ in 0...8) world.update(FRAME);
		check(playing.numParticles == 4, "and its child's");
		for (_ in 0...60) world.update(FRAME);
		check(playing.numParticles > 4 && playing.numParticles <= 20 && world.numParticles == counted(world), "up to its most");

		var own = emitter("own");
		own.children = [new ParticleChild("own", ParticleChildMoment.BIRTH, 1)];
		fails(() -> world.play(effect(own)), "as they are born", "a particle that bears itself");
	}

	static function theWorldsCap():Void
	{
		var world = newWorld();
		world.maxParticles = 120;
		var spec = emitter(new FillClock(100));
		spec.start.life = [0.2, 1];
		var effects = [for (_ in 0...3) world.play(effect(spec))];
		var under = true;
		for (_ in 0...120)
		{
			world.update(FRAME);
			if (world.numParticles > 120 || world.numParticles != counted(world)) under = false;
		}
		check(under, "a world never goes over its cap, and counts right");
		effects[0].dispose();
		check(world.numParticles == counted(world), "disposing counts");
		effects[1].clear();
		check(world.numParticles == counted(world), "clearing counts");
		world.update(FRAME);
		check(world.numEffects == 2 && world.numParticles == 120, "what one gives up, another takes");
		world.clear();
		check(world.numEffects == 0 && world.numParticles == 0, "a world clears");
	}

	static function sourcesAndTrails():Void
	{
		var spec = emitter(new SteadyClock(600));
		spec.start.life = 5;
		var world = newWorld();
		var playing = world.play(effect(spec));
		world.update(FRAME);
		playing.sourceX = 100;
		world.update(FRAME);
		var simulation = first(playing);
		var between = 0;
		for (index in 0...simulation.count)
		{
			if (simulation.x[index] > 5 && simulation.x[index] < 95) between++;
		}
		check(between >= 7, "a source that moves leaves particles all along its way");
		var was = simulation.count;
		playing.placeSource(5000, 0);
		world.update(FRAME);
		var jumped = true;
		for (index in was...simulation.count)
		{
			if (simulation.x[index] != 5000) jumped = false;
		}
		check(jumped && simulation.count > was, "one put somewhere leaves none on the way");

		spec = emitter(new SteadyClock(600));
		spec.start.velocityX = 600;
		playing = world.play(effect(spec));
		world.update(FRAME);
		simulation = first(playing);
		var apart = true;
		for (index in 1...simulation.count)
		{
			if (Math.abs(simulation.x[index - 1] - simulation.x[index] - 1) > 1e-6) apart = false;
		}
		check(simulation.count > 5 && apart, "those born in one frame are spread along it");
	}

	static function lifecycle():Void
	{
		var spec = emitter(new BurstClock(5));
		spec.start.life = 0.3;
		var world = newWorld();
		var parent = new gx.display.Sprite();
		var playing = world.play(effect(spec));
		parent.addChild(playing);
		var completed = 0;
		playing.addEventListener(Event.COMPLETE, function(_) completed++);
		check(world.numEffects == 1 && playing.numChildren == 1, "a world plays it");
		for (_ in 0...30) world.update(FRAME);
		check(completed == 1 && playing.done, "it says when it is done");
		check(world.numEffects == 0 && parent.numChildren == 0, "and is taken away");
		playing.dispose();
		check(playing.numParticles == 0 && playing.emit(3) == 0, "a disposed effect does nothing");

		spec = emitter(new FillClock(5));
		spec.start.life = 0.3;
		playing = world.play(effect(spec));
		for (_ in 0...60) world.update(FRAME);
		check(!playing.done && playing.numParticles == 5, "weather goes on");
		playing.stop();
		world.update(FRAME);
		check(!playing.done && playing.numParticles > 0, "stopped, its last live on");
		for (_ in 0...30) world.update(FRAME);
		check(playing.done && world.numEffects == 0, "and then it is done");

		playing = world.play(effect(emitter()));
		for (_ in 0...30) world.update(FRAME);
		check(!playing.done, "one only code sets off waits for it");
		playing.emit(1);
		playing.stop();
		for (_ in 0...90) world.update(FRAME);
		check(playing.done, "until it is stopped");
	}

	static function endings():Void
	{
		// One that plays another as it ends, and goes at once
		var world = newWorld();
		var next:ParticleEffect = null;
		var playing = world.play(effect(emitter(new BurstClock(1))));
		playing.addEventListener(Event.COMPLETE, function(_)
		{
			next = world.play(effect(emitter(new FillClock(1))));
			playing.dispose();
		});
		for (_ in 0...64) world.update(FRAME);
		check(next != null && world.numEffects == 1 && next.numParticles == 1, "an ending can play another");

		world.active = false;
		var was = first(next).age[0];
		for (_ in 0...20) world.update(FRAME);
		check(first(next).age[0] == was, "a world that isn't active stands still");
		world.active = true;
		world.destroy();
		check(world.numEffects == 0 && next.numParticles == 0, "a world goes");

		world = newWorld();
		var alone = new ParticleEffect(effect(emitter(new FillClock(3))), world);
		var juggler = new Juggler();
		juggler.add(alone);
		juggler.advanceTime(FRAME);
		check(alone.numParticles == 3 && world.numEffects == 0, "an effect can be a juggler's");
		juggler.add(world);
		juggler.advanceTime(FRAME);

		var smoke = emitter(new SteadyClock(60));
		smoke.start.velocityY = -50;
		var warm = world.play(effect(smoke));
		warm.prewarm(2.0);
		check(warm.numParticles > 50 && first(warm).y[0] != 0, "prewarmed, it has been playing a while");
	}

	static function sameSeedSamePlay():Void
	{
		var spec = emitter(new SteadyClock(120));
		spec.start.speed = [50, 100];
		spec.start.life = [0.2, 1];
		spec.actions = [new Turbulence(80), new Drift(10), new Drag(1)];
		var plays = [];
		for (_ in 0...2)
		{
			var world = newWorld();
			var playing = world.play(effect(spec));
			for (_ in 0...90) world.update(FRAME);
			var simulation = first(playing);
			plays.push([for (index in 0...simulation.count) simulation.x[index] + "," + simulation.y[index]].join(" "));
		}
		check(plays[0] == plays[1] && plays[0].length > 100, "the same seed plays the same");
	}

	static function longFrames():Void
	{
		var spec = emitter();
		spec.start.life = 100;
		spec.actions = [new Gravity(0, 100)];
		var world = newWorld();
		var playing = world.play(effect(spec));
		playing.emit(1);
		world.update(0.2);
		near(first(playing).velocityY[0], 20, "a long frame is all played");
		near(first(playing).y[0], 2.5, "in short steps");
		world.update(60);
		near(first(playing).velocityY[0], 45, "but a stall isn't caught up with");
	}

	static function spareSimulations():Void
	{
		var spec = effect(emitter(new BurstClock(3)));
		var world = newWorld();
		var playing = world.play(spec);
		world.update(FRAME);
		var simulation = first(playing);
		playing.dispose();
		var again = world.play(spec, 70, 0);
		check(first(again) == simulation, "what an effect is done with, the next uses");
		check(again.numParticles == 0 && simulation.time == 0, "as new");
		world.update(FRAME);
		check(again.numParticles == 3 && simulation.x[0] == 70 && world.numParticles == 3, "and it plays");
		check(first(world.play(spec)) != simulation, "each has its own");
	}

	static function gameObjects():Void
	{
		var world = newWorld();
		var carrier = new Carrier();
		carrier.body.setPosition(40, 50);
		var playing = world.play(effect(emitter(new SteadyClock(60))));
		carrier.trail.offsetY = 5;
		carrier.trail.carry(playing);
		check(playing.sourceX == 40 && playing.sourceY == 55, "an object takes up an effect");
		carrier.body.setPosition(80, 50);
		carrier.update(FRAME);
		world.update(FRAME);
		check(playing.sourceX == 80 && carrier.trail.effect == playing, "and carries it");
		carrier.destroy();
		check(!playing.emitting && !playing.done, "and drops it when it goes");

		// As its display, an effect goes where the object does, particles and all, and isn't stretched to the body
		var spec = emitter(new FillClock(5));
		spec.start.speed = 50;
		var glowing = new Glowing(world.play(effect(spec)));
		glowing.body.width = 20;
		glowing.body.height = 30;
		for (_ in 0...10)
		{
			glowing.body.x += 5;
			world.update(FRAME);
			glowing.update(FRAME);
		}
		check(glowing.glow.x == 50 && glowing.glow.numParticles == 5, "an object can have an effect for its display");
		check(glowing.glow.scaleX == 1 && glowing.glow.scaleY == 1, "at its own size");
	}

	static function textures():Void
	{
		var world = newWorld();
		var sheet = page(32, 16);
		var atlas = new TextureAtlas(sheet);
		atlas.addRegion("flake/0", new Rectangle(0, 0, 16, 16));
		atlas.addRegion("flake/1", new Rectangle(16, 0, 16, 16));
		world.addAtlas(atlas);
		world.addTexture("dot", sheet);
		check(world.findTextures("flake/1").length == 1, "a picture by its name");
		check(world.findTextures("flake/").length == 2, "several by how theirs begin");
		check(world.findTextures("dot")[0] == sheet, "or one added on its own");
		fails(() -> world.findTextures("leaf"), "'leaf'", "a picture there isn't");
		var spec = emitter(new FillClock(2));
		spec.frames = ["flake/", "dot"];
		spec.blend = BlendMode.ADD;
		var simulation = first(world.play(effect(spec)));
		check(simulation.batch.textureVariants.length == 3 && simulation.batch.blendMode == BlendMode.ADD, "an emitter shows them all");
		check(simulation.capacity == 2, "and has room for what it asks");
		check(simulation.batch.drawMode == ParticleEmitterDrawMode.AUTO, "drawn as the runtime can");
		simulation.effect.dispose();
		world.drawMode = ParticleEmitterDrawMode.BATCHED;
		check(first(world.play(effect(spec))).batch.drawMode == ParticleEmitterDrawMode.BATCHED, "or as its world says");
	}

	/** Particles of an emitter with `actions`, `seconds` on. **/
	static function run(actions:Array<ParticleAction>, seconds:Float, ?set:ParticleEmitterSpec->Void, frame:Float = FRAME, count:Int = 1):ParticleSimulation
	{
		var spec = emitter();
		spec.actions = actions;
		if (set != null) set(spec);
		var world = newWorld();
		var playing = world.play(effect(spec));
		playing.emit(count);
		for (_ in 0...Math.round(seconds / frame)) world.update(frame);
		return first(playing);
	}

	/** How many particles a world's effects have between them. **/
	static function counted(world:ParticleWorld):Int
	{
		var sum = 0;
		for (effect in world.effects)
		{
			if (effect != null) sum += effect.numParticles;
		}
		return sum;
	}

	static function page(width:Int, height:Int):Texture
	{
		return new Texture(new TextureData(width, height, null, false));
	}
}
