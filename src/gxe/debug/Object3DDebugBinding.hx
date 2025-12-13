package gxe.debug;

import gxe.display3d.DisplayObject3D;
import gxe.display3d.View3D;

typedef Object3DDebugBinding = {
	var id:String;
	var title:String;
	var readState:Void->Object3DDebugState;
	var applyState:Object3DDebugState->Void;
	var createObject:Void->DisplayObject3D;
	@:optional var serialize:Object3DDebugState->String;
	@:optional var configureView:View3D->Void;
	@:optional var onOpened:Void->Void;
	@:optional var onClosed:Void->Void;
}
