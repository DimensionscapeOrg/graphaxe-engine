package gxe.particles;

import gx.assets.ParticleEffectAsset;
import gxe.particles._internal.ParticleJson;
import gxe.particles._internal.PexReader;
import gxe.particles.actions.ParticleAction;

/**
 * What a particle effect is: one or more emitters. It holds no particles and is never changed by playing, so one is
 * shared by every copy playing. {@link ParticleWorld.play} plays it.
 *
 * Built in code, read from JSON, or read from a Particle Designer file (`.pex`). Graphaxe's typed decoders load the
 * JSON:
 *
 * ```haxe
 * catalog.decoder("effects/*.json", "gxe.particles.ParticleEffectSpec", "gxe.particles.ParticleEffectSpec.fromJson",
 * 	AssetDecoderSource.JSON);
 * ```
 */
@:keep // The asset manager finds a decoder by its name
class ParticleEffectSpec
{
	/** Its emitters, from the back to the front. */
	public var emitters:Array<ParticleEmitterSpec>;

	/**
	 * Creates an effect.
	 *
	 * @param emitters Its emitters, from the back to the front.
	 */
	public function new(?emitters:Array<ParticleEmitterSpec>)
	{
		this.emitters = emitters != null ? emitters : [];
	}

	/**
	 * Reads an effect from JSON, parsed or as text.
	 *
	 * @param data The JSON.
	 * @return The effect.
	 * @throws gx.errors.ArgumentError Naming the field that is wrong.
	 */
	public static function fromJson(data:Dynamic):ParticleEffectSpec
	{
		return ParticleJson.read(data);
	}

	/**
	 * Reads an effect from a Particle Designer file.
	 *
	 * @param asset The file and its texture, as the asset manager loads them.
	 * @return The effect, with one emitter.
	 */
	public static function fromPex(asset:ParticleEffectAsset):ParticleEffectSpec
	{
		return PexReader.read(asset);
	}

	/**
	 * Gives JSON effects another kind of action, for one written in the game.
	 *
	 * @param type The `type` it has in JSON.
	 * @param read Makes one from its JSON.
	 */
	public static function registerAction(type:String, read:Dynamic->ParticleAction):Void
	{
		ParticleJson.registerAction(type, read);
	}

	/** The emitter of that name, or `null`. */
	public function emitter(name:String):ParticleEmitterSpec
	{
		for (emitter in emitters)
		{
			if (emitter.name == name) return emitter;
		}
		return null;
	}
}
