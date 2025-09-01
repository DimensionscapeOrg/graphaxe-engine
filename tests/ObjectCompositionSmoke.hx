package;

import gx.display.Quad;
import gxe.GameObject;
import gxe.flags.CollisionMask;
import gxe.members.AngularMotion;
import gxe.members.Behavior;
import gxe.members.BodyState;
import gxe.members.CollisionState;
import gxe.members.Controller;
import gxe.members.DisplayState;
import gxe.members.LifeState;
import gxe.members.Member;
import gxe.members.Motion;
import gxe.members.State;
import gxe.members.TransformState;

private class TestState extends State<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("state");
	}
}

private class TestBehaviorA extends Behavior<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("behaviorA");
	}
}

private class TestBehaviorB extends Behavior<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("behaviorB");
	}
}

private class TestBehaviorC extends Behavior<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("behaviorC");
	}
}

private class TestBehaviorD extends Behavior<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("behaviorD");
	}
}

private class BodyController extends Controller
{
	public var body:BodyState;

	public function new()
	{
		super();
	}
}

private class TransformBehavior extends Behavior
{
	public var transform:TransformState;

	public function new()
	{
		super();
	}
}

private class KeyedBehavior extends Behavior
{
	public var physics:BodyState;

	public function new()
	{
		super();
	}
}

private class DisplayWatcher2D extends Behavior<Array<String>>
{
	public var quad:Quad;

	public function new()
	{
		super();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (inner != null) inner.push("watch2D");
		if (quad != null) quad.name = "wired2D";
	}
}

private class DestroyLoggingState extends State<Array<String>>
{
	public function new()
	{
		super();
	}

	override public function destroy():Void
	{
		if (inner != null) inner.push("state");
		super.destroy();
	}
}

private class DestroyLoggingBehaviorA extends Behavior<Array<String>>
{
	public var state:DestroyLoggingState;

	public function new()
	{
		super();
	}

	override public function destroy():Void
	{
		if (state != null) throw "Member dependency cleanup failure.";
		if (inner != null) inner.push("behaviorA");
		super.destroy();
	}
}

private class DestroyLoggingBehaviorB extends Behavior<Array<String>>
{
	public var state:DestroyLoggingState;
	public var behaviorA:DestroyLoggingBehaviorA;

	public function new()
	{
		super();
	}

	override public function destroy():Void
	{
		if (state != null || behaviorA != null) throw "Member dependency cleanup failure.";
		if (inner != null) inner.push("behaviorB");
		super.destroy();
	}
}

private class WiringActor extends GameObject
{
	@:member public var body:BodyState;
	@:member public var motion:Motion;
	@:member public var angularMotion:AngularMotion;
	@:member public var control:BodyController;
	@:member public var transformBehavior:TransformBehavior;
	@:member public var collision:CollisionState;
	@:member public var life:LifeState;
	@:member public var displayState:DisplayState;

	public function new()
	{
		super();
	}
}

@:shortcutSurface
private class FacadeActor extends GameObject
{
	@:member public var body:BodyState;
	@:member public var motion:Motion;
	@:member public var angularMotion:AngularMotion;
	@:member public var collision:CollisionState;
	@:member public var life:LifeState;
	@:member public var displayState:DisplayState;

	public function new()
	{
		super();
	}
}

private class KeyedActor extends GameObject
{
	@:member("physics") public var body:BodyState;
	@:member public var behavior:KeyedBehavior;

	public function new()
	{
		super();
	}
}

private class PhaseActor extends GameObject<Array<String>>
{
	@:member public var state:TestState;
	@:member public var behaviorA:TestBehaviorA;
	@:member public var behaviorB:TestBehaviorB;
	@:member public var behaviorC:TestBehaviorC;
	@:member public var behaviorD:TestBehaviorD;

	public function new()
	{
		super();
	}
}

private class Display2DActor extends GameObject<Array<String>>
{
	@:member public var body:BodyState;
	@:member public var displayState:DisplayState;
	@:member public var life:LifeState;
	@:member public var watcher:DisplayWatcher2D;
	@:display public var quad:Quad = new Quad(1.0, 1.0, 0xFFFFFF);

	public function new()
	{
		super();
	}
}

private class DestroyActor extends GameObject<Array<String>>
{
	@:member public var state:DestroyLoggingState;
	@:member public var behaviorA:DestroyLoggingBehaviorA;
	@:member public var behaviorB:DestroyLoggingBehaviorB;

	public function new()
	{
		super();
	}
}

class ObjectCompositionSmoke
{
	public static function main():Void
	{
		var wiring = new WiringActor();
		if (wiring.motion.body != wiring.body
			|| wiring.angularMotion.body != wiring.body
			|| wiring.control.body != wiring.body
			|| wiring.transformBehavior.transform != wiring.body)
		{
			throw "Autowire resolution failure.";
		}
		wiring.motion.velocity.x = 3.0;
		wiring.angularMotion.angularVelocity = 2.0;
		wiring.collision.markTouching(CollisionMask.LEFT);
		wiring.stopMotion();
		wiring.stopAngularMotion();
		wiring.resetTouching();
		wiring.kill();
		if (wiring.motion.velocity.x != 0.0
			|| wiring.angularMotion.angularVelocity != 0.0
			|| wiring.collision.touching != CollisionMask.NONE
			|| wiring.life.alive
			|| wiring.exists)
		{
			throw "Forwarded method failure.";
		}
		wiring.revive();
		if (!wiring.life.alive || !wiring.exists)
		{
			throw "Forwarded revive failure.";
		}

		var keyed = new KeyedActor();
		if (keyed.behavior.physics != keyed.body)
		{
			throw "Keyed @:member autowire failure.";
		}

		var explicitX = Reflect.getProperty(wiring, "x");
		var explicitVelocity = Reflect.getProperty(wiring, "velocity");
		var facade = new FacadeActor();
		var facadeX = Reflect.getProperty(facade, "x");
		var facadeVelocity = Reflect.getProperty(facade, "velocity");
		if (explicitX == null || facadeX == null || explicitVelocity != null || facadeVelocity == null)
		{
			throw "Shortcut-surface failure.";
		}

		var phaseLog:Array<String> = [];
		var phaseActor = new PhaseActor();
		phaseActor.state.inner = phaseLog;
		phaseActor.behaviorA.inner = phaseLog;
		phaseActor.behaviorB.inner = phaseLog;
		phaseActor.behaviorC.inner = phaseLog;
		phaseActor.behaviorD.inner = phaseLog;
		phaseActor.update(0.016);
		if (phaseLog.join(",") != "state,behaviorA,behaviorB,behaviorC,behaviorD")
		{
			throw "Member ordering failure.";
		}

		var display2DLog:Array<String> = [];
		var actor2D = new Display2DActor();
		actor2D.body.setPosition(12.0, 24.0, 0.0);
		actor2D.body.angle = 0.5;
		actor2D.body.setSize(48.0, 36.0);
		actor2D.displayState.alpha = 0.25;
		actor2D.displayState.visible = true;
		actor2D.life.revive();
		actor2D.watcher.inner = display2DLog;
		actor2D.update(0.016);
		if (actor2D.watcher.quad != actor2D.quad
			|| actor2D.quad.name != "wired2D"
			|| actor2D.quad.x != 12.0 || actor2D.quad.y != 24.0
			|| actor2D.quad.rotation != 0.5
			|| actor2D.quad.width != 48.0 || actor2D.quad.height != 36.0
			|| actor2D.quad.alpha != 0.25
			|| !actor2D.quad.visible
			|| display2DLog.join(",") != "watch2D")
		{
			throw "2D resident display failure.";
		}

		var destroyLog:Array<String> = [];
		var destroyActor = new DestroyActor();
		destroyActor.state.inner = destroyLog;
		destroyActor.behaviorA.inner = destroyLog;
		destroyActor.behaviorB.inner = destroyLog;
		destroyActor.destroy();
		if (destroyLog.join(",") != "behaviorB,behaviorA,state")
		{
			throw "Destroy ordering failure.";
		}

		if (!Std.isOfType(wiring.body, Member)
			|| !Std.isOfType(wiring.control, Member)
			|| !Std.isOfType(wiring.transformBehavior, Member))
		{
			throw "Universal member typing failure.";
		}
	}
}
