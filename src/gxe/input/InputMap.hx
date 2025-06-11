package gxe.input;

import haxe.ds.StringMap;
import gxe.input.InputAxisBinding;
import gxe.input.InputButtonBinding;
import gxe.input.InputManager;
import gxe.input.InputPressType;

/**
 * Action and axis binding container used by `InputManager`.
 *
 * `InputMap` owns the logical mapping layer only. It does not listen to host
 * events and does not maintain per-frame device state on its own. Instead, it
 * delegates raw binding evaluation back into an `InputManager`, which keeps the
 * frame-hot path focused on low-latency device sampling.
 */
class InputMap
{
	private var actionBindings:StringMap<Array<InputButtonBinding>>;
	private var axisBindings:StringMap<Array<InputAxisBinding>>;

	/** Creates an empty input map. */
	public function new()
	{
		actionBindings = new StringMap<Array<InputButtonBinding>>();
		axisBindings = new StringMap<Array<InputAxisBinding>>();
	}

	/**
	 * Replaces the full binding list for one logical action.
	 *
	 * @param action Logical action name such as `"jump"` or `"pause"`.
	 * @param bindings Complete replacement binding list. Pass `null` or an empty array to clear the action.
	 */
	public function setActionBindings(action:String, bindings:Array<InputButtonBinding>):Void
	{
		if (action == null || action.length == 0) return;
		if (bindings == null || bindings.length == 0)
		{
			actionBindings.remove(action);
			return;
		}

		actionBindings.set(action, bindings.copy());
	}

	/**
	 * Replaces the full binding list for one logical axis.
	 *
	 * @param axis Logical axis name such as `"moveX"` or `"lookY"`.
	 * @param bindings Complete replacement binding list. Pass `null` or an empty array to clear the axis.
	 */
	public function setAxisBindings(axis:String, bindings:Array<InputAxisBinding>):Void
	{
		if (axis == null || axis.length == 0) return;
		if (bindings == null || bindings.length == 0)
		{
			axisBindings.remove(axis);
			return;
		}

		axisBindings.set(axis, bindings.copy());
	}

	/**
	 * Appends one concrete button binding to a logical action.
	 *
	 * @param action Logical action name.
	 * @param binding Binding to append.
	 * @return The same binding instance for chaining or local reuse.
	 */
	public function bindAction(action:String, binding:InputButtonBinding):InputButtonBinding
	{
		if (action == null || action.length == 0 || binding == null) return binding;

		var bindings = actionBindings.get(action);
		if (bindings == null)
		{
			bindings = [];
			actionBindings.set(action, bindings);
		}

		bindings.push(binding);
		return binding;
	}

	/**
	 * Appends one concrete axis binding to a logical axis.
	 *
	 * @param axis Logical axis name.
	 * @param binding Binding to append.
	 * @return The same binding instance for chaining or local reuse.
	 */
	public function bindAxis(axis:String, binding:InputAxisBinding):InputAxisBinding
	{
		if (axis == null || axis.length == 0 || binding == null) return binding;

		var bindings = axisBindings.get(axis);
		if (bindings == null)
		{
			bindings = [];
			axisBindings.set(axis, bindings);
		}

		bindings.push(binding);
		return binding;
	}

	/**
	 * Removes one action binding that matches the supplied value.
	 *
	 * @param action Logical action name.
	 * @param binding Binding value to remove.
	 * @return `true` when a matching binding was removed.
	 */
	public function removeActionBinding(action:String, binding:InputButtonBinding):Bool
	{
		var bindings = actionBindings.get(action);
		if (bindings == null || binding == null) return false;

		for (index in 0...bindings.length)
		{
			if (!bindings[index].matches(binding)) continue;
			bindings.splice(index, 1);
			if (bindings.length == 0) actionBindings.remove(action);
			return true;
		}

		return false;
	}

	/**
	 * Removes one axis binding that matches the supplied value.
	 *
	 * @param axis Logical axis name.
	 * @param binding Binding value to remove.
	 * @return `true` when a matching binding was removed.
	 */
	public function removeAxisBinding(axis:String, binding:InputAxisBinding):Bool
	{
		var bindings = axisBindings.get(axis);
		if (bindings == null || binding == null) return false;

		for (index in 0...bindings.length)
		{
			if (!bindings[index].matches(binding)) continue;
			bindings.splice(index, 1);
			if (bindings.length == 0) axisBindings.remove(axis);
			return true;
		}

		return false;
	}

	/**
	 * Removes every binding registered under one action name.
	 *
	 * @param action Logical action name to clear.
	 */
	public inline function clearActionBindings(action:String):Void
	{
		if (action != null) actionBindings.remove(action);
	}

	/**
	 * Removes every binding registered under one axis name.
	 *
	 * @param axis Logical axis name to clear.
	 */
	public inline function clearAxisBindings(axis:String):Void
	{
		if (axis != null) axisBindings.remove(axis);
	}

	/** Removes every action and axis binding stored in the map. */
	public function clear():Void
	{
		actionBindings = new StringMap<Array<InputButtonBinding>>();
		axisBindings = new StringMap<Array<InputAxisBinding>>();
	}

	/**
	 * Returns a copy of the bindings currently mapped to one action name.
	 *
	 * @param action Logical action name to inspect.
	 * @return Snapshot array of bindings, which may be empty.
	 */
	public function getActionBindings(action:String):Array<InputButtonBinding>
	{
		var bindings = actionBindings.get(action);
		return bindings != null ? bindings.copy() : [];
	}

	/**
	 * Returns a copy of the bindings currently mapped to one axis name.
	 *
	 * @param axis Logical axis name to inspect.
	 * @return Snapshot array of bindings, which may be empty.
	 */
	public function getAxisBindings(axis:String):Array<InputAxisBinding>
	{
		var bindings = axisBindings.get(axis);
		return bindings != null ? bindings.copy() : [];
	}

	/**
	 * Evaluates one logical action through an input manager.
	 *
	 * @param input Input manager supplying raw device state.
	 * @param action Logical action name to query.
	 * @param pressType Press semantic to evaluate.
	 * @param holdDuration Optional hold threshold override for `HELD`.
	 * @return `true` when any mapped binding matches.
	 */
	public function matchesActionPress(input:InputManager, action:String, pressType:InputPressType, holdDuration:Float = -1.0):Bool
	{
		if (input == null) return false;

		var bindings = actionBindings.get(action);
		if (bindings == null) return false;

		for (binding in bindings)
		{
			if (input.matchesBindingPress(binding, pressType, holdDuration)) return true;
		}
		return false;
	}

	/**
	 * Returns the longest current hold duration among bindings mapped to one action.
	 *
	 * @param input Input manager supplying raw device state.
	 * @param action Logical action name to query.
	 * @return Longest current hold duration in seconds, or `0.0` when nothing is down.
	 */
	public function getActionHoldDuration(input:InputManager, action:String):Float
	{
		if (input == null) return 0.0;

		var bindings = actionBindings.get(action);
		if (bindings == null) return 0.0;

		var strongest = 0.0;
		for (binding in bindings)
		{
			var duration = input.getBindingHoldDuration(binding);
			if (duration > strongest) strongest = duration;
		}
		return strongest;
	}

	/**
	 * Returns the summed raw value of one logical axis.
	 *
	 * @param input Input manager supplying raw device state.
	 * @param axis Logical axis name to query.
	 * @return Summed axis value, or `0.0` when no bindings are registered.
	 */
	public function getAxis(input:InputManager, axis:String):Float
	{
		if (input == null) return 0.0;

		var bindings = axisBindings.get(axis);
		if (bindings == null) return 0.0;

		var value = 0.0;
		for (binding in bindings)
		{
			value += input.getBindingAxisValue(binding);
		}
		return value;
	}

	/**
	 * Returns one logical axis clamped into `[-1, 1]`.
	 *
	 * @param input Input manager supplying raw device state.
	 * @param axis Logical axis name to query.
	 * @return Clamped axis value.
	 */
	public function getAxisClamped(input:InputManager, axis:String):Float
	{
		var value = getAxis(input, axis);
		return value < -1.0 ? -1.0 : (value > 1.0 ? 1.0 : value);
	}
}
