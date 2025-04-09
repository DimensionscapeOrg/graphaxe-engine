package gxe.members;

/**
 * Behavior specialization for input, intent, or AI-directed control logic.
 */
abstract class Controller<T = Any> extends Behavior<T>
{
	public function new()
	{
		super();
	}
}
