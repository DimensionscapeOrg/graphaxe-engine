package gxe.members;

import gxe.particles.ParticleEffect;

/**
 * Carries a particle effect's source along with its object: a trail behind a spell, dust at a character's feet. The
 * particles already out stay where they are. (An effect that should go everywhere with its object, particles and all,
 * can be the object's `@:display` instead.)
 *
 * When the object is destroyed the effect stops, and its last particles live on.
 */
class EffectBehavior extends Behavior
{
	/** Where the object is. */
	public var body:TransformState;

	/** The effect it carries, or `null`. */
	public var effect(default, null):ParticleEffect;
	/** Where the source is, from the object's position. */
	public var offsetX:Float = 0.0;
	public var offsetY:Float = 0.0;

	public function new()
	{
		super();
	}

	/**
	 * Carries an effect, dropping any it carried before.
	 *
	 * @param effect The effect, already added to the layer its particles belong in.
	 */
	public function carry(effect:ParticleEffect):Void
	{
		if (this.effect == effect) return;
		drop();
		this.effect = effect;
		if (effect != null && body != null) effect.placeSource(body.x + offsetX, body.y + offsetY);
	}

	/** Stops the effect it carries, and leaves it behind. */
	public function drop():Void
	{
		if (effect != null) effect.stop();
		effect = null;
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (effect == null || body == null) return;
		effect.sourceX = body.x + offsetX;
		effect.sourceY = body.y + offsetY;
	}

	override public function destroy():Void
	{
		if (destroyed) return;
		drop();
		super.destroy();
	}
}
