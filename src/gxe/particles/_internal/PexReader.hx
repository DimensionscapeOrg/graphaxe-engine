package gxe.particles._internal;

import gx.assets.ParticleEffectAsset;
import gx.display.BlendMode;
import gx.errors.ArgumentError;
import gxe.particles.ParticleEffectSpec;
import gxe.particles.ParticleEmitterSpec;
import gxe.particles.ParticleRange;
import gxe.particles.actions.Gravity;
import gxe.particles.clocks.SteadyClock;
import gxe.particles.zones.RectangleZone;

/**
 * Reads a Particle Designer file (`.pex`), as Starling's particle system plays one.
 */
class PexReader
{
	private static final DEGREES:Float = Math.PI / 180.0;

	/** Its emitter types: particles that fly from the source, or that circle it. */
	private static inline var RADIAL:Int = 1;

	// OpenGL's blend factors
	private static inline var ONE:Int = 1;
	private static inline var ONE_MINUS_SOURCE_COLOR:Int = 0x301;
	private static inline var DESTINATION_COLOR:Int = 0x306;

	private var values:Map<String, Xml> = new Map();

	public static function read(asset:ParticleEffectAsset):ParticleEffectSpec
	{
		return new PexReader(asset.config).effect(asset);
	}

	private function new(config:Xml)
	{
		var root = config != null && config.nodeType == Xml.Document ? config.firstElement() : config;
		if (root == null || root.nodeName != "particleEmitterConfig") throw new ArgumentError("A .pex file should hold a particleEmitterConfig.");
		// Editors disagree on capitals: FinishParticleSizeVariance, finishParticleSizeVariance
		for (element in root.elements()) values.set(element.nodeName.toLowerCase(), element);
	}

	private function effect(asset:ParticleEffectAsset):ParticleEffectSpec
	{
		var emitter = new ParticleEmitterSpec();
		emitter.textures = [asset.texture];
		emitter.blend = blend();

		var life = Math.max(number("particleLifeSpan"), 0.01);
		var most = Std.int(number("maxParticles"));
		var duration = number("duration", -1.0);
		emitter.maxParticles = most > 0 ? most : 1;
		emitter.clock = new SteadyClock(emitter.maxParticles / life, duration > 0.0 ? duration : 0.0);
		emitter.zone = new RectangleZone(number("sourcePositionVariance", 0.0, "x") * 2.0, number("sourcePositionVariance", 0.0, "y") * 2.0);

		var start = emitter.start;
		start.life = varied("particleLifeSpan", "particleLifespanVariance");
		start.rotation = varied("rotationStart", "rotationStartVariance", DEGREES);
		var width = asset.texture.frameWidth;
		// Starling keeps particles from vanishing: a tenth of a pixel at least
		var least = 0.1 / width;
		start.scale = atLeast(varied("startParticleSize", "startParticleSizeVariance", 1.0 / width), least);

		var angle = varied("angle", "angleVariance", DEGREES);
		if (Std.int(number("emitterType")) == RADIAL)
		{
			emitter.actions.push(new PexOrbit(angle, varied("rotatePerSecond", "rotatePerSecondVariance", DEGREES), varied("maxRadius", "maxRadiusVariance"),
				varied("minRadius", "minRadiusVariance")));
		}
		else
		{
			start.speed = varied("speed", "speedVariance");
			start.angle = angle;
			var gravityX = number("gravity", 0.0, "x"), gravityY = number("gravity", 0.0, "y");
			if (gravityX != 0.0 || gravityY != 0.0) emitter.actions.push(new Gravity(gravityX, gravityY));
			var radial = varied("radialAcceleration", "radialAccelVariance"), tangential = varied("tangentialAcceleration", "tangentialAccelVariance");
			if (radial.min != 0.0 || radial.max != 0.0 || tangential.min != 0.0 || tangential.max != 0.0)
			{
				emitter.actions.push(new PexAcceleration(radial, tangential));
			}
		}

		var look = new PexLook();
		look.scale = atLeast(varied("finishParticleSize", "finishParticleSizeVariance", 1.0 / width), least);
		look.rotation = varied("rotationEnd", "rotationEndVariance", DEGREES);
		look.from = color("startColor");
		look.to = color("finishColor");
		emitter.actions.push(look);
		return new ParticleEffectSpec([emitter]);
	}

	private function blend():BlendMode
	{
		var source = Std.int(number("blendFuncSource", ONE)), destination = Std.int(number("blendFuncDestination", 0.0));
		return switch (destination)
		{
			case ONE: BlendMode.ADD;
			case ONE_MINUS_SOURCE_COLOR: BlendMode.SCREEN;
			default: source == DESTINATION_COLOR ? BlendMode.MULTIPLY : BlendMode.NORMAL;
		};
	}

	private function color(name:String):Array<ParticleRange>
	{
		return [for (channel in ["red", "green", "blue", "alpha"]) varied(name, name + "Variance", 1.0, channel)];
	}

	private function varied(name:String, variance:String, unit:Float = 1.0, attribute:String = "value"):ParticleRange
	{
		var middle = number(name, 0.0, attribute) * unit, reach = Math.abs(number(variance, 0.0, attribute) * unit);
		return new ParticleRange(middle - reach, middle + reach);
	}

	private function number(name:String, otherwise:Float = 0.0, attribute:String = "value"):Float
	{
		var element = values.get(name.toLowerCase());
		var number = element != null ? Std.parseFloat(element.get(attribute)) : Math.NaN;
		return Math.isNaN(number) ? otherwise : number;
	}

	private static function atLeast(range:ParticleRange, least:Float):ParticleRange
	{
		return new ParticleRange(Math.max(range.min, least), Math.max(range.max, least));
	}
}
