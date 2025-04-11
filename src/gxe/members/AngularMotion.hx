package gxe.members;

/**
 * Cohesive angular motion member that owns its rotational values and
 * integrates them into a bound body each frame.
 */
class AngularMotion extends Behavior
{
	public var body:BodyState;

	public var angularVelocity:Float = 0.0;
	public var angularAcceleration:Float = 0.0;
	public var angularDrag:Float = 0.0;
	public var maxAngular:Float = 10000.0;

	public function new()
	{
		super();
	}

	@:forward
	public function stopAngularMotion():Void
	{
		angularVelocity = 0.0;
		angularAcceleration = 0.0;
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (body == null || !body.moves || elapsed <= 0.0)
		{
			return;
		}

		angularVelocity = Motion.computeAxisVelocity(
			angularVelocity,
			angularAcceleration,
			angularDrag,
			maxAngular,
			elapsed
		);

		body.angle += angularVelocity * elapsed;
	}
}
