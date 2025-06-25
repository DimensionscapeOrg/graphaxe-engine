package gxe.state;

/**
 * Built-in 2D layer root types owned by a `GameState`.
 *
 * These are semantic 2D compositor lanes, not fixed individual layer
 * instances. A state exposes one root per type and may create as many child
 * layers as needed inside each root. The 3D side is intentionally separate:
 * `GameState.scene3D` is the single 3D scene slot and is not part of this
 * generic layer API.
 */
enum abstract GameStateLayerType(String) from String to String
{
	public static inline final UNDERLAY:GameStateLayerType = "underlay";
	public static inline final CONTENT:GameStateLayerType = "content";
	public static inline final OVERLAY:GameStateLayerType = "overlay";
	public static inline final HUD:GameStateLayerType = "hud";

	public static inline function isValid(value:GameStateLayerType):Bool
	{
		return value == UNDERLAY || value == CONTENT || value == OVERLAY || value == HUD;
	}

	public static inline function resolve(value:GameStateLayerType):GameStateLayerType
	{
		return isValid(value) ? value : CONTENT;
	}
}
