package gxe.rendering;

/** Optional renderer readiness. Queries are metadata only; preparation is a safe
 * owning-runtime loading/maintenance operation, never a draw/observation callback.
 */
interface IModelShaderPreparation {
	/** Stable renderer-unique domain, matching this renderer's ordered model evidence. */
	function getModelShaderDomain():String;
	/** Eligibility for automatic scheduling, including the renderer opt-out. */
	function canPrepareModelShaders(runtime:gx.runtime.GraphaxeRuntime):Bool;
	function allowsModelTextureArrays():Bool;
	function allowsModelInstancing():Bool;
	function isModelShaderReady(runtime:gx.runtime.GraphaxeRuntime,variant:ModelShaderVariant):Bool;
	/** One exact variant through the normal renderer cache; false if unsupported. */
	function prepareModelShader(runtime:gx.runtime.GraphaxeRuntime,variant:ModelShaderVariant):Bool;
}
