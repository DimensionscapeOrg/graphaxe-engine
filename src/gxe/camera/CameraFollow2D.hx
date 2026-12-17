package gxe.camera;

import gx.math.Point;
import gx.math.Rectangle;
import gxe.utils.MathUtil;

/**
 * Lightweight 2D camera-follow helper that layers behavior onto `Camera2D`
 * without bloating the camera state type itself.
 *
 * @example
 * ```haxe
 * var follow = new CameraFollow2D(camera);
 * follow.follow(playerBody, PLATFORMER, 0.15);
 * follow.update(elapsed);
 * ```
 */
class CameraFollow2D
{
	/** Camera this helper drives. */
	public var camera:Null<Camera2D>;
	/** Current follow target. */
	public var target:Null<CameraTarget2D>;
	/** Active follow style preset. */
	public var style:CameraFollowStyle2D = LOCKON;
	/** Follow smoothing amount where `1.0` snaps immediately. */
	public var followLerp:Float = 1.0;
	/** Optional deadzone in camera raw viewport units. A style's own follows the camera's size; one set here stays. */
	public var deadzone:Null<Rectangle>;
	/** Additional world-space offset applied to the target. */
	public var targetOffset(default, null):Point;
	/** Lead amount based on target movement delta per update. Screen by screen has none. */
	public var followLead(default, null):Point;

	private var _lastTargetPosition:Null<Point>;
	private var _scrollTarget:Point;
	private var _roomX:Int = 0;
	private var _roomY:Int = 0;
	/** Whether the deadzone is the style's, as `_styleZone` still has it, for a camera of `_styleSize`. */
	private var _styled:Bool = false;
	private var _styleZone:Null<Rectangle>;
	private var _styleSize:Point;

	/**
	 * Creates a follow helper for a `Camera2D`.
	 *
	 * @param camera Optional camera to control immediately.
	 */
	public function new(?camera:Camera2D)
	{
		this.camera = camera;
		targetOffset = new Point();
		followLead = new Point();
		_scrollTarget = new Point();
		_styleSize = new Point();
	}

	/**
	 * Releases camera/target references and clears transient follow state.
	 */
	public function dispose():Void
	{
		camera = null;
		target = null;
		deadzone = null;
		_lastTargetPosition = null;
	}

	/**
	 * Assigns the camera controlled by this helper.
	 *
	 * @param camera Camera to drive.
	 * @return This helper for chaining.
	 */
	public function setCamera(camera:Camera2D):CameraFollow2D
	{
		this.camera = camera;
		return this;
	}

	/**
	 * Begins following a target using a preset style and interpolation amount.
	 *
	 * @param target Target value object exposing `x`, `y`, `width`, and `height`.
	 * @param style Follow-style preset that determines the default deadzone.
	 * @param lerp Follow smoothing amount where `1.0` snaps immediately.
	 * @return This helper for chaining.
	 */
	public function follow(target:CameraTarget2D, style:CameraFollowStyle2D = LOCKON, lerp:Float = 1.0):CameraFollow2D
	{
		this.target = target;
		this.style = style;
		followLerp = MathUtil.bound(lerp, 0.0, 1.0);
		_lastTargetPosition = null;
		applyStyle();
		return this;
	}

	/**
	 * Clears the current follow target and any cached lead state.
	 *
	 * @return This helper for chaining.
	 */
	public function stopFollowing():CameraFollow2D
	{
		target = null;
		_lastTargetPosition = null;
		return this;
	}

	/**
	 * Overrides the active deadzone rectangle.
	 *
	 * @param x Deadzone X in camera viewport units.
	 * @param y Deadzone Y in camera viewport units.
	 * @param width Deadzone width in camera viewport units.
	 * @param height Deadzone height in camera viewport units.
	 * @return This helper for chaining.
	 */
	public function setDeadzone(x:Float, y:Float, width:Float, height:Float):CameraFollow2D
	{
		if (deadzone == null) deadzone = new Rectangle();
		deadzone.setTo(x, y, width, height);
		_styled = false;
		return this;
	}

	/**
	 * Removes the active deadzone so the target is centered directly.
	 *
	 * @return This helper for chaining.
	 */
	public function clearDeadzone():CameraFollow2D
	{
		deadzone = null;
		_styled = false;
		return this;
	}

	/**
	 * Recomputes the target position and snaps the camera there immediately.
	 *
	 * @return This helper for chaining.
	 */
	public function snapToTarget():CameraFollow2D
	{
		if (camera == null || target == null) return this;
		updateFollowTarget();
		camera.setScroll(_scrollTarget.x, _scrollTarget.y);
		return this;
	}

	/**
	 * Advances the follow simulation by one frame.
	 *
	 * @param elapsed Elapsed frame time in seconds.
	 * @return This helper for chaining.
	 */
	public function update(elapsed:Float):CameraFollow2D
	{
		if (camera == null)
		{
			return this;
		}

		if (target == null)
		{
			camera.clampScroll();
			return this;
		}

		updateFollowTarget();

		if (followLerp >= 1.0)
		{
			camera.setScroll(_scrollTarget.x, _scrollTarget.y);
		}
		else if (followLerp > 0.0)
		{
			var adjustedLerp = MathUtil.getElapsedLerp(followLerp, elapsed);
			camera.setScroll(
				camera.scroll.x + (_scrollTarget.x - camera.scroll.x) * adjustedLerp,
				camera.scroll.y + (_scrollTarget.y - camera.scroll.y) * adjustedLerp
			);
		}
		else
		{
			camera.clampScroll();
		}

		return this;
	}

	/** Makes the style's deadzone anew for a camera that got its size, or was given, later. */
	private function fitDeadzone():Void
	{
		if (!_styled || (camera.width == _styleSize.x && camera.height == _styleSize.y)) return;
		// Unless the game changed it in place, which makes it the game's
		if (_styleZone == null ? deadzone == null : _styleZone.equals(deadzone)) applyStyle();
		else _styled = false;
	}

	private function applyStyle():Void
	{
		if (camera == null)
		{
			deadzone = null;
			_styled = true;
			_styleZone = null;
			_styleSize.setTo(-1.0, -1.0);
			return;
		}

		switch (style)
		{
			case LOCKON:
				var w = target != null ? target.width : 0.0;
				var h = target != null ? target.height : 0.0;
				setDeadzone((camera.width - w) * 0.5, (camera.height - h) * 0.5 - h * 0.25, w, h);

			case PLATFORMER:
				var w = camera.width / 8.0;
				var h = camera.height / 3.0;
				setDeadzone((camera.width - w) * 0.5, (camera.height - h) * 0.5 - h * 0.25, w, h);

			case TOPDOWN:
				var helper = Math.max(camera.width, camera.height) / 4.0;
				setDeadzone((camera.width - helper) * 0.5, (camera.height - helper) * 0.5, helper, helper);

			case TOPDOWN_TIGHT:
				var helper = Math.max(camera.width, camera.height) / 8.0;
				setDeadzone((camera.width - helper) * 0.5, (camera.height - helper) * 0.5, helper, helper);

			case SCREEN_BY_SCREEN:
				setDeadzone(0.0, 0.0, camera.width, camera.height);

			case NO_DEAD_ZONE:
				deadzone = null;
		}

		_styled = true;
		_styleSize.setTo(camera.width, camera.height);
		_styleZone = deadzone != null ? deadzone.clone() : null;
	}

	private function updateFollowTarget():Void
	{
		if (camera == null || target == null) return;
		fitDeadzone();

		var targetX = target.x + targetOffset.x;
		var targetY = target.y + targetOffset.y;

		if (style == SCREEN_BY_SCREEN && deadzone != null)
		{
			// Found from where the target is, not counted in screens passed: a target can jump over some, and a camera that
			// glides, or is at its bounds, has it out of view for many frames. Zooming is about the view's middle, so rooms
			// begin where the view does at a scroll of 0.
			_roomX = roomOf(_roomX, targetX - (camera.width - camera.viewWidth) * 0.5, target.width, camera.viewWidth);
			_roomY = roomOf(_roomY, targetY - (camera.height - camera.viewHeight) * 0.5, target.height, camera.viewHeight);
			_scrollTarget.setTo(_roomX * camera.viewWidth, _roomY * camera.viewHeight);
		}
		else if (deadzone == null)
		{
			_scrollTarget.setTo(
				targetX + target.width * 0.5 - camera.width * 0.5,
				targetY + target.height * 0.5 - camera.height * 0.5
			);
		}
		else
		{
			var edge = targetX - deadzone.x;
			if (_scrollTarget.x > edge)
			{
				_scrollTarget.x = edge;
			}

			edge = targetX + target.width - deadzone.x - deadzone.width;
			if (_scrollTarget.x < edge)
			{
				_scrollTarget.x = edge;
			}

			edge = targetY - deadzone.y;
			if (_scrollTarget.y > edge)
			{
				_scrollTarget.y = edge;
			}

			edge = targetY + target.height - deadzone.y - deadzone.height;
			if (_scrollTarget.y < edge)
			{
				_scrollTarget.y = edge;
			}

			if (followLead.x != 0.0 || followLead.y != 0.0)
			{
				if (_lastTargetPosition == null)
				{
					_lastTargetPosition = new Point(target.x, target.y);
				}

				_scrollTarget.x += (target.x - _lastTargetPosition.x) * followLead.x;
				_scrollTarget.y += (target.y - _lastTargetPosition.y) * followLead.y;
				_lastTargetPosition.setTo(target.x, target.y);
			}
		}
	}

	/** The room along one axis that shows a target: the one it was in until it has left that altogether. */
	private static function roomOf(room:Int, position:Float, size:Float, roomSize:Float):Int
	{
		if (roomSize <= 0.0) return room;
		if (position >= (room + 1) * roomSize) return Math.floor(position / roomSize);
		if (position + size < room * roomSize) return Math.floor((position + size) / roomSize);
		return room;
	}
}
