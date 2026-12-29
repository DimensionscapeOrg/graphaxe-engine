#if macro
import haxe.macro.Compiler;
import haxe.macro.Context;

/** For a test that extends one of Graphaxe's own: adds the `tests` folder of the checkout that Graphaxe is used from. **/
class GraphaxeTests
{
	static function add():Void
	{
		var tests = haxe.io.Path.join([haxe.io.Path.directory(Context.resolvePath("gx/GraphaxeConfig.hx")), "../../tests"]);
		if (!sys.FileSystem.exists(tests)) Context.fatalError("This test needs a checkout of Graphaxe, not its release: haxelib dev graphaxe <folder>",
			Context.currentPos());
		Compiler.addClassPath(tests);
	}
}
#end
