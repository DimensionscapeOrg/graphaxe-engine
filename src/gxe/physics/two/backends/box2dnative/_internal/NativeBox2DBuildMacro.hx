package gxe.physics.two.backends.box2dnative._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import sys.FileSystem;

@:dox(hide)
class NativeBox2DBuildMacro
{
	public static function build():Array<Field>
	{
		var pos = Context.currentPos();
		var file = Context.getPosInfos(pos).file;
		if (file.indexOf(":") == -1 && !StringTools.startsWith(file, "/"))
		{
			file = Path.join([Sys.getCwd(), file]);
		}

		var root = Path.normalize(Path.join([Path.directory(file), "..", "..", "..", "..", "..", "..", ".."]));
		root = StringTools.replace(root, "\\", "/");

		var required = [
			"project/box2d/Build.xml",
			"src/gxe/physics/two/backends/box2dnative/_internal/NativeBox2D.h",
			"src/gxe/physics/two/backends/box2dnative/_internal/NativeBox2D.cpp",
			"project/lib/box2d/upstream/include/box2d/box2d.h"
		];

		for (relative in required)
		{
			var absolute = Path.normalize(Path.join([root, relative]));
			if (!FileSystem.exists(absolute))
			{
				Context.fatalError("graphaxe-engine physics2d native: missing required native file `" + relative + "`.", pos);
			}
		}

		var header = Path.normalize(Path.join([root, "src/gxe/physics/two/backends/box2dnative/_internal/NativeBox2D.h"]));
		header = StringTools.replace(header, "\\", "/");
		Context.getLocalClass().get().meta.add(":headerInclude", [macro $v{header}], pos);
		Context.getLocalClass().get().meta.add(":include", [macro $v{header}], pos);
		Context.getLocalClass().get().meta.add(":buildXml", [macro $v{'<include name="' + root + '/project/box2d/Build.xml"/>'}], pos);
		return Context.getBuildFields();
	}
}
#end
