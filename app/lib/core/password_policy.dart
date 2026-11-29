/// 17) نفس قواعد كلمة السر اللي على السيرفر (backend/src/security.php → password_problem)
/// عشان اليوزر يعرف المشكلة قبل ما يبعت.
class PasswordPolicy {
  PasswordPolicy._();

  static final _letter = RegExp(r'\p{L}', unicode: true);
  static final _digit = RegExp(r'\p{N}', unicode: true);
  static final _symbol = RegExp(r'[^\p{L}\p{N}]', unicode: true);
  static final _sequence = RegExp(r'^(?:0123|1234|2345|3456|4567|5678|6789|abcd|qwer|asdf)');
  static const _common = {
    '12345678', '123456789', '1234567890', 'password', 'password1', 'password123', 'qwerty123',
    'qwertyuiop', '11111111', '00000000', '12121212', '87654321', 'abc12345', 'abcd1234',
    'iloveyou1', 'admin123', 'welcome1', 'letmein1', 'football1', 'monkey123', '1q2w3e4r',
    'zaq12wsx', 'passw0rd', 'p@ssw0rd', 'wanas123', 'wanas1234', 'ونس12345',
  };

  /// بيرجع رسالة المشكلة، أو null لو كلمة السر قوية
  static String? problem(String p, [String nickname = '']) {
    final len = p.runes.length;
    if (len < 8) return 'كلمة السر لازم 8 حروف على الأقل';
    if (len > 128) return 'كلمة السر طويلة أوي';
    if (!_letter.hasMatch(p)) return 'كلمة السر لازم يكون فيها حروف';
    if (!_digit.hasMatch(p)) return 'كلمة السر لازم يكون فيها أرقام';
    if (!_symbol.hasMatch(p) && len < 12) return 'ضيف رمز (زي ! @ # _) أو خلّي كلمة السر 12 حرف أو أكتر';
    if (p.runes.toSet().length < 4) return 'كلمة السر فيها تكرار كتير';
    final lower = p.toLowerCase();
    if (_common.contains(lower)) return 'كلمة السر دي مشهورة وسهل تتخمن، اختار غيرها';
    if (_sequence.hasMatch(lower) && len < 12) return 'كلمة السر سهلة التخمين، اختار غيرها';
    final nick = nickname.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    if (nick.runes.length >= 3 && lower.replaceAll(RegExp(r'\s+'), '').contains(nick)) {
      return 'كلمة السر مينفعش يكون فيها اسمك المستعار';
    }
    return null;
  }

  /// من 0 لـ 4 — للمؤشر اللي تحت الخانة
  static int score(String p) {
    if (p.isEmpty) return 0;
    var s = 0;
    final len = p.runes.length;
    if (len >= 8) s++;
    if (len >= 12) s++;
    if (_letter.hasMatch(p) && _digit.hasMatch(p)) s++;
    if (_symbol.hasMatch(p)) s++;
    return problem(p) == null ? s.clamp(2, 4) : s.clamp(0, 1);
  }
}
