package gxe.members;

/**
 * Property-oriented member specialization.
 *
 * States usually own truth-heavy data and small truth-oriented helpers, but
 * they are still just members and may override lifecycle/update when that
 * earns its keep.
 */
abstract class State<T = Any> extends Member<T>
{
	public function new()
	{
		super();
	}
}
