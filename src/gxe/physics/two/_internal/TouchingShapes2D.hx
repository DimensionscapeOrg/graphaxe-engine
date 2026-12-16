package gxe.physics.two._internal;

import haxe.ds.ObjectMap;
import gxe.physics.two.Contact2D;
import gxe.physics.two.Shape2D;

/**
 * Which shapes of a native world touch.
 *
 * Native Box2D tells of a contact that ends because its shape goes only in the next step, when nobody knows that shape
 * any more, and it makes some contacts anew, as when a filter changes, though the shapes never came apart. With what
 * touches known here, listeners hear of an end at once and of nothing that only looks like one, as they do from the
 * Box2D in Haxe.
 */
@:dox(hide)
class TouchingShapes2D
{
	private var queue:ContactQueue2D;
	private var pairs:ObjectMap<Shape2D, Array<TouchingPair>> = new ObjectMap();
	private var stepIndex:Int = 0;

	public function new(queue:ContactQueue2D)
	{
		this.queue = queue;
	}

	/** Call before the contacts of each step, first those that begin and then those that end. **/
	public function beginStep():Void
	{
		stepIndex++;
	}

	public function begin(contact:Contact2D):Void
	{
		var pair = find(contact.shapeA, contact.shapeB);
		if (pair != null)
		{
			pair.begunAt = stepIndex;
			return;
		}

		pair = {shapeA: contact.shapeA, shapeB: contact.shapeB, begunAt: stepIndex};
		pairsOf(pair.shapeA).push(pair);
		pairsOf(pair.shapeB).push(pair);
		queue.add(contact, true);
	}

	public function end(shapeA:Shape2D, shapeB:Shape2D):Void
	{
		var pair = find(shapeA, shapeB);
		// A contact never begins and ends in one step: what ended is an older one between the same shapes
		if (pair == null || pair.begunAt == stepIndex) return;
		remove(pair);
	}

	/** Ends all that touches a shape which is about to go. **/
	public function endAll(shape:Shape2D):Void
	{
		var own = pairs.get(shape);
		while (own != null && own.length > 0) remove(own[0]);
	}

	private function find(shapeA:Shape2D, shapeB:Shape2D):TouchingPair
	{
		var ofA = pairs.get(shapeA);
		var ofB = pairs.get(shapeB);
		if (ofA == null || ofB == null) return null;
		// The ground touches far more than what stands on it does
		var fewer = ofA.length < ofB.length ? ofA : ofB;
		for (pair in fewer)
		{
			if ((pair.shapeA == shapeA && pair.shapeB == shapeB) || (pair.shapeA == shapeB && pair.shapeB == shapeA)) return pair;
		}
		return null;
	}

	private function remove(pair:TouchingPair):Void
	{
		removeFrom(pair.shapeA, pair);
		removeFrom(pair.shapeB, pair);
		queue.add(new Contact2D().set(pair.shapeA.body.world, pair.shapeA.body, pair.shapeB.body, pair.shapeA, pair.shapeB), false);
	}

	private function pairsOf(shape:Shape2D):Array<TouchingPair>
	{
		var own = pairs.get(shape);
		if (own == null)
		{
			own = [];
			pairs.set(shape, own);
		}
		return own;
	}

	private function removeFrom(shape:Shape2D, pair:TouchingPair):Void
	{
		var own = pairs.get(shape);
		own.remove(pair);
		if (own.length == 0) pairs.remove(shape);
	}
}

private typedef TouchingPair =
{
	shapeA:Shape2D,
	shapeB:Shape2D,
	/** The step in which their contact last began. **/
	begunAt:Int
}
