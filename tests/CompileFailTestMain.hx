package;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.Process;
import utest.Assert;
import utest.Runner;
import utest.Test;
import utest.ui.Report;

/**
	Mistakes in a `GameObject` that must stop the build with a message that says what is wrong (`haxe test-compile-fail.hxml`).
	Each file in `tests/compilefail` is one mistake and is built by itself.
**/
class CompileFailTestMain
{
	public static function main():Void
	{
		var runner = new Runner();
		runner.addCase(new CompileFailTests());
		Report.create(runner);
		runner.run();
	}
}

private class CompileFailTests extends Test
{
	/** What the compiler has to say about each file. **/
	static var EXPECTED:Map<String, String> = [
		"AmbiguousAutowireObject" => "Unable to autowire 'behavior.transform' because multiple compatible member providers were found: bodyA, bodyB.",
		"DependencyCycleObject" => "Circular member dependency detected: behaviorA -> behaviorB -> behaviorA.",
		"DuplicateDisplayObject" => "Only one @:display field is allowed per GameObject.",
		"DuplicateMemberKeyObject" => "Duplicate @:member key 'physics'.",
		"ForwardConflictObject" => "Cannot generate the forwarded method 'kill' from member 'life' because 'kill' is already declared on this GameObject.",
		"UnsupportedBindObject" => "@:bind is no longer supported. Use autowired typed dependency fields instead.",
		"UnsupportedObjectMemberObject" => "@:member fields must extend gxe.members.Member."
	];

	function testEachMistakeStopsTheBuildAndIsNamed():Void
	{
		var files = [for (file in FileSystem.readDirectory("tests/compilefail")) if (Path.extension(file) == "hx") Path.withoutExtension(file)];
		// All at once: each is a build of its own
		var builds = [for (name in files) {name: name, process: new Process("haxe", ["test-compile-fail-case.hxml", "-main", "compilefail." + name])}];
		for (build in builds)
		{
			var output = build.process.stderr.readAll().toString() + build.process.stdout.readAll().toString();
			var status = build.process.exitCode();
			build.process.close();
			var expected = EXPECTED.get(build.name);
			Assert.notNull(expected, 'tests/compilefail/${build.name}.hx has no message in CompileFailTestMain');
			Assert.notEquals(0, status, '${build.name} compiled');
			if (expected != null) Assert.isTrue(output.indexOf(expected) >= 0, '${build.name} should say "$expected", but said:\n$output');
		}
		Assert.equals(Lambda.count(EXPECTED), files.length);
	}
}
