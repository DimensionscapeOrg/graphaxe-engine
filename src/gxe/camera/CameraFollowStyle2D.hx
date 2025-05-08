package gxe.camera;

/**
 * Preset 2D camera follow styles inspired by common game camera patterns.
 */
enum CameraFollowStyle2D
{
	/** Track the target around its own size with a slight upward bias. */
	LOCKON;
	/** Use a narrow but tall deadzone. */
	PLATFORMER;
	/** Use a medium square deadzone. */
	TOPDOWN;
	/** Use a tight square deadzone. */
	TOPDOWN_TIGHT;
	/** Advance one visible screen at a time. */
	SCREEN_BY_SCREEN;
	/** No deadzone; always center directly on the target. */
	NO_DEAD_ZONE;
}
