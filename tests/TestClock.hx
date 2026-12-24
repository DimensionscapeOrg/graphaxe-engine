package;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

/**
	The time, for tests of what the engine does within so many milliseconds. It stands still but for what a test adds to it,
	so that they give the same on any computer, however busy. `test-engine.hxml` has the core's clock ask here.
**/
class TestClock
{
	/** What the time is, or a negative number for the real one. **/
	public static var seconds:Float = -1.0;

	/** Lets time pass, for a test that has set it. **/
	public static function pass(duration:Float):Void
	{
		if (seconds >= 0.0) seconds += duration;
	}

	#if macro
	/** Build macro for `gx.utils.TimeTools`. **/
	public static function build():Array<Field>
	{
		var fields = Context.getBuildFields();
		for (field in fields)
		{
			if (field.name != "nowSeconds") continue;
			switch (field.kind)
			{
				case FFun(method):
					var real = method.expr;
					method.expr = macro
						{
							if (TestClock.seconds >= 0.0) return TestClock.seconds;
							$real;
						};
					field.access.remove(AInline);
				default:
			}
		}
		return fields;
	}
	#end
}
