import 'dart:math' as math;

/// 新月或滿月。
enum MoonPhase { newMoon, fullMoon }

/// 一次新月或滿月（[at] 為 UTC 時間點）。
class MoonEvent {
  const MoonEvent(this.phase, this.at);

  final MoonPhase phase;
  final DateTime at;

  /// 在使用者手機時區的日期（只取年月日）。
  DateTime get localDay {
    final l = at.toLocal();
    return DateTime(l.year, l.month, l.day);
  }

  @override
  String toString() => '$phase ${at.toIso8601String()}';
}

/// 新月、滿月時刻（Jean Meeus《Astronomical Algorithms》第 49 章，主要修正項；誤差約數分鐘）。
/// 只在本機計算，不連網。
class MoonPhases {
  MoonPhases._();

  static double _rad(double d) => d * math.pi / 180;

  /// 第 [k] 次月相（k 為整數＝新月，k＋0.5＝滿月；k＝0 為 2000-01-06 附近的新月）。
  static DateTime _phase(double k) {
    final full = (k - k.floorToDouble()) > 0.25;
    final t = k / 1236.85;
    final t2 = t * t, t3 = t2 * t, t4 = t3 * t;
    var jde = 2451550.09766 + 29.530588861 * k + 0.00015437 * t2 - 0.000000150 * t3 + 0.00000000073 * t4;
    final e = 1 - 0.002516 * t - 0.0000074 * t2;
    final m = _rad(2.5534 + 29.10535670 * k - 0.0000014 * t2 - 0.00000011 * t3);
    final mp = _rad(201.5643 + 385.81693528 * k + 0.0107582 * t2 + 0.00001238 * t3 - 0.000000058 * t4);
    final f = _rad(160.7108 + 390.67050284 * k - 0.0016118 * t2 - 0.00000227 * t3 + 0.000000011 * t4);
    final om = _rad(124.7746 - 1.56375588 * k + 0.0020672 * t2 + 0.00000215 * t3);
    double s(double x) => math.sin(x);
    if (!full) {
      jde += -0.40720 * s(mp) +
          0.17241 * e * s(m) +
          0.01608 * s(2 * mp) +
          0.01039 * s(2 * f) +
          0.00739 * e * s(mp - m) -
          0.00514 * e * s(mp + m) +
          0.00208 * e * e * s(2 * m) -
          0.00111 * s(mp - 2 * f) -
          0.00057 * s(mp + 2 * f) +
          0.00056 * e * s(2 * mp + m) -
          0.00042 * s(3 * mp) +
          0.00042 * e * s(m + 2 * f) +
          0.00038 * e * s(m - 2 * f) -
          0.00024 * e * s(2 * mp - m) -
          0.00017 * s(om);
    } else {
      jde += -0.40614 * s(mp) +
          0.17302 * e * s(m) +
          0.01614 * s(2 * mp) +
          0.01043 * s(2 * f) +
          0.00734 * e * s(mp - m) -
          0.00515 * e * s(mp + m) +
          0.00209 * e * e * s(2 * m) -
          0.00111 * s(mp - 2 * f) -
          0.00057 * s(mp + 2 * f) +
          0.00056 * e * s(2 * mp + m) -
          0.00042 * s(3 * mp) +
          0.00042 * e * s(m + 2 * f) +
          0.00038 * e * s(m - 2 * f) -
          0.00024 * e * s(2 * mp - m) -
          0.00017 * s(om);
    }
    // JDE（力學時）→ UTC：近年 ΔT 約 69 秒
    final ms = ((jde - 2440587.5) * 86400000).round() - 69000;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  /// [from] 之後（含）依時間排序的 [count] 次新月與滿月。
  static List<MoonEvent> upcoming(DateTime from, {int count = 6}) {
    final u = from.toUtc();
    final years = u.year + (u.month - 1) / 12 + (u.day - 1) / 365.25;
    var k = ((years - 2000) * 12.3685).floorToDouble() - 1;
    final out = <MoonEvent>[];
    while (out.length < count) {
      for (final half in [0.0, 0.5]) {
        final at = _phase(k + half);
        if (!at.isBefore(u) && out.length < count) {
          out.add(MoonEvent(half == 0 ? MoonPhase.newMoon : MoonPhase.fullMoon, at));
        }
      }
      k += 1;
    }
    return out;
  }

  /// [day]（本機日期）前後 [window] 天內的新月或滿月；沒有時為 null。用於首頁橫幅。
  static MoonEvent? near(DateTime day, {int window = 1}) {
    final d = DateTime(day.year, day.month, day.day);
    for (final e in upcoming(d.subtract(Duration(days: window + 2)), count: 4)) {
      final diff = e.localDay.difference(d).inDays;
      if (diff.abs() <= window) return e;
    }
    return null;
  }
}
