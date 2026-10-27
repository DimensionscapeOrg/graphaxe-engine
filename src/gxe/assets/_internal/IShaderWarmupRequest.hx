package gxe.assets._internal;

/** A declared non-owning request, scheduled by the existing shared shader queue. */
@:dox(hide)
interface IShaderWarmupRequest extends IShaderWarmupTask
{
	function setBackgroundScheduled(value:Bool):Void;
}
