package mvz2.data;

/**
 * CJK-aware line-wrapping utility for Heaps h2d.Text.
 * Heaps' built-in h2d.Text.maxWidth only splits lines at ASCII spaces, causing
 * continuous Chinese sentences to overflow speech bubbles and dialog panels.
 * This utility measures each character's exact advance width and inserts '\n'
 * cleanly at the container boundary while respecting existing '\n' breaks,
 * ASCII words, and Chinese closing punctuation.
 */
class TextWrap {
	static inline function isClosingPunct(code:Int):Bool {
		return code == 0x3002 // 。
			|| code == 0xFF0C // ，
			|| code == 0xFF01 // ！
			|| code == 0xFF1F // ？
			|| code == 0x3001 // 、
			|| code == 0xFF1B // ；
			|| code == 0xFF1A // ：
			|| code == 0xFF09 // ）
			|| code == 0x300B // 》
			|| code == 0x3011 // 】
			|| code == 0x201D // ”
			|| code == 0x2019 // ’
			|| code == 0x2026 // …
			|| code == 0x002E // .
			|| code == 0x002C // ,
			|| code == 0x0021 // !
			|| code == 0x003F // ?
			|| code == 0x0029 // )
			|| code == 0x005D; // ]
	}

	static inline function isAsciiWordChar(code:Int):Bool {
		return (code >= 0x30 && code <= 0x39)
			|| (code >= 0x41 && code <= 0x5A)
			|| (code >= 0x61 && code <= 0x7A)
			|| code == 0x2D
			|| code == 0x5F;
	}

	public static function wrap(text:String, maxWidthPx:Float, measureChar:Int->Float):String {
		if (text == null || text.length == 0 || maxWidthPx <= 0) return text == null ? "" : text;

		var out = new StringBuf();
		var paragraphs = text.split("\n");
		for (pIdx in 0...paragraphs.length) {
			if (pIdx > 0) out.addChar(10); // '\n'
			var para = StringTools.replace(paragraphs[pIdx], "\r", "");
			var lineW = 0.0;
			var i = 0;
			var len = para.length;

			while (i < len) {
				var code = StringTools.fastCodeAt(para, i);

				// Keep contiguous ASCII alphanumeric words together if the whole word fits on a fresh line
				if (isAsciiWordChar(code)) {
					var j = i;
					var wordW = 0.0;
					while (j < len && isAsciiWordChar(StringTools.fastCodeAt(para, j))) {
						wordW += measureChar(StringTools.fastCodeAt(para, j));
						j++;
					}
					if (lineW > 0 && lineW + wordW > maxWidthPx && wordW <= maxWidthPx) {
						out.addChar(10);
						lineW = 0.0;
					}
					for (k in i...j) {
						var kc = StringTools.fastCodeAt(para, k);
						var kw = measureChar(kc);
						if (lineW > 0 && lineW + kw > maxWidthPx) {
							out.addChar(10);
							lineW = 0.0;
						}
						out.add(para.charAt(k));
						lineW += kw;
					}
					i = j;
					continue;
				}

				var chW = measureChar(code);
				// Avoid leading spaces right after an automatic wrap
				if (lineW == 0 && code == 0x20) {
					i++;
					continue;
				}

				// Allow tiny tolerance (~0.45 char) so a single closing punctuation mark doesn't orphan onto a new line
				var limit = isClosingPunct(code) ? maxWidthPx + chW * 0.45 : maxWidthPx;
				if (lineW > 0 && lineW + chW > limit) {
					out.addChar(10);
					lineW = 0.0;
				}
				out.add(para.charAt(i));
				lineW += chW;
				i++;
			}
		}
		return out.toString();
	}
}
