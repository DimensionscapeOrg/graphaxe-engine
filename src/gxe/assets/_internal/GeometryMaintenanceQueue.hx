package gxe.assets._internal;

/** Bounded runtime registration; shares the existing cleanup lane and deadline. */
@:dox(hide)
class GeometryMaintenanceQueue {
	public var length(get,never):Int;
	private var tasks:Array<IGeometryCacheMaintenance>=[];
	private var cursor=0;
	public function new(){}
	private function get_length():Int return tasks.length;
	public function observe(task:IGeometryCacheMaintenance,limit:Int):Void {
		if(tasks.indexOf(task)<0 && tasks.length<limit)tasks.push(task);
	}
	public function remove(task:IGeometryCacheMaintenance):Void tasks.remove(task);
	public function clear():Void {tasks.resize(0);cursor=0;}
	public function advance(runtime:gx.runtime.GraphaxeRuntime,now:Float,deadline:Float):Void {
		if(tasks.length==0 || runtime==null || runtime.isRenderScopeActive() || gx.utils.TimeTools.nowSeconds()>=deadline)return;
		if(cursor>=tasks.length)cursor=0;
		var task=tasks[cursor];
		if(!task.hasGeometryCache(runtime)){tasks.splice(cursor,1);return;}
		cursor++;task.maintainGeometryCache(runtime,now,deadline);
	}
}
