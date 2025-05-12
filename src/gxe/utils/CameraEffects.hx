package gxe.utils;

import gxe.camera.Camera2D;
import gxe.flags.Axes;
import gx.math.Point;
import gx.utils.Color;

/**
 * Lightweight screen-space camera effects for `Camera2D`.
 *
 * This helper owns transient effect state such as shake, flash, and fade
 * without pushing renderer-specific concerns into `Camera2D` itself.
 */
class CameraEffects
{
	/** Camera this helper affects. */
	public var camera:Null<Camera2D>;
	/** Active shake offset applied to the camera viewport position. */
	public var shakeOffset(default, null):Point;
	/** Flash color state. */
	public var flashColor:Color = Color.WHITE;
	/** Current flash alpha in the range `0..1`. */
	public var flashAlpha(default, null):Float = 0.0;
	/** Fade color state. */
	public var fadeColor:Color = Color.BLACK;
	/** Current fade alpha in the range `0..1`. */
	public var fadeAlpha(default, null):Float = 0.0;
	/** Current shake intensity as a percentage of camera size. */
	public var shakeIntensity(default, null):Float = 0.0;
	/** Axes affected by the active shake. */
	public var shakeAxes(default, null):Axes = XY;
	/** Whether shake offsets should snap to whole pixels. */
	public var pixelPerfectShake:Bool = true;
	/** Random unit sampler used for shake. Overridable for tests. */
	public var sampleUnit:Void->Float;

	private var _flashDuration:Float = 0.0;
	private var _flashComplete:Null<Void->Void>;
	private var _fadeDuration:Float = 0.0;
	private var _fadeIn:Bool = false;
	private var _fadeComplete:Null<Void->Void>;
	private var _shakeDuration:Float = 0.0;
	private var _shakeComplete:Null<Void->Void>;

	/**
	 * Creates a screen-space effects helper for a camera.
	 *
	 * @param camera Optional camera to affect immediately.
	 */
	public function new(?camera:Camera2D)
	{
		this.camera = camera;
		shakeOffset = new Point();
		sampleUnit = Math.random;
	}

	/**
	 * Stops all active effects and clears camera references.
	 */
	public function dispose():Void
	{
		stopFX();
		camera = null;
		_flashComplete = null;
		_fadeComplete = null;
		_shakeComplete = null;
	}

	/**
	 * Assigns the camera controlled by this helper.
	 *
	 * @param camera Camera to affect.
	 * @return This helper for chaining.
	 */
	public function setCamera(camera:Camera2D):CameraEffects
	{
		removeShakeOffset();
		this.camera = camera;
		return this;
	}

	/**
	 * Starts a flash effect that fades from full alpha to zero.
	 *
	 * @param color Flash color.
	 * @param duration Duration in seconds.
	 * @param onComplete Optional callback invoked when the flash finishes.
	 * @param force When `false`, an active flash is left unchanged.
	 * @return This helper for chaining.
	 */
	public function flash(color:Color = Color.WHITE, duration:Float = 1.0, ?onComplete:Void->Void, force:Bool = false):CameraEffects
	{
		if (!force && flashAlpha > 0.0) return this;
		flashColor = color;
		_flashDuration = duration <= 0.0 ? 0.000001 : duration;
		_flashComplete = onComplete;
		flashAlpha = 1.0;
		return this;
	}

	/**
	 * Starts a fade effect, either to a color or back from it.
	 *
	 * @param color Fade color.
	 * @param duration Duration in seconds.
	 * @param fadeIn When `true`, fades from opaque to transparent instead of the reverse.
	 * @param onComplete Optional callback invoked when the fade finishes.
	 * @param force When `false`, an active fade is left unchanged.
	 * @return This helper for chaining.
	 */
	public function fade(color:Color = Color.BLACK, duration:Float = 1.0, fadeIn:Bool = false, ?onComplete:Void->Void, force:Bool = false):CameraEffects
	{
		if (!force && _fadeDuration > 0.0) return this;
		fadeColor = color;
		_fadeDuration = duration <= 0.0 ? 0.000001 : duration;
		_fadeIn = fadeIn;
		_fadeComplete = onComplete;
		fadeAlpha = fadeIn ? 0.999999 : 0.000001;
		return this;
	}

	/**
	 * Starts a viewport shake effect.
	 *
	 * @param intensity Shake amount expressed as a fraction of camera size.
	 * @param duration Duration in seconds.
	 * @param onComplete Optional callback invoked when shaking ends.
	 * @param force When `false`, an active shake is left unchanged.
	 * @param axes Axes affected by the shake.
	 * @return This helper for chaining.
	 */
	public function shake(intensity:Float = 0.05, duration:Float = 0.5, ?onComplete:Void->Void, force:Bool = true, axes:Axes = XY):CameraEffects
	{
		if (!force && _shakeDuration > 0.0) return this;
		shakeIntensity = intensity < 0.0 ? -intensity : intensity;
		_shakeDuration = duration <= 0.0 ? 0.000001 : duration;
		_shakeComplete = onComplete;
		shakeAxes = axes;
		return this;
	}

	/**
	 * Stops the current flash effect.
	 *
	 * @return This helper for chaining.
	 */
	public function stopFlash():CameraEffects
	{
		flashAlpha = 0.0;
		_flashDuration = 0.0;
		_flashComplete = null;
		return this;
	}

	/**
	 * Stops the current fade effect.
	 *
	 * @return This helper for chaining.
	 */
	public function stopFade():CameraEffects
	{
		fadeAlpha = 0.0;
		_fadeDuration = 0.0;
		_fadeComplete = null;
		return this;
	}

	/**
	 * Stops the current shake effect and removes any applied offset.
	 *
	 * @return This helper for chaining.
	 */
	public function stopShake():CameraEffects
	{
		removeShakeOffset();
		shakeIntensity = 0.0;
		_shakeDuration = 0.0;
		_shakeComplete = null;
		return this;
	}

	/**
	 * Stops every active effect.
	 *
	 * @return This helper for chaining.
	 */
	public function stopFX():CameraEffects
	{
		stopFlash();
		stopFade();
		stopShake();
		return this;
	}

	/**
	 * Advances all active camera effects by one frame.
	 *
	 * @param elapsed Elapsed frame time in seconds.
	 * @return This helper for chaining.
	 */
	public function update(elapsed:Float):CameraEffects
	{
		updateFlash(elapsed);
		updateFade(elapsed);
		updateShake(elapsed);
		return this;
	}

	private function updateFlash(elapsed:Float):Void
	{
		if (flashAlpha <= 0.0 || _flashDuration <= 0.0) return;

		flashAlpha -= elapsed / _flashDuration;
		if (flashAlpha <= 0.0)
		{
			flashAlpha = 0.0;
			if (_flashComplete != null)
			{
				var complete = _flashComplete;
				_flashComplete = null;
				complete();
			}
		}
	}

	private function updateFade(elapsed:Float):Void
	{
		if (_fadeDuration <= 0.0) return;

		if (_fadeIn)
		{
			fadeAlpha -= elapsed / _fadeDuration;
			if (fadeAlpha <= 0.0)
			{
				fadeAlpha = 0.0;
				completeFade();
			}
		}
		else
		{
			fadeAlpha += elapsed / _fadeDuration;
			if (fadeAlpha >= 1.0)
			{
				fadeAlpha = 1.0;
				completeFade();
			}
		}
	}

	private function completeFade():Void
	{
		_fadeDuration = 0.0;
		if (_fadeComplete != null)
		{
			var complete = _fadeComplete;
			_fadeComplete = null;
			complete();
		}
	}

	private function updateShake(elapsed:Float):Void
	{
		removeShakeOffset();

		if (_shakeDuration <= 0.0 || camera == null)
		{
			return;
		}

		_shakeDuration -= elapsed;
		if (_shakeDuration <= 0.0)
		{
			_shakeDuration = 0.0;
			shakeIntensity = 0.0;
			if (_shakeComplete != null)
			{
				var complete = _shakeComplete;
				_shakeComplete = null;
				complete();
			}
			return;
		}

		var offsetX = 0.0;
		var offsetY = 0.0;

		if (shakeAxes.x)
		{
			offsetX = nextSignedUnit() * shakeIntensity * camera.width;
			if (pixelPerfectShake) offsetX = Math.round(offsetX);
		}

		if (shakeAxes.y)
		{
			offsetY = nextSignedUnit() * shakeIntensity * camera.height;
			if (pixelPerfectShake) offsetY = Math.round(offsetY);
		}

		shakeOffset.setTo(offsetX, offsetY);
		camera.x += offsetX;
		camera.y += offsetY;
	}

	private inline function nextSignedUnit():Float
	{
		return sampleUnit() * 2.0 - 1.0;
	}

	private inline function removeShakeOffset():Void
	{
		if (camera != null && (shakeOffset.x != 0.0 || shakeOffset.y != 0.0))
		{
			camera.x -= shakeOffset.x;
			camera.y -= shakeOffset.y;
		}
		shakeOffset.setTo(0.0, 0.0);
	}
}
