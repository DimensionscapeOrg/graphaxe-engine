package gxe.physics.two._internal;

import gxe.physics.two.Contact2D;
import gxe.physics.two.World2D;

/**
 * The contacts a world has still to tell its listeners of.
 *
 * Box2D finds them in the middle of its step, or while it takes a body apart, and refuses any change to its world until
 * it is done. They wait here until then, so that a listener may add, move and destroy whatever it likes.
 */
@:dox(hide)
class ContactQueue2D
{
	private var world:World2D;
	private var waiting:Array<WaitingContact> = [];
	/** How many at the front of `waiting` are told already. **/
	private var numTold:Int = 0;
	private var telling:Bool = false;

	public function new(world:World2D)
	{
		this.world = world;
	}

	public function add(contact:Contact2D, begins:Bool):Void
	{
		waiting.push({contact: contact, begins: begins});
	}

	/** Drops what waits: its world is gone. **/
	public function clear():Void
	{
		waiting.resize(0);
	}

	/**
	 * Tells the listeners of every waiting contact, and of those that begin or end because of what the listeners do.
	 * After one that throws, the rest wait for the next time.
	 */
	public function tell():Void
	{
		if (telling) return;
		telling = true;
		try
		{
			while (numTold < waiting.length)
			{
				var next = waiting[numTold++];
				if (!next.begins) world.emitEndContact(next.contact);
				else if (isAttached(next.contact)) world.emitBeginContact(next.contact);
				else dropEndOf(next.contact);
			}
		}
		catch (error:Dynamic)
		{
			waiting.splice(0, numTold);
			numTold = 0;
			telling = false;
			throw error;
		}
		waiting.resize(0);
		numTold = 0;
		telling = false;
	}

	/** Whether both shapes are still where they touched. A listener told before may have taken one of them out. **/
	private function isAttached(contact:Contact2D):Bool
	{
		return contact.shapeA.body == contact.bodyA && contact.bodyA.world == world
			&& contact.shapeB.body == contact.bodyB && contact.bodyB.world == world;
	}

	/** A contact whose begin nobody heard of has no end to tell either. **/
	private function dropEndOf(contact:Contact2D):Void
	{
		for (index in numTold...waiting.length)
		{
			var other = waiting[index];
			if (!other.begins && other.contact.shapeA == contact.shapeA && other.contact.shapeB == contact.shapeB)
			{
				waiting.splice(index, 1);
				return;
			}
		}
	}
}

private typedef WaitingContact =
{
	contact:Contact2D,
	begins:Bool
}
