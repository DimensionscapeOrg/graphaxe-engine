package;

import gx.assets.ParticleEffectAsset;
import gx.display.BlendMode;
import gx.errors.ArgumentError;
import gx.textures.Texture;
import gx.textures.TextureData;
import gxe.particles.ParticleChild;
import gxe.particles.ParticleEffectSpec;
import gxe.particles.ParticleFrame;
import gxe.particles.ParticleSimulation;
import gxe.particles.ParticleWorld;
import gxe.particles.actions.*;
import gxe.particles.clocks.*;
import gxe.particles.zones.*;
import gxe.utils.Random;

/** An action a game might write. **/
private class Lift extends ParticleAction
{
	public var strength:Float;

	public function new(strength:Float)
	{
		super(ParticleStage.FORCE);
		this.strength = strength;
	}

	public function run(simulation:ParticleSimulation, step:Float):Void {}
}

/**
	Particle effects from files: JSON, every field of it and every mistake, and Particle Designer's `.pex`. Run with
	`-cp tests -lib graphaxe-engine -main ParticleDataSmoke` on Neko.
**/
@:access(gxe.particles.ParticleEffect)
class ParticleDataSmoke
{
	static inline var FRAME = 1 / 60;

	static var checks = 0;
	static var failures:Array<String> = [];

	public static function main():Void
	{
		json();
		jsonDefaults();
		jsonMistakes();
		pexGravity();
		pexRadial();
		pexBlends();
		if (failures.length > 0) throw failures.join("\n");
		Sys.println('ParticleDataSmoke: $checks checks passed');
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
		check(message != null && message.indexOf(words) >= 0, '$label: expected an error saying "$words", was $message');
	}

	static function newWorld():ParticleWorld
	{
		var world = new ParticleWorld();
		world.random = new Random(7);
		return world;
	}

	static function json():Void
	{
		var spec = ParticleEffectSpec.fromJson('{
			"comment": "Every field there is",
			"emitters": [
				{
					"name": "rocket", "frames": ["spark", "dot"], "blend": "add", "max": 40, "essential": true,
					"clock": {"type": "burst", "count": [2, 4], "times": 3, "interval": 0.5, "delay": 1},
					"zone": {"type": "rectangle", "width": 20, "height": 10, "x": 1, "y": 2, "edge": true},
					"start": {"life": [1, 2], "velocity": {"x": [-6, 6], "y": -100, "speed": 50, "angle": [0, 90], "outward": 5}, "scale": 0.5,
						"rotation": [0, 180], "spin": 90, "alpha": [0.5, 1], "color": ["#FF0000", "#00ff00"], "mass": 3, "frame": "cycle"},
					"actions": [
						{"type": "gravity", "y": 200},
						{"type": "wind", "strength": 0.5},
						{"type": "drag", "amount": 2},
						{"type": "speedLimit", "limit": 300},
						{"type": "turbulence", "strength": 12, "size": 160},
						{"type": "drift", "strength": 3},
						{"type": "pull", "strength": 10, "swirl": 5, "reach": 100},
						{"type": "path", "points": [[0, 0], [10, 20]], "speed": 50},
						{"type": "bounce", "line": [-100, 50, 100, 50], "bounce": 0.4, "friction": 0.1},
						{"type": "bounce", "box": [0, 0, 100, 50]},
						{"type": "bounce", "circle": [0, 0, 30]},
						{"type": "die", "zone": {"type": "ellipse", "radius": 200}, "outside": true},
						{"type": "keepInView"},
						{"type": "alpha", "keys": [[0, 0], [0.1, 1], [1, 0]]},
						{"type": "scale", "keys": [1, 2], "ease": "easeOut"},
						{"type": "color", "colors": ["#FFFFFF", "#000000"]},
						{"type": "faceTravel", "textureAngle": 90, "stretch": 0.01},
						{"type": "flipbook", "fps": 12, "loop": false},
						{"type": "faceTravel", "mirror": true},
						{"type": "pulse", "rate": [0.5, 2], "least": -1}
					],
					"children": [{"on": "death", "emitter": "spark", "count": [3, 5], "chance": 0.5, "inherit": 0.2}]
				},
				{"name": "spark", "zone": {"type": "sector", "radius": [5, 10], "angle": [0, 90]}}
			]
		}');
		check(spec.emitters.length == 2 && spec.emitter("spark") == spec.emitters[1], "every emitter");
		var rocket = spec.emitters[0], start = rocket.start;
		check(rocket.frames.join(",") == "spark,dot" && rocket.blend == BlendMode.ADD && rocket.maxParticles == 40 && rocket.essential, "an emitter's fields");
		var burst:BurstClock = cast rocket.clock;
		check(burst.count.min == 2 && burst.count.max == 4 && burst.times == 3 && burst.interval == 0.5 && burst.delay == 1, "a clock's fields");
		var box:RectangleZone = cast rocket.zone;
		check(box.width == 20 && box.height == 10 && box.x == 1 && box.y == 2 && box.edge, "a zone's fields");
		check(start.life.max == 2 && start.velocityX.min == -6 && start.velocityY.min == -100 && start.outward.max == 5, "a start's fields");
		near(start.angle.max, Math.PI * 0.5, "angles are in degrees");
		near(start.spin.max, Math.PI * 0.5, "spins too");
		check(start.colors.join(",") == '${0xFF0000},${0x00FF00}' && start.frame == ParticleFrame.CYCLE && start.mass.max == 3, "its colours");
		check(rocket.actions.length == 20, "every action");
		near((cast rocket.actions[16] : FaceTravel).textureAngle, Math.PI * 0.5, "an action's angle");
		check((cast rocket.actions[18] : FaceTravel).mirror, "an action's flag");
		var pulse:Pulse = cast rocket.actions[19];
		check(pulse.rate.min == 0.5 && pulse.rate.max == 2 && pulse.least == -1, "an action's range");
		near((cast rocket.actions[13] : AlphaOverLife).curve.at(0.05), 0.5, "a curve's times", 0.01);
		check((cast rocket.actions[14] : ScaleOverLife).curve.at(0.5) > 1.6, "a curve's ease");
		var child = rocket.children[0];
		check(child.on == ParticleChildMoment.DEATH && child.chance == 0.5 && child.inherit == 0.2 && child.count.max == 5, "a child's fields");

		var world = newWorld();
		world.addTexture("spark", page(4, 4));
		world.addTexture("dot", page(4, 4));
		world.view.setTo(-100, -100, 200, 200);
		var playing = world.play(spec);
		var most = 0;
		for (_ in 0...400)
		{
			world.update(FRAME);
			if (playing.numParticles > most) most = playing.numParticles;
		}
		check(most >= 2 && playing.done && world.numParticles == 0, "and it all plays");

		// The asset manager hands over JSON already read
		var read = ParticleEffectSpec.fromJson({emitters: [{clock: {type: "steady", rate: 5.5}}]});
		near((cast read.emitters[0].clock : SteadyClock).rate, 5.5, "JSON already parsed");
		ParticleEffectSpec.registerAction("lift", function(data) return new Lift(data.strength));
		read = ParticleEffectSpec.fromJson('{"emitters": [{"actions": [{"type": "lift", "strength": 7}]}]}');
		check((cast read.emitters[0].actions[0] : Lift).strength == 7, "a game's own action");
	}

	static function jsonDefaults():Void
	{
		var emitter = ParticleEffectSpec.fromJson('{"emitters": [{"frames": "leaf/", "start": {"color": "#123456"}}]}').emitters[0];
		check(emitter.clock == null && Std.isOfType(emitter.zone, PointZone) && emitter.blend == BlendMode.NORMAL, "an emitter needs nothing");
		check(emitter.frames.join(",") == "leaf/" && emitter.start.colors.join(",") == '${0x123456}', "one of a thing needs no list");
		check(emitter.start.life.min == 1 && emitter.start.angle.max > 6, "what isn't given is as it is in code");
		var zones = ['{"type": "point"}', '{"type": "line", "x1": 0, "y1": 0, "x2": 5, "y2": 5}', '{"type": "ring", "radius": 10}', '{"type": "view", "margin": 4}'];
		var kinds:Array<Class<Dynamic>> = [PointZone, LineZone, EllipseZone, ViewZone];
		for (index in 0...zones.length)
		{
			var zone = ParticleEffectSpec.fromJson('{"emitters": [{"zone": ${zones[index]}}]}').emitters[0].zone;
			check(Std.isOfType(zone, kinds[index]), zones[index]);
		}
		check((cast ParticleEffectSpec.fromJson('{"emitters": [{"clock": {"type": "fill", "count": 9}}]}').emitters[0].clock : FillClock).count == 9, "a fill clock");
	}

	static function jsonMistakes():Void
	{
		function wrong(json:String, words:String):Void
		{
			fails(() -> ParticleEffectSpec.fromJson(json), words, json);
		}
		wrong("{", "isn't JSON");
		wrong("[]", "should be an object");
		wrong("{}", "emitters: ");
		wrong('{"emitters": [{"clok": {}}]}', "emitters[0].clok: there is no such field");
		wrong('{"emitters": [{}, {"clock": {"type": "fill"}}]}', "emitters[1].clock.count: it is missing");
		wrong('{"emitters": [{"clock": {"type": "fill", "count": 2.5}}]}', "emitters[0].clock.count: it should be a whole number");
		wrong('{"emitters": [{"clock": {"type": "fill", "count": "many"}}]}', "emitters[0].clock.count: it should be a number");
		wrong('{"emitters": [{"clock": {"type": "often"}}]}', "there is no clock 'often'");
		wrong('{"emitters": [{"clock": {"rate": 4}}]}', "emitters[0].clock.type: it should be text");
		wrong('{"emitters": [{"zone": {"type": "blob"}}]}', "there is no zone 'blob'");
		wrong('{"emitters": [{"blend": "glow"}]}', "there is no blend mode 'glow'");
		wrong('{"emitters": [{"essential": 1}]}', "emitters[0].essential: it should be true or false");
		wrong('{"emitters": [{"start": {"life": "long"}}]}', "emitters[0].start.life: it should be a number, or two");
		wrong('{"emitters": [{"start": {"velocity": {"z": 1}}}]}', "emitters[0].start.velocity.z: there is no such field");
		wrong('{"emitters": [{"start": {"color": "red"}}]}', "#RRGGBB");
		wrong('{"emitters": [{"start": {"frame": "last"}}]}', "'last' isn't random, first or cycle");
		wrong('{"emitters": [{"actions": [{"type": "explode"}]}]}', "emitters[0].actions[0].type: there is no action 'explode'");
		wrong('{"emitters": [{"actions": [{"type": "alpha", "keys": [[0.5, 1], [0.2, 0]]}]}]}', "actions[0].keys: A particle curve's times must rise");
		wrong('{"emitters": [{"actions": [{"type": "alpha", "keys": [[0.5, 1], 0]}]}]}', "either every one should have a time, or none");
		wrong('{"emitters": [{"actions": [{"type": "alpha"}]}]}', "actions[0].keys: it should be a list");
		wrong('{"emitters": [{"actions": [{"type": "alpha", "keys": [1, 0], "ease": "bouncy"}]}]}', "there is no easing 'bouncy'");
		wrong('{"emitters": [{"actions": [{"type": "color"}]}]}', "actions[0].colors: it should be a list");
		wrong('{"emitters": [{"actions": [{"type": "bounce"}]}]}', "a line, a box or a circle");
		wrong('{"emitters": [{"actions": [{"type": "die"}]}]}', "actions[0].zone: it needs one");
		wrong('{"emitters": [{"actions": {"type": "drag"}}]}', "emitters[0].actions: it should be a list");
		wrong('{"emitters": [{"children": [{"on": "death", "emitter": "ash", "count": 1}]}]}', "emitters[0].children[0].emitter: there is no emitter called 'ash'");
	}

	/** A file as Particle Designer writes it, with capitals where editors disagree on them. **/
	static function file(type:Int, more:String, source:Int = 770, destination:Int = 1):ParticleEffectAsset
	{
		return new ParticleEffectAsset(Xml.parse('<?xml version="1.0"?><particleEmitterConfig>
			<texture name="fire.png"/><sourcePosition x="300" y="300"/><sourcePositionVariance x="10.00" y="4.00"/>
			<speed value="100.00"/><speedVariance value="30.00"/><particleLifeSpan value="2.0000"/><particleLifespanVariance value="1.9000"/>
			<angle value="270.00"/><angleVariance value="2.00"/><gravity x="0.00" y="50.00"/>
			<startColor red="1.00" green="0.31" blue="0.00" alpha="0.62"/><startColorVariance red="0" green="0" blue="0" alpha="0"/>
			<finishColor red="0.50" green="0.31" blue="0.00" alpha="0.00"/><finishColorVariance red="0" green="0" blue="0" alpha="0"/>
			<maxParticles value="500"/><startParticleSize value="64.00"/><startParticleSizeVariance value="0.00"/>
			<finishParticleSize value="16.00"/><FinishParticleSizeVariance value="0.00"/><duration value="-1.00"/><emitterType value="$type"/>
			<blendFuncSource value="$source"/><blendFuncDestination value="$destination"/><rotationStart value="0"/><rotationEnd value="90"/>$more
			</particleEmitterConfig>'), page(32, 32));
	}

	static function pexGravity():Void
	{
		var spec = ParticleEffectSpec.fromPex(file(0, '<radialAcceleration value="20"/><tangentialAcceleration value="30"/>'));
		var emitter = spec.emitters[0];
		check(emitter.maxParticles == 500 && emitter.blend == BlendMode.ADD, "a .pex file's cap and blend");
		near((cast emitter.clock : SteadyClock).rate, 250, "its rate");
		check((cast emitter.clock : SteadyClock).duration == 0, "which goes on");
		near(emitter.start.life.min, 0.1, "its lives");
		near(emitter.start.life.max, 3.9, "either way");
		near(emitter.start.speed.max, 130, "its speeds");
		near(emitter.start.angle.min, 268 * Math.PI / 180, "its angles");
		near(emitter.start.scale.max, 2, "its sizes, by its texture's");
		check((cast emitter.zone : RectangleZone).width == 20, "where it is born");

		emitter.start.life = 2;
		var world = newWorld();
		var playing = world.play(spec, 100, 100);
		for (_ in 0...60) world.update(FRAME);
		var simulation = playing.simulations[0];
		near(simulation.count, 250, "it plays", 2);
		// The oldest is a second into its two
		near(simulation.age[0], 1, "each ages", 0.02);
		near(simulation.quads.scaleX[0], 1.25, "its size goes from first to last", 0.02);
		near(simulation.quads.alpha[0], 0.31, "and its alpha", 0.01);
		near(simulation.quads.red[0], 0.75, "and its colour", 0.01);
		near(simulation.rotation[0], Math.PI * 0.25, "and its angle", 0.02);
		check(simulation.y[0] < 50, "and it rises");

		// Alone, each acceleration does as Starling's does: away from the source, and round it by the right
		spec = ParticleEffectSpec.fromPex(file(0, '<sourcePositionVariance x="0" y="0"/><speed value="0"/><speedVariance value="0"/><gravity x="100" y="0"/><tangentialAcceleration value="80"/>'));
		spec.emitters[0].start.life = 2;
		playing = world.play(spec, 100, 100);
		for (_ in 0...30) world.update(FRAME);
		check(playing.simulations[0].velocityY[0] > 0 && playing.simulations[0].velocityX[0] > 0, "round to the right");
		check(ParticleEffectSpec.fromPex(file(0, '<duration value="3"/>')).emitters[0].clock.most(1) < 1e6, "one that stops");
	}

	static function pexRadial():Void
	{
		var spec = ParticleEffectSpec.fromPex(file(1,
			'<maxRadius value="80"/><minRadius value="0"/><rotatePerSecond value="90"/><rotatePerSecondVariance value="0"/>'));
		spec.emitters[0].start.life = 2;
		var world = newWorld();
		var playing = world.play(spec, 100, 100);
		for (_ in 0...60) world.update(FRAME);
		var simulation = playing.simulations[0];
		var dx = simulation.x[0] - 100, dy = simulation.y[0] - 100;
		near(Math.sqrt(dx * dx + dy * dy), 80 * (1 - simulation.age[0] / 2), "a radial one closes in", 0.01);
		// From 270 degrees, which Starling measures from the far side, a second at 90 a second
		check(dx < 0 && Math.abs(dy) < 4, "and goes round");
		fails(() -> ParticleEffectSpec.fromPex(new ParticleEffectAsset(Xml.parse("<plist/>"), page(4, 4))), "particleEmitterConfig", "another kind of file");
	}

	static function pexBlends():Void
	{
		check(ParticleEffectSpec.fromPex(file(0, "", 1, 771)).emitters[0].blend == BlendMode.NORMAL, "one over another");
		check(ParticleEffectSpec.fromPex(file(0, "", 1, 769)).emitters[0].blend == BlendMode.SCREEN, "screen");
		check(ParticleEffectSpec.fromPex(file(0, "", 774, 771)).emitters[0].blend == BlendMode.MULTIPLY, "multiply");
	}

	static function page(width:Int, height:Int):Texture
	{
		return new Texture(new TextureData(width, height, null, false));
	}
}
