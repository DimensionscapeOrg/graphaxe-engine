package gxe.particles;

import gx.errors.ArgumentError;
import gx.errors.LookupError;
import gx.math.Point;
import gx.particles.ParticleBatch;
import gx.particles.ParticleQuads;
import gx.textures.Texture;
import gxe.particles.ParticleChild.ParticleChildMoment;
import gxe.particles.actions.ParticleAction;
import gxe.particles.actions.ParticleStage;
import gxe.utils.Random;
import haxe.ds.Vector;

/**
 * One emitter of a playing {@link ParticleEffect}: its particles, and the time it has run.
 *
 * Particles are kept as columns, an array for each thing a particle has, and the first `count` entries are alive. An
 * action runs once over the whole column, so it costs a loop, not a call for each particle. The columns a particle is
 * drawn from are the `ParticleBatch`'s own, written in place.
 *
 * A step goes: particles age; `FORCE` actions push them; they move and turn; `PLACE` actions move or end them; the
 * dead are cleared, each gap closed by the last particle; more are born. Once a frame, `LOOK` actions say how they
 * look.
 */
class ParticleSimulation
{
	/** What it plays. */
	public var spec(default, null):ParticleEmitterSpec;
	/** The effect it is part of. */
	public var effect(default, null):ParticleEffect;
	/** What the effect shares with others. */
	public var world(default, null):ParticleWorld;
	/** Draws its particles. */
	public var batch(default, null):ParticleBatch;

	/** How many particles are alive. */
	public var count(get, never):Int;
	/** How many it has room for. */
	public var capacity(get, never):Int;
	/** How long it has run, in seconds, up to the start of the step being taken. */
	public var time(default, null):Float = 0.0;
	/** Where chance comes from. */
	public var random(get, never):Random;
	/** How much of its usual number it makes, 0 to 1: the world's `density`, unless it is essential. */
	public var density(get, never):Float;
	/** The part of a particle a steady clock has yet to bear. */
	public var owed:Float = 0.0;
	/** How fast the air about its particles moves: set by the `Wind` action, felt by `Drag`. */
	public var airX:Float = 0.0;
	public var airY:Float = 0.0;

	/** Where each particle is. */
	public var x(default, null):Vector<Float>;
	public var y(default, null):Vector<Float>;
	/** How fast each goes, in pixels a second. */
	public var velocityX(default, null):Vector<Float>;
	public var velocityY(default, null):Vector<Float>;
	/** Which way each is turned, and how fast it turns, in radians. */
	public var rotation(default, null):Vector<Float>;
	public var spin(default, null):Vector<Float>;
	/** How old each is, and how old it will be when it ends, in seconds. */
	public var age(default, null):Vector<Float>;
	public var life(default, null):Vector<Float>;
	/** How far through its life each is, 0 to 1. Worked out for `LOOK` actions. */
	public var progress(default, null):Vector<Float>;
	public var mass(default, null):Vector<Float>;
	/** A number, 0 to 1, each particle keeps for life, so that each can differ. */
	public var chance(default, null):Vector<Float>;
	/** How each looked when it was born. `LOOK` actions change how it looks now, from this. */
	public var bornScale(default, null):Vector<Float>;
	public var bornAlpha(default, null):Vector<Float>;
	public var bornRed(default, null):Vector<Float>;
	public var bornGreen(default, null):Vector<Float>;
	public var bornBlue(default, null):Vector<Float>;
	/** How each looks now. */
	public var quads(default, null):ParticleQuads;

	/** Every column that isn't drawn: what else moves when a particle does. */
	private var columns:Array<Vector<Float>> = [];
	private var actions:Array<ParticleAction>;
	private var forces:Array<ParticleAction> = [];
	private var places:Array<ParticleAction> = [];
	private var looks:Array<ParticleAction> = [];
	/** For each of `actions`, the first of the `columns` it asked for. */
	private var memories:Array<Int> = [];
	private var changesScale:Bool = false;
	private var changesAlpha:Bool = false;
	private var changesColor:Bool = false;

	private var birthChildren:Array<ParticleChild>;
	private var lifeChildren:Array<ParticleChild>;
	private var deathChildren:Array<ParticleChild>;
	/** The simulation each of `spec.children` is made in. */
	private var childSimulations:Array<ParticleSimulation> = [];
	private var shown:Int = 0;
	private var nextFrame:Int = 0;
	/** Where the effect's source was at the end of the last step. */
	private var lastSourceX:Float = 0.0;
	private var lastSourceY:Float = 0.0;

	private static var point:Point = new Point();

	@:allow(gxe.particles.ParticleWorld)
	private function new(spec:ParticleEmitterSpec, world:ParticleWorld)
	{
		this.spec = spec;
		this.world = world;

		var textures = spec.textures.copy();
		for (name in spec.frames)
		{
			for (texture in world.findTextures(name)) textures.push(texture);
		}
		if (textures.length == 0) textures.push(Texture.sharedWhitePixel());
		batch = new ParticleBatch(textures[0], spec.capacity());
		for (index in 1...textures.length) batch.addTextureVariant(textures[index]);
		batch.blendMode = spec.blend;

		quads = batch.quads;
		x = quads.x;
		y = quads.y;
		rotation = quads.rotation;
		velocityX = column();
		velocityY = column();
		spin = column();
		age = column();
		life = column();
		progress = column();
		mass = column();
		chance = column();
		bornScale = column();
		bornAlpha = column();
		bornRed = column();
		bornGreen = column();
		bornBlue = column();

		actions = spec.actions.copy();
		for (action in actions)
		{
			memories.push(columns.length);
			for (_ in 0...action.memory) column();
			switch (action.stage)
			{
				case ParticleStage.FORCE:
					forces.push(action);
				case ParticleStage.PLACE:
					places.push(action);
				case ParticleStage.LOOK:
					looks.push(action);
			}
			if (action.changesScale) changesScale = true;
			if (action.changesAlpha) changesAlpha = true;
			if (action.changesColor) changesColor = true;
		}

		birthChildren = childrenOn(ParticleChildMoment.BIRTH);
		lifeChildren = childrenOn(ParticleChildMoment.LIFE);
		deathChildren = childrenOn(ParticleChildMoment.DEATH);
	}

	/**
	 * A number an action keeps for each particle, as a column. Ask for it once a step, not once a particle.
	 *
	 * @param action The action, which has asked for some with its `memory`.
	 * @param index Which of its numbers.
	 */
	public function memory(action:ParticleAction, index:Int = 0):Vector<Float>
	{
		return columns[memories[actions.indexOf(action)] + index];
	}

	/**
	 * Makes particles now.
	 *
	 * @param amount How many; fewer are made when there isn't room.
	 * @return How many were made.
	 */
	public function emit(amount:Int):Int
	{
		var made = bear(amount, effect.sourceX, effect.sourceY, effect.sourceX, effect.sourceY, 0.0, 0.0, 0.0);
		if (made > 0) show(0.0);
		return made;
	}

	/** Ends a particle: it is cleared at the end of the step, and what it makes as it dies is made. */
	public inline function kill(index:Int):Void
	{
		age[index] = life[index];
	}

	/** Whether nothing is alive and nothing more will be born by the clock. */
	public function finished():Bool
	{
		return count == 0 && (!effect.emitting || spec.clock == null || spec.clock.finished(this));
	}

	@:allow(gxe.particles.ParticleEffect)
	private function begin(effect:ParticleEffect):Void
	{
		this.effect = effect;
		time = 0.0;
		owed = 0.0;
		airX = airY = 0.0;
		nextFrame = 0;
		placeSource();
	}

	@:allow(gxe.particles.ParticleEffect)
	private function linkChildren(simulations:Array<ParticleSimulation>):Void
	{
		childSimulations.resize(0);
		for (child in spec.children)
		{
			var linked:ParticleSimulation = null;
			for (simulation in simulations)
			{
				if (simulation.spec.name == child.emitter) linked = simulation;
			}
			if (linked == null) throw new LookupError("A particle effect has no emitter called '" + child.emitter + "'.");
			if (linked == this && child.on == ParticleChildMoment.BIRTH)
			{
				throw new ArgumentError("Particles of the emitter '" + child.emitter + "' can't make more of themselves as they are born.");
			}
			childSimulations.push(linked);
		}
	}

	/** The source has been put somewhere, rather than moving there. */
	@:allow(gxe.particles.ParticleEffect)
	private function placeSource():Void
	{
		lastSourceX = effect.sourceX;
		lastSourceY = effect.sourceY;
	}

	/** Moves its particles on by `step` seconds, and bears more. */
	@:allow(gxe.particles.ParticleEffect)
	private function advance(step:Float):Void
	{
		var alive = count, age = age;
		for (index in 0...alive) age[index] += step;
		// Even with none alive: an action may be keeping up with the wind
		for (action in forces) action.run(this, step);
		move(step);
		for (action in places) action.run(this, step);
		if (lifeChildren.length > 0) bearFromLiving(step);
		clearDead();

		if (effect.emitting && spec.clock != null)
		{
			var due = spec.clock.births(this, step);
			if (due > 0) bear(due, lastSourceX, lastSourceY, effect.sourceX, effect.sourceY, spec.clock.spreads ? step : 0.0, 0.0, 0.0);
		}
		time += step;
		placeSource();
	}

	/** Works out how its particles look, and has them drawn. */
	@:allow(gxe.particles.ParticleEffect)
	private function show(elapsed:Float):Void
	{
		var alive = count;
		if (alive == 0 && shown == 0) return;
		shown = alive;
		if (looks.length > 0)
		{
			var progress = progress, age = age, life = life;
			for (index in 0...alive)
			{
				var through = age[index] / life[index];
				progress[index] = through < 1.0 ? through : 1.0;
			}
			if (changesScale)
			{
				var scaleX = quads.scaleX, scaleY = quads.scaleY, bornScale = bornScale;
				for (index in 0...alive)
				{
					scaleX[index] = bornScale[index];
					scaleY[index] = bornScale[index];
				}
			}
			if (changesAlpha)
			{
				var alpha = quads.alpha, bornAlpha = bornAlpha;
				for (index in 0...alive) alpha[index] = bornAlpha[index];
			}
			if (changesColor)
			{
				var red = quads.red, green = quads.green, blue = quads.blue;
				var bornRed = bornRed, bornGreen = bornGreen, bornBlue = bornBlue;
				for (index in 0...alive)
				{
					red[index] = bornRed[index];
					green[index] = bornGreen[index];
					blue[index] = bornBlue[index];
				}
			}
			for (action in looks) action.run(this, elapsed);
		}
		batch.setParticlesChanged();
	}

	/** Clears every particle at once, making nothing as they die. */
	@:allow(gxe.particles.ParticleEffect)
	private function clear():Void
	{
		world.noteDeaths(count);
		quads.count = 0;
		shown = 0;
		batch.setParticlesChanged();
	}

	private function move(step:Float):Void
	{
		var alive = count;
		var x = x, y = y, velocityX = velocityX, velocityY = velocityY, rotation = rotation, spin = spin;
		for (index in 0...alive)
		{
			x[index] += velocityX[index] * step;
			y[index] += velocityY[index] * step;
			rotation[index] += spin[index] * step;
		}
	}

	private function clearDead():Void
	{
		var age = age, life = life;
		if (deathChildren.length > 0)
		{
			// Before any is cleared: its children may be this emitter's own
			for (index in 0...count)
			{
				if (age[index] >= life[index]) bearChildren(deathChildren, index);
			}
		}

		var alive = count, were = alive;
		var index = alive - 1;
		while (index >= 0)
		{
			if (age[index] >= life[index])
			{
				alive--;
				if (index != alive)
				{
					quads.copy(alive, index);
					for (column in columns) column[index] = column[alive];
				}
			}
			index--;
		}
		if (alive == were) return;
		quads.count = alive;
		world.noteDeaths(were - alive);
	}

	/**
	 * Bears particles along the way the source has come, the last of them where it is.
	 *
	 * @param spread The seconds they are born over, up to now: the earliest have been moving that long.
	 */
	private function bear(amount:Int, fromX:Float, fromY:Float, toX:Float, toY:Float, spread:Float, addX:Float, addY:Float):Int
	{
		var first = count;
		if (amount > capacity - first) amount = capacity - first;
		amount = world.admit(amount);
		if (amount <= 0) return 0;
		var end = first + amount;
		quads.count = end;

		var start = spec.start, random = random, zone = spec.zone;
		var turn = effect.sourceAngle, cos = Math.cos(turn), sin = Math.sin(turn);
		var frames = batch.textureVariants.length;
		for (index in first...end)
		{
			var along = (index - first + 1) / amount;
			var sourceX = fromX + (toX - fromX) * along, sourceY = fromY + (toY - fromY) * along;
			zone.place(this, point);
			var placeX = point.x, placeY = point.y;
			if (!zone.inWorld)
			{
				placeX = sourceX + point.x * cos - point.y * sin;
				placeY = sourceY + point.x * sin + point.y * cos;
			}

			var vx = start.velocityX.pick(random), vy = start.velocityY.pick(random);
			var speed = start.speed.pick(random);
			if (speed != 0.0)
			{
				var angle = start.angle.pick(random);
				vx += Math.cos(angle) * speed;
				vy += Math.sin(angle) * speed;
			}
			if (turn != 0.0)
			{
				var across = vx * cos - vy * sin;
				vy = vx * sin + vy * cos;
				vx = across;
			}
			var outward = start.outward.pick(random);
			if (outward != 0.0)
			{
				var dx = placeX - sourceX, dy = placeY - sourceY;
				var far = Math.sqrt(dx * dx + dy * dy);
				if (far < 0.001)
				{
					var any = random.float() * Math.PI * 2.0;
					dx = Math.cos(any);
					dy = Math.sin(any);
					far = 1.0;
				}
				vx += dx / far * outward;
				vy += dy / far * outward;
			}

			x[index] = placeX;
			y[index] = placeY;
			velocityX[index] = vx + addX;
			velocityY[index] = vy + addY;
			age[index] = 0.0;
			life[index] = Math.max(start.life.pick(random), 0.001);
			progress[index] = 0.0;
			rotation[index] = start.rotation.pick(random) + turn;
			spin[index] = start.spin.pick(random);
			mass[index] = Math.max(start.mass.pick(random), 0.001);
			chance[index] = random.float();
			bornScale[index] = quads.scaleX[index] = quads.scaleY[index] = start.scale.pick(random);
			bornAlpha[index] = quads.alpha[index] = start.alpha.pick(random);
			var colors = start.colors;
			var color = colors.length == 1 ? colors[0] : colors[anyOf(colors.length)];
			bornRed[index] = quads.red[index] = ((color >> 16) & 0xFF) / 255.0;
			bornGreen[index] = quads.green[index] = ((color >> 8) & 0xFF) / 255.0;
			bornBlue[index] = quads.blue[index] = (color & 0xFF) / 255.0;
			var frame = 0;
			if (frames > 1 && start.frame == ParticleFrame.RANDOM) frame = anyOf(frames);
			else if (frames > 1 && start.frame == ParticleFrame.CYCLE) frame = nextFrame++ % frames;
			quads.frame[index] = frame;
		}

		for (action in actions) action.born(this, first, end);
		if (spread > 0.0)
		{
			for (index in first...end)
			{
				var since = spread * (1.0 - (index - first + 1) / amount);
				age[index] = Math.min(since, life[index] * 0.999);
				x[index] += velocityX[index] * since;
				y[index] += velocityY[index] * since;
			}
		}
		if (birthChildren.length > 0)
		{
			for (index in first...end) bearChildren(birthChildren, index);
		}
		return amount;
	}

	private inline function anyOf(length:Int):Int
	{
		return Std.int(random.float() * length) % length;
	}

	private function bearChildren(children:Array<ParticleChild>, index:Int):Void
	{
		for (child in children)
		{
			if (child.chance < 1.0 && random.float() >= child.chance) continue;
			bearChild(child, index, Math.round(child.count.pick(random)));
		}
	}

	private function bearFromLiving(step:Float):Void
	{
		for (child in lifeChildren)
		{
			for (index in 0...count)
			{
				// A part of a particle is a chance of one
				if (age[index] < life[index]) bearChild(child, index, Std.int(child.count.pick(random) * step * density + random.float()));
			}
		}
	}

	private function bearChild(child:ParticleChild, index:Int, amount:Int):Void
	{
		if (amount <= 0) return;
		childSimulations[spec.children.indexOf(child)].bear(amount, x[index], y[index], x[index], y[index], 0.0, velocityX[index] * child.inherit,
			velocityY[index] * child.inherit);
	}

	private function childrenOn(moment:ParticleChildMoment):Array<ParticleChild>
	{
		return [for (child in spec.children) if (child.on == moment) child];
	}

	private function column():Vector<Float>
	{
		var column = new Vector<Float>(capacity);
		for (index in 0...capacity) column[index] = 0.0;
		columns.push(column);
		return column;
	}

	private inline function get_count():Int
	{
		return quads.count;
	}

	private inline function get_capacity():Int
	{
		return quads.capacity;
	}

	private inline function get_random():Random
	{
		return world.random;
	}

	private inline function get_density():Float
	{
		return spec.essential ? 1.0 : world.density;
	}
}
