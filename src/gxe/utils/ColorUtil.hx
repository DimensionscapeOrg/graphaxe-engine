package gxe.utils;

import gx.utils.Color;

/**
 * Companion helpers for `gx.utils.Color`.
 *
 * Graphaxe core owns the `Color` value type itself. `ColorUtil` fills in the
 * broader game-development helper surface around it without duplicating the
 * core color primitive.
 */
class ColorUtil
{
	public static inline function fromRGBFloat(red:Float, green:Float, blue:Float, alpha:Float = 1.0):Color
	{
		return Color.argb(
			floatChannelToByte(alpha),
			floatChannelToByte(red),
			floatChannelToByte(green),
			floatChannelToByte(blue)
		);
	}

	public static function fromHSB(hue:Float, saturation:Float, brightness:Float, alpha:Float = 1.0):Color
	{
		var normalizedHue = hue % 360.0;
		if (normalizedHue < 0.0) normalizedHue += 360.0;

		var clampedSaturation = MathUtil.bound(saturation, 0.0, 1.0);
		var clampedBrightness = MathUtil.bound(brightness, 0.0, 1.0);
		var chroma = clampedBrightness * clampedSaturation;
		var segment = normalizedHue / 60.0;
		var x = chroma * (1.0 - Math.abs(segment % 2.0 - 1.0));
		var base = clampedBrightness - chroma;

		var red = 0.0;
		var green = 0.0;
		var blue = 0.0;

		if (segment < 1.0)
		{
			red = chroma;
			green = x;
		}
		else if (segment < 2.0)
		{
			red = x;
			green = chroma;
		}
		else if (segment < 3.0)
		{
			green = chroma;
			blue = x;
		}
		else if (segment < 4.0)
		{
			green = x;
			blue = chroma;
		}
		else if (segment < 5.0)
		{
			red = x;
			blue = chroma;
		}
		else
		{
			red = chroma;
			blue = x;
		}

		return fromRGBFloat(red + base, green + base, blue + base, alpha);
	}

	public static function fromHSL(hue:Float, saturation:Float, lightness:Float, alpha:Float = 1.0):Color
	{
		var normalizedHue = hue % 360.0;
		if (normalizedHue < 0.0) normalizedHue += 360.0;

		var clampedSaturation = MathUtil.bound(saturation, 0.0, 1.0);
		var clampedLightness = MathUtil.bound(lightness, 0.0, 1.0);
		var chroma = (1.0 - Math.abs(2.0 * clampedLightness - 1.0)) * clampedSaturation;
		var segment = normalizedHue / 60.0;
		var x = chroma * (1.0 - Math.abs(segment % 2.0 - 1.0));
		var match = clampedLightness - chroma * 0.5;

		var red = 0.0;
		var green = 0.0;
		var blue = 0.0;

		if (segment < 1.0)
		{
			red = chroma;
			green = x;
		}
		else if (segment < 2.0)
		{
			red = x;
			green = chroma;
		}
		else if (segment < 3.0)
		{
			green = chroma;
			blue = x;
		}
		else if (segment < 4.0)
		{
			green = x;
			blue = chroma;
		}
		else if (segment < 5.0)
		{
			red = x;
			blue = chroma;
		}
		else
		{
			red = chroma;
			blue = x;
		}

		return fromRGBFloat(red + match, green + match, blue + match, alpha);
	}

	public static function gradient(startColor:Color, endColor:Color, steps:Int):Array<Color>
	{
		var result:Array<Color> = [];
		if (steps <= 0) return result;
		if (steps == 1)
		{
			result.push(startColor);
			return result;
		}

		for (step in 0...steps)
		{
			result.push(Color.interpolate(startColor, endColor, step / (steps - 1)));
		}

		return result;
	}

	public static inline function multiply(lhs:Color, rhs:Color):Color
	{
		return fromRGBFloat(
			(Color.getRed(lhs) / 255.0) * (Color.getRed(rhs) / 255.0),
			(Color.getGreen(lhs) / 255.0) * (Color.getGreen(rhs) / 255.0),
			(Color.getBlue(lhs) / 255.0) * (Color.getBlue(rhs) / 255.0),
			(Color.getAlpha(lhs) / 255.0) * (Color.getAlpha(rhs) / 255.0)
		);
	}

	public static inline function add(lhs:Color, rhs:Color):Color
	{
		return Color.argb(
			clampByte(Color.getAlpha(lhs) + Color.getAlpha(rhs)),
			clampByte(Color.getRed(lhs) + Color.getRed(rhs)),
			clampByte(Color.getGreen(lhs) + Color.getGreen(rhs)),
			clampByte(Color.getBlue(lhs) + Color.getBlue(rhs))
		);
	}

	public static inline function subtract(lhs:Color, rhs:Color):Color
	{
		return Color.argb(
			clampByte(Color.getAlpha(lhs) - Color.getAlpha(rhs)),
			clampByte(Color.getRed(lhs) - Color.getRed(rhs)),
			clampByte(Color.getGreen(lhs) - Color.getGreen(rhs)),
			clampByte(Color.getBlue(lhs) - Color.getBlue(rhs))
		);
	}

	public static function darken(color:Color, factor:Float = 0.2):Color
	{
		return Color.interpolate(color, Color.argb(Color.getAlpha(color), 0, 0, 0), MathUtil.bound(factor, 0.0, 1.0));
	}

	public static function lighten(color:Color, factor:Float = 0.2):Color
	{
		return Color.interpolate(color, Color.argb(Color.getAlpha(color), 255, 255, 255), MathUtil.bound(factor, 0.0, 1.0));
	}

	public static inline function invert(color:Color):Color
	{
		return Color.argb(
			Color.getAlpha(color),
			255 - Color.getRed(color),
			255 - Color.getGreen(color),
			255 - Color.getBlue(color)
		);
	}

	public static inline function toHexString(color:Color, includeAlpha:Bool = true, prefix:Bool = true):String
	{
		return (prefix ? "0x" : "")
			+ (includeAlpha ? StringTools.hex(Color.getAlpha(color), 2) : "")
			+ StringTools.hex(Color.getRed(color), 2)
			+ StringTools.hex(Color.getGreen(color), 2)
			+ StringTools.hex(Color.getBlue(color), 2);
	}

	public static inline function toWebString(color:Color):String
	{
		return "#" + toHexString(color, false, false);
	}

	private static inline function floatChannelToByte(value:Float):Int
	{
		return Std.int(Math.round(MathUtil.bound(value, 0.0, 1.0) * 255.0));
	}

	private static inline function clampByte(value:Int):Int
	{
		return Std.int(MathUtil.bound(value, 0, 255));
	}
}
