package gxe.particles._internal;

import gx.display.BlendMode;
import gx.errors.ArgumentError;
import gx.math.Point;
import gx.motion.tween.Ease;
import gx.motion.tween.Transitions;
import gxe.particles.ParticleChild.ParticleChildMoment;
import gxe.particles.ParticleCurve;
import gxe.particles.ParticleEffectSpec;
import gxe.particles.ParticleEmitterSpec;
import gxe.particles.ParticleFrame;
import gxe.particles.ParticleRange;
import gxe.particles.ParticleStart;
import gxe.particles.actions.AlphaOverLife;
import gxe.particles.actions.BounceInBox;
import gxe.particles.actions.BounceOffCircle;
import gxe.particles.actions.BounceOffLine;
import gxe.particles.actions.ColorOverLife;
import gxe.particles.actions.DieInZone;
import gxe.particles.actions.Drag;
import gxe.particles.actions.Drift;
import gxe.particles.actions.FaceTravel;
import gxe.particles.actions.Flipbook;
import gxe.particles.actions.FollowPath;
import gxe.particles.actions.Gravity;
import gxe.particles.actions.KeepInView;
import gxe.particles.actions.ParticleAction;
import gxe.particles.actions.Pull;
import gxe.particles.actions.Pulse;
import gxe.particles.actions.ScaleOverLife;
import gxe.particles.actions.SpeedLimit;
import gxe.particles.actions.Turbulence;
import gxe.particles.actions.Wind;
import gxe.particles.clocks.BurstClock;
import gxe.particles.clocks.FillClock;
import gxe.particles.clocks.ParticleClock;
import gxe.particles.clocks.SteadyClock;
import gxe.particles.zones.EllipseZone;
import gxe.particles.zones.LineZone;
import gxe.particles.zones.ParticleZone;
import gxe.particles.zones.PointZone;
import gxe.particles.zones.RectangleZone;
import gxe.particles.zones.SectorZone;
import gxe.particles.zones.ViewZone;
import haxe.Json;

/**
 * Reads an effect from JSON. Angles are in degrees there, where a person writes them, and colours are `"#RRGGBB"`.
 * Anything wrong is an error that names the field, and so is a field it doesn't know, so a misspelt one is found.
 */
class ParticleJson
{
	private static final DEGREES:Float = Math.PI / 180.0;

	private static var customActions:Map<String, Dynamic->ParticleAction> = new Map();

	public static function registerAction(type:String, read:Dynamic->ParticleAction):Void
	{
		customActions.set(type, read);
	}

	public static function read(data:Dynamic):ParticleEffectSpec
	{
		if (Std.isOfType(data, String))
		{
			try
			{
				data = Json.parse(data);
			}
			catch (error:Dynamic)
			{
				throw new ArgumentError("A particle effect isn't JSON: " + Std.string(error));
			}
		}
		var fields = new JsonFields(data, "");
		var effect = new ParticleEffectSpec([for (emitter in fields.list("emitters")) readEmitter(emitter)]);
		fields.done();
		if (effect.emitters.length == 0) throw new ArgumentError("emitters: a particle effect needs at least one.");
		for (index in 0...effect.emitters.length)
		{
			var children = effect.emitters[index].children;
			for (child in 0...children.length)
			{
				if (effect.emitter(children[child].emitter) == null)
				{
					throw new ArgumentError("emitters[" + index + "].children[" + child + "].emitter: there is no emitter called '" + children[child].emitter + "'.");
				}
			}
		}
		return effect;
	}

	private static function readEmitter(fields:JsonFields):ParticleEmitterSpec
	{
		var emitter = new ParticleEmitterSpec(fields.text("name", null));
		if (fields.has("frames")) emitter.frames = fields.texts("frames");
		if (fields.has("blend"))
		{
			var blend:BlendMode = fields.text("blend");
			if (!BlendMode.isValid(blend)) fields.fail("blend", "there is no blend mode '" + blend + "'");
			emitter.blend = blend;
		}
		emitter.maxParticles = fields.integer("max", 0);
		emitter.essential = fields.flag("essential", false);
		var clock = fields.object("clock");
		if (clock != null) emitter.clock = readClock(clock);
		var zone = fields.object("zone");
		if (zone != null) emitter.zone = readZone(zone);
		var start = fields.object("start");
		if (start != null) readStart(start, emitter.start);
		emitter.actions = [for (action in fields.list("actions")) readAction(action)];
		emitter.children = [for (child in fields.list("children")) readChild(child)];
		fields.done();
		return emitter;
	}

	private static function readClock(fields:JsonFields):ParticleClock
	{
		var clock:ParticleClock = switch (fields.text("type"))
		{
			case "steady": new SteadyClock(fields.number("rate"), fields.number("duration", 0.0));
			case "burst": new BurstClock(fields.range("count"), fields.integer("times", 1), fields.number("interval", 1.0));
			case "fill": new FillClock(fields.integer("count"));
			case other: fields.fail("type", "there is no clock '" + other + "'; there are steady, burst and fill");
		};
		clock.delay = fields.number("delay", 0.0);
		fields.done();
		return clock;
	}

	private static function readZone(fields:JsonFields):ParticleZone
	{
		var x = fields.number("x", 0.0), y = fields.number("y", 0.0);
		var zone:ParticleZone = switch (fields.text("type"))
		{
			case "point": new PointZone(x, y);
			case "line": new LineZone(fields.number("x1"), fields.number("y1"), fields.number("x2"), fields.number("y2"));
			case "rectangle": new RectangleZone(fields.number("width"), fields.number("height"), x, y, fields.flag("edge", false));
			case "ellipse":
				var radius = fields.has("radius") ? fields.number("radius") : 0.0;
				new EllipseZone(fields.number("radiusX", radius), fields.number("radiusY", radius), x, y, fields.number("hollow", 0.0));
			case "ring":
				var radius = fields.has("radius") ? fields.number("radius") : 0.0;
				new EllipseZone(fields.number("radiusX", radius), fields.number("radiusY", radius), x, y, 1.0);
			case "sector":
				var radius = fields.range("radius"), angle = fields.range("angle", DEGREES);
				new SectorZone(radius.min, radius.max, angle.min, angle.max, x, y);
			case "view": new ViewZone(fields.number("margin", 0.0));
			case other: fields.fail("type", "there is no zone '" + other + "'; there are point, line, rectangle, ellipse, ring, sector and view");
		};
		fields.done();
		return zone;
	}

	private static function readStart(fields:JsonFields, start:ParticleStart):Void
	{
		if (fields.has("life")) start.life = fields.range("life");
		var velocity = fields.object("velocity");
		if (velocity != null)
		{
			if (velocity.has("x")) start.velocityX = velocity.range("x");
			if (velocity.has("y")) start.velocityY = velocity.range("y");
			if (velocity.has("speed")) start.speed = velocity.range("speed");
			if (velocity.has("angle")) start.angle = velocity.range("angle", DEGREES);
			if (velocity.has("outward")) start.outward = velocity.range("outward");
			velocity.done();
		}
		if (fields.has("scale")) start.scale = fields.range("scale");
		if (fields.has("rotation")) start.rotation = fields.range("rotation", DEGREES);
		if (fields.has("spin")) start.spin = fields.range("spin", DEGREES);
		if (fields.has("alpha")) start.alpha = fields.range("alpha");
		if (fields.has("color")) start.colors = fields.colors("color");
		if (fields.has("mass")) start.mass = fields.range("mass");
		if (fields.has("frame"))
		{
			start.frame = switch (fields.text("frame"))
			{
				case "random": ParticleFrame.RANDOM;
				case "first": ParticleFrame.FIRST;
				case "cycle": ParticleFrame.CYCLE;
				case other: fields.fail("frame", "'" + other + "' isn't random, first or cycle");
			};
		}
		fields.done();
	}

	private static function readAction(fields:JsonFields):ParticleAction
	{
		var type = fields.text("type");
		var custom = customActions.get(type);
		if (custom != null) return custom(fields.data);

		var action:ParticleAction = switch (type)
		{
			case "gravity": new Gravity(fields.number("x", 0.0), fields.number("y", 0.0));
			case "wind": new Wind(fields.number("strength", 1.0));
			case "drag": new Drag(fields.number("amount"));
			case "speedLimit": new SpeedLimit(fields.number("limit"));
			case "turbulence": new Turbulence(fields.number("strength"), fields.number("size", 120.0), fields.number("speed", 1.0));
			case "drift": new Drift(fields.number("strength"));
			case "pull":
				new Pull(fields.number("strength", 0.0), fields.number("swirl", 0.0), fields.number("x", 0.0), fields.number("y", 0.0), fields.number("reach", 0.0));
			case "path":
				new FollowPath(fields.points("points"), fields.number("speed"), fields.number("steer", 4.0), fields.number("near", 12.0), fields.flag("loop", false));
			case "bounce": readBounce(fields);
			case "die":
				var zone = fields.object("zone");
				if (zone == null) fields.fail("zone", "it needs one");
				new DieInZone(readZone(zone), fields.flag("outside", false));
			case "keepInView": new KeepInView(fields.number("margin", 32.0));
			case "alpha": new AlphaOverLife(fields.curve());
			case "scale": new ScaleOverLife(fields.curve());
			case "color": new ColorOverLife(fields.colors("colors"), fields.times("colors"), fields.ease());
			case "faceTravel": new FaceTravel(fields.number("textureAngle", 0.0) * DEGREES, fields.number("stretch", 0.0), fields.flag("mirror", false));
			case "pulse": new Pulse(fields.range("rate"), fields.number("least", 0.0));
			case "flipbook": new Flipbook(fields.number("fps", 0.0), fields.flag("loop", true));
			case other: fields.fail("type", "there is no action '" + other + "'");
		};
		fields.done();
		return action;
	}

	private static function readBounce(fields:JsonFields):ParticleAction
	{
		var bounce = fields.number("bounce", 0.5);
		if (fields.has("line"))
		{
			var line = fields.numbers("line", 4);
			return new BounceOffLine(line[0], line[1], line[2], line[3], bounce, fields.number("friction", 0.0));
		}
		if (fields.has("box"))
		{
			var box = fields.numbers("box", 4);
			return new BounceInBox(box[2], box[3], box[0], box[1], bounce);
		}
		if (fields.has("circle"))
		{
			var circle = fields.numbers("circle", 3);
			return new BounceOffCircle(circle[2], circle[0], circle[1], bounce);
		}
		return fields.fail("", "a bounce needs a line, a box or a circle");
	}

	private static function readChild(fields:JsonFields):ParticleChild
	{
		var moment = switch (fields.text("on"))
		{
			case "birth": ParticleChildMoment.BIRTH;
			case "life": ParticleChildMoment.LIFE;
			case "death": ParticleChildMoment.DEATH;
			case other: fields.fail("on", "'" + other + "' isn't birth, life or death");
		};
		var child = new ParticleChild(fields.text("emitter"), moment, fields.range("count"));
		child.chance = fields.number("chance", 1.0);
		child.inherit = fields.number("inherit", 0.0);
		fields.done();
		return child;
	}
}

/**
 * The fields of one JSON object, and where it is in the file.
 */
private class JsonFields
{
	public var data(default, null):Dynamic;

	private var path:String;
	private var known:Array<String> = [];

	public function new(data:Dynamic, path:String)
	{
		this.data = data;
		this.path = path;
		if (data == null || !Reflect.isObject(data) || Std.isOfType(data, String) || Std.isOfType(data, Array)) fail("", "it should be an object");
	}

	public function fail<T>(field:String, what:String):T
	{
		var at = path == "" ? field : (field == "" ? path : path + "." + field);
		throw new ArgumentError((at == "" ? "A particle effect" : at) + ": " + what + ".");
	}

	/** Every field there is has been read, so one that hasn't been is a mistake. */
	public function done():Void
	{
		for (field in Reflect.fields(data))
		{
			// A comment, in a format that has none
			if (known.indexOf(field) < 0 && field != "comment") fail(field, "there is no such field here; there are " + known.join(", "));
		}
	}

	public function has(field:String):Bool
	{
		return value(field) != null;
	}

	public function number(field:String, ?otherwise:Float):Float
	{
		var value:Dynamic = value(field);
		if (value == null) return otherwise != null ? otherwise : fail(field, "it is missing, and should be a number");
		return isNumber(value) ? value : fail(field, "it should be a number");
	}

	public function integer(field:String, ?otherwise:Int):Int
	{
		var number = number(field, otherwise);
		var whole = Math.round(number);
		return whole == number ? whole : fail(field, "it should be a whole number");
	}

	public function flag(field:String, otherwise:Bool):Bool
	{
		var value:Dynamic = value(field);
		if (value == null) return otherwise;
		return Std.isOfType(value, Bool) ? value : fail(field, "it should be true or false");
	}

	public function text(field:String, ?otherwise:String):String
	{
		var value:Dynamic = value(field);
		if (value == null && field == "name") return otherwise;
		return Std.isOfType(value, String) ? value : fail(field, "it should be text");
	}

	/** One text, or a list of them. */
	public function texts(field:String):Array<String>
	{
		var value:Dynamic = value(field);
		if (Std.isOfType(value, String)) return [value];
		if (!Std.isOfType(value, Array)) return fail(field, "it should be text, or a list of it");
		var list:Array<Dynamic> = value;
		for (each in list)
		{
			if (!Std.isOfType(each, String)) fail(field, "it should be text, or a list of it");
		}
		return cast list;
	}

	public function numbers(field:String, length:Int):Array<Float>
	{
		var value:Dynamic = value(field);
		var list:Array<Dynamic> = Std.isOfType(value, Array) ? value : [];
		if (list.length != length) return fail(field, "it should be " + length + " numbers");
		return [for (each in list) isNumber(each) ? each : fail(field, "it should be " + length + " numbers")];
	}

	/** A number, or a pair of them. */
	public function range(field:String, unit:Float = 1.0):ParticleRange
	{
		var value:Dynamic = value(field);
		if (isNumber(value)) return (value : Float) * unit;
		var list:Array<Dynamic> = Std.isOfType(value, Array) ? value : [];
		if (list.length != 2 || !isNumber(list[0]) || !isNumber(list[1])) return fail(field, "it should be a number, or two: [least, most]");
		return new ParticleRange((list[0] : Float) * unit, (list[1] : Float) * unit);
	}

	public function object(field:String):JsonFields
	{
		var value:Dynamic = value(field);
		return value != null ? new JsonFields(value, path == "" ? field : path + "." + field) : null;
	}

	public function list(field:String):Array<JsonFields>
	{
		var value:Dynamic = value(field);
		if (value == null) return [];
		if (!Std.isOfType(value, Array)) return fail(field, "it should be a list");
		var list:Array<Dynamic> = value;
		var at = path == "" ? field : path + "." + field;
		return [for (index in 0...list.length) new JsonFields(list[index], at + "[" + index + "]")];
	}

	public function points(field:String):Array<Point>
	{
		var value:Dynamic = value(field);
		var list:Array<Dynamic> = Std.isOfType(value, Array) ? value : [];
		if (list.length == 0) return fail(field, "it should be a list of points: [[x, y], ...]");
		return [
			for (each in list)
			{
				var pair:Array<Dynamic> = Std.isOfType(each, Array) ? each : [];
				if (pair.length != 2 || !isNumber(pair[0]) || !isNumber(pair[1])) fail(field, "each point should be [x, y]");
				new Point(pair[0], pair[1]);
			}
		];
	}

	/** `keys`: values evenly spread, `[1, 0]`, or each with its time, `[[0, 1], [0.8, 1], [1, 0]]`. */
	public function curve():ParticleCurve
	{
		var values = keys("keys", function(each) return isNumber(each) ? (each : Float) : fail("keys", "each should be a number, or [time, number]"));
		return build("keys", function() return new ParticleCurve(values, times("keys"), ease()));
	}

	/** One colour, or a list of them, each with or without its time. */
	public function colors(field:String):Array<Int>
	{
		if (Std.isOfType(value(field), String)) return [color(field, value(field))];
		return keys(field, function(each) return color(field, each));
	}

	/** The times of a list of keys, or `null` when they have none. */
	public function times(field:String):Array<Float>
	{
		var list:Array<Dynamic> = cast value(field);
		return Std.isOfType(list[0], Array) ? [for (each in list) (each : Array<Dynamic>)[0]] : null;
	}

	public function ease():Ease
	{
		if (!has("ease")) return Ease.LINEAR;
		var name = text("ease");
		var ease = Transitions.getEase(name);
		return ease != Ease.CUSTOM ? ease : fail("ease", "there is no easing '" + name + "'");
	}

	private function keys<T>(field:String, read:Dynamic->T):Array<T>
	{
		var value:Dynamic = value(field);
		var list:Array<Dynamic> = Std.isOfType(value, Array) ? value : [];
		if (list.length == 0) return fail(field, "it should be a list, with at least one in it");
		var timed = Std.isOfType(list[0], Array);
		return [
			for (each in list)
			{
				if (Std.isOfType(each, Array) != timed) fail(field, "either every one should have a time, or none");
				if (!timed) read(each);
				else
				{
					var pair:Array<Dynamic> = each;
					if (pair.length != 2 || !isNumber(pair[0])) fail(field, "each should be [time, value]");
					read(pair[1]);
				}
			}
		];
	}

	/** Makes something that checks its own values, and says which field they came from when it won't have them. */
	private function build<T>(field:String, make:Void->T):T
	{
		try
		{
			return make();
		}
		catch (error:ArgumentError)
		{
			return fail(field, error.message);
		}
	}

	private function color(field:String, value:Dynamic):Int
	{
		if (Std.isOfType(value, String) && ~/^#[0-9a-fA-F]{6}$/.match(value)) return Std.parseInt("0x" + (value : String).substr(1));
		return fail(field, "a colour should be \"#RRGGBB\"");
	}

	private function value(field:String):Dynamic
	{
		if (known.indexOf(field) < 0) known.push(field);
		return Reflect.field(data, field);
	}

	private static inline function isNumber(value:Dynamic):Bool
	{
		return Std.isOfType(value, Float);
	}
}
