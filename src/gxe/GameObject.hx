package gxe;

/**
 * Engine object intended to host macro-generated members.
 *
 * `GameObject` stays intentionally small. It does not own broad motion or
 * rendering state directly, and it does not expose a runtime member bag as the
 * primary authoring model. Instead, higher-level engine macros can attach typed
 * members and generate the orchestration code they need.
 */
@:autoBuild(gxe._internal.GameObjectBuilder.build())
class GameObject<T = Any> extends BaseObject<T>
{
	public function new()
	{
		super();
	}
}
