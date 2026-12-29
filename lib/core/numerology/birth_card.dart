/// 生日牌與年度牌（Mary K. Greer 的算法，0.9.0）。
///
/// - 生日牌：出生的月＋日＋年（整數相加，如 3＋21＋1985＝2009），各位數相加直到 ≤22。
///   結果 10–21 時再化簡一次成對（如 13 → 4：死神／皇帝；19 → 10 → 1 三張成組）；22 視為愚者（0）並與 4 成對。
///   1–9 只有一張。
/// - 年度牌：出生的月＋日＋[year]，同樣規則；元旦切換。
/// 結果是大阿爾克那牌序（0–21，8 力量、11 正義），第一張是主牌。只在本機計算。
class BirthCards {
  BirthCards._();

  static int _digits(int n) {
    var s = 0;
    for (var x = n.abs(); x > 0; x ~/= 10) {
      s += x % 10;
    }
    return s;
  }

  /// 由總和算出牌組（主牌在前）。
  static List<int> fromSum(int sum) {
    var n = sum;
    while (n > 22) {
      n = _digits(n);
    }
    if (n == 22) return const [0, 4];
    final out = <int>[n];
    while (n > 9) {
      n = _digits(n);
      out.add(n);
    }
    return out;
  }

  static List<int> birth(DateTime birthday) => fromSum(birthday.month + birthday.day + birthday.year);

  static List<int> year(DateTime birthday, int year) => fromSum(birthday.month + birthday.day + year);
}
