package;

import gx.display.BitmapData;

/**
	Compares what is drawn from a page of packed pictures with the same drawn from the pictures themselves. The texels are
	the same but their places in the texture are not, and each renderer rounds places in its own way: the results are the
	same to the last bit on some, and a step apart on others.
**/
class PixelCheck {
	/**
		Whether the two are as good as the same at a pixel: no channel is more than `steps` of 255 apart, or, with
		`edges`, beyond the colours next to that pixel. The second is for where a small step makes a big one: at the
		border of an enlarged texel, and on the edge a distance field draws.
	**/
	public static function near(expected:BitmapData, actual:BitmapData, x:Int, y:Int, steps:Int, edges:Bool = false):Bool {
		var is = actual.getPixel32(x, y), should = expected.getPixel32(x, y);
		if (is == should) return true;
		var around = edges ? 1 : 0;
		for (shift in [0, 8, 16, 24]) {
			var least = 255, most = 0;
			for (row in y - around...y + around + 1) for (column in x - around...x + around + 1) {
				if (row < 0 || column < 0 || row >= expected.height || column >= expected.width) continue;
				var one = (expected.getPixel32(column, row) >>> shift) & 255;
				if (one < least) least = one;
				if (one > most) most = one;
			}
			var at = (is >>> shift) & 255;
			if (at < least - steps || at > most + steps) return false;
		}
		return true;
	}

	/** The two colours at a pixel, for the message of a check that failed. **/
	public static function colors(expected:BitmapData, actual:BitmapData, x:Int, y:Int):String {
		return " at " + x + "," + y + ": " + StringTools.hex(actual.getPixel32(x, y), 8) + ", not " + StringTools.hex(expected.getPixel32(x, y), 8);
	}
}
