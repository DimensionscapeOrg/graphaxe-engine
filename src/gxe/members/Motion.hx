package gxe.members;

import gx.math.Vector3D;
import gxe.utils.MotionUtil;

/**
 * Cohesive linear motion member that owns its kinematic values and integrates
 * them into a bound body each frame.
 */
class Motion extends Behavior
{
	public var body:BodyState;

	public var velocity(default, null):Vector3D = new Vector3D();
	public var acceleration(default, null):Vector3D = new Vector3D();
	public var drag(default, null):Vector3D = new Vector3D();
	public var maxVelocity(default, null):Vector3D = new Vector3D(10000.0, 10000.0, 10000.0);

	public function new()
	{
		super();
	}

	@:forward
	public function stopMotion():Void
	{
		velocity.setTo(0.0, 0.0, 0.0);
		acceleration.setTo(0.0, 0.0, 0.0);
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (body == null)
		{
			return;
		}

		body.last.copyFrom(body.position);
		if (!body.moves || elapsed <= 0.0)
		{
			return;
		}

		velocity.x = computeAxisVelocity(
			velocity.x,
			acceleration.x,
			drag.x,
			maxVelocity.x,
			elapsed
		);
		velocity.y = computeAxisVelocity(
			velocity.y,
			acceleration.y,
			drag.y,
			maxVelocity.y,
			elapsed
		);
		velocity.z = computeAxisVelocity(
			velocity.z,
			acceleration.z,
			drag.z,
			maxVelocity.z,
			elapsed
		);

		body.position.x += velocity.x * elapsed;
		body.position.y += velocity.y * elapsed;
		body.position.z += velocity.z * elapsed;
	}

	public static function computeAxisVelocity(
		velocity:Float,
		acceleration:Float,
		drag:Float,
		maxVelocity:Float,
		elapsed:Float
	):Float
	{
		return MotionUtil.computeAxisVelocity(velocity, acceleration, drag, maxVelocity, elapsed);
	}
}
