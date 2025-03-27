package gxe.utils;

using StringTools;

/**
 * General string formatting and cleanup helpers for gameplay-facing code.
 */
class StringUtil
{
	private static var romanPattern = ~/^(?=[MDCLXVI])M*(C[MD]|D?C*)(X[CL]|L?X*)(I[XV]|V?I*)$/i;
	private static var underscorePattern = ~/[^a-z0-9]+/g;
	private static var titleCaseExempt:Array<String> = [
		"a", "an", "the", "at", "by", "for", "in", "of", "on", "to", "up", "and", "as", "but", "or", "nor"
	];

	/**
	 * Formats a duration in seconds as `M:SS` or `M:SS.hh`.
	 *
	 * @param seconds Duration in seconds.
	 * @param showMilliseconds When `true`, appends two decimal places for hundredths.
	 * @return Formatted time string.
	 */
	public static function formatTime(seconds:Float, showMilliseconds:Bool = false):String
	{
		var result = Std.int(seconds / 60) + ":";
		var helper = Std.int(seconds) % 60;
		if (helper < 10) result += "0";
		result += helper;

		if (showMilliseconds)
		{
			result += ".";
			helper = Std.int((seconds - Std.int(seconds)) * 100);
			if (helper < 10) result += "0";
			result += helper;
		}

		return result;
	}

	/**
	 * Formats a byte count using binary `1024` thresholds.
	 *
	 * @param bytes Byte count to format.
	 * @param precision Decimal precision for scaled units.
	 * @return Human-readable byte string.
	 */
	public static function formatBytes(bytes:Float, precision:Int = 2):String
	{
		var units = ["Bytes", "kB", "MB", "GB", "TB", "PB"];
		var unitIndex = 0;
		while (bytes >= 1024.0 && unitIndex < units.length - 1)
		{
			bytes /= 1024.0;
			unitIndex++;
		}

		return MathUtil.roundDecimal(bytes, precision) + units[unitIndex];
	}

	/**
	 * Removes every non-digit character from a string.
	 *
	 * @param input Source string.
	 * @return String containing only numeric characters.
	 */
	public static function filterDigits(input:String):String
	{
		var output = new StringBuf();
		for (i in 0...input.length)
		{
			var code = input.charCodeAt(i);
			if (code >= "0".code && code <= "9".code)
			{
				output.addChar(code);
			}
		}
		return output.toString();
	}

	public static inline function contains(value:String, search:String):Bool
	{
		return value != null && search != null && value.contains(search);
	}

	public static inline function remove(value:String, sub:String):String
	{
		return value == null || sub == null ? value : value.replace(sub, "");
	}

	public static inline function insert(value:String, position:Int, insertion:String):String
	{
		if (value == null || insertion == null) return value;
		var clamped = Std.int(MathUtil.bound(position, 0, value.length));
		return value.substr(0, clamped) + insertion + value.substr(clamped);
	}

	public static function sortAlphabetically(list:Array<String>):Array<String>
	{
		return sortCaseInsensitive(list);
	}

	/**
	 * Sorts a string array case-insensitively in place.
	 *
	 * @param list String array to sort.
	 * @return The same array instance for chaining.
	 */
	public static function sortCaseInsensitive(list:Array<String>):Array<String>
	{
		list.sort(function(a, b)
		{
			var lowerA = a.toLowerCase();
			var lowerB = b.toLowerCase();
			if (lowerA < lowerB) return -1;
			if (lowerA > lowerB) return 1;
			return 0;
		});
		return list;
	}

	public static inline function isNullOrEmpty(value:String):Bool
	{
		return value == null || value.length == 0;
	}

	public static function toUnderscoreCase(value:String):String
	{
		return toSnakeCase(value);
	}

	/**
	 * Converts a string to snake_case.
	 *
	 * @param value Source string.
	 * @return Snake-cased string.
	 */
	public static function toSnakeCase(value:String):String
	{
		return underscorePattern.replace(value.toLowerCase(), "_");
	}

	/**
	 * Converts a string to title case with small-word exceptions.
	 *
	 * Roman numerals are preserved in uppercase.
	 *
	 * @param value Source string.
	 * @return Title-cased string.
	 */
	public static function toTitleCase(value:String):String
	{
		var words = value.toLowerCase().split(" ");
		for (i in 0...words.length)
		{
			if (isRomanNumeral(words[i]))
			{
				words[i] = words[i].toUpperCase();
			}
			else if (i == 0 || titleCaseExempt.indexOf(words[i]) == -1)
			{
				words[i] = uppercaseFirst(words[i]);
			}
		}

		return words.join(" ");
	}

	/**
	 * Capitalizes the first letter of each whitespace-delimited word.
	 *
	 * @param value Source string.
	 * @return Capitalized string.
	 */
	public static function capitalizeFirstLetters(value:String):String
	{
		if (value == null || value.length == 0) return value;

		var output = new StringBuf();
		var capitalizeNext = true;
		for (i in 0...value.length)
		{
			var char = value.charAt(i);
			if (capitalizeNext && char >= "a" && char <= "z")
			{
				output.add(char.toUpperCase());
			}
			else
			{
				output.add(char);
			}

			capitalizeNext = char == " " || char == "\t" || char == "\n" || char == "\r";
		}

		return output.toString();
	}

	public static inline function isRomanNumeral(value:String):Bool
	{
		return value != null && romanPattern.match(value);
	}

	private static inline function uppercaseFirst(value:String):String
	{
		if (value == null || value.length == 0) return value;
		return value.charAt(0).toUpperCase() + value.substr(1);
	}
}
