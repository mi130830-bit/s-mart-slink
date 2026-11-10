/// Barcode input normalization helpers (mirrors POS Desktop Kedmanee fix).
class SLinkBarcodeUtils {
  static const Map<String, String> _thaiToEng = {
    'ๅ': '1',
    '/': '2',
    '-': '3',
    'ภ': '4',
    'ถ': '5',
    'ุ': '6',
    'ึ': '7',
    'ค': '8',
    'ต': '9',
    'จ': '0',
    'ข': '-',
    'ช': '=',
    'ๆ': 'q',
    'ไ': 'w',
    'ำ': 'e',
    'พ': 'r',
    'ะ': 't',
    'ั': 'y',
    'ี': 'u',
    'ร': 'i',
    'น': 'o',
    'ย': 'p',
    'บ': '[',
    'ล': ']',
    'ฃ': '\\',
    'ฟ': 'a',
    'ห': 's',
    'ก': 'd',
    'ด': 'f',
    'เ': 'g',
    '้': 'h',
    '่': 'j',
    'า': 'k',
    'ส': 'l',
    'ว': ';',
    'ง': '\'',
    'ผ': 'z',
    'ป': 'x',
    'แ': 'c',
    'อ': 'v',
    'ิ': 'b',
    'ื': 'n',
    'ท': 'm',
    'ม': ',',
    'ใ': '.',
    'ฝ': '/',
    '+': '!',
    '๑': '@',
    '๒': '#',
    '๓': '\$',
    '๔': '%',
    'ู': '^',
    '฿': '&',
    '๕': '*',
    '๖': '(',
    '๗': ')',
    '๘': '_',
    '๙': '+',
    '๐': 'Q',
    '"': 'W',
    'ฎ': 'E',
    'ฑ': 'R',
    'ธ': 'T',
    'ํ': 'Y',
    '๊': 'U',
    'ณ': 'I',
    'ฯ': 'O',
    'ญ': 'P',
    'ฐ': '{',
    ',': '}',
    'ฅ': '|',
    'ฤ': 'A',
    'ฆ': 'S',
    'ฏ': 'D',
    'โ': 'F',
    'ฌ': 'G',
    '็': 'H',
    '๋': 'J',
    'ษ': 'K',
    'ศ': 'L',
    'ซ': ':',
    '.': '"',
    '(': 'Z',
    ')': 'X',
    'ฉ': 'C',
    'ฮ': 'V',
    'ฺ': 'B',
    '์': 'N',
    '?': 'M',
    'ฒ': '<',
    'ฬ': '>',
    'ฦ': '?',
  };

  static final RegExp _thaiRegex = RegExp(r'[\u0E00-\u0E7F]');
  static final RegExp _barcodeCandidateRegex = RegExp(r'^[0-9]{3,}$');

  /// If [input] contains Thai characters from a Thai-keyboard barcode scan
  /// and converts cleanly to an ASCII barcode token, returns the converted code.
  /// Otherwise returns trimmed [input] untouched so Thai name searches work.
  static String normalizeBarcodeCandidate(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty || !_thaiRegex.hasMatch(trimmed)) return trimmed;

    final buffer = StringBuffer();
    for (int i = 0; i < trimmed.length; i++) {
      final ch = trimmed[i];
      buffer.write(_thaiToEng[ch] ?? ch);
    }
    final converted = buffer.toString().trim();
    if (!_thaiRegex.hasMatch(converted) &&
        _barcodeCandidateRegex.hasMatch(converted)) {
      return converted;
    }
    return trimmed;
  }
}
