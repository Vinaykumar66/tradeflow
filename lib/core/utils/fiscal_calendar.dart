enum NumberingReset {
  fiscalYear('fiscal_year'),
  calendarYear('calendar_year'),
  monthly('monthly'),
  never('never');

  final String key;
  const NumberingReset(this.key);
  static NumberingReset fromKey(String? k) => values
      .firstWhere((v) => v.key == k, orElse: () => NumberingReset.fiscalYear);
}

class FiscalCalendar {
  final int startMonth; // 1..12, from businesses.fiscal_year_start_month
  const FiscalCalendar(this.startMonth)
      : assert(startMonth >= 1 && startMonth <= 12);
  static const calendarYear = FiscalCalendar(1);

  // Suggestions only. The business can change it. Verify per country.
  static int suggestedStartMonth(String? c) =>
      switch (c) { 'IN' || 'GB' => 4, 'AU' => 7, _ => 1 };

  int startYearOf(DateTime d) => d.month >= startMonth ? d.year : d.year - 1;
  DateTime startOf(DateTime d) => DateTime(startYearOf(d), startMonth, 1);
  DateTime endOf(DateTime d) =>
      DateTime(startYearOf(d) + 1, startMonth, 0); // last day

  String label(DateTime d, {bool long = false}) {
    // 26-27 or 2026-27 (26 / 2026 for a calendar year)
    final s = startYearOf(d);
    String two(int y) => (y % 100).toString().padLeft(2, '0');
    if (startMonth == 1) return long ? '$s' : two(s);
    return long ? '$s-${two(s + 1)}' : '${two(s)}-${two(s + 1)}';
  }

  String periodKey(NumberingReset p, DateTime d) => switch (p) {
        NumberingReset.fiscalYear => 'FY:${label(d, long: true)}',
        NumberingReset.calendarYear => 'CY:${d.year}',
        NumberingReset.monthly =>
          'M:${d.year}-${d.month.toString().padLeft(2, '0')}',
        NumberingReset.never => 'ALL',
      };
}

int roundOffFor(int totalPaise, int stepPaise) => stepPaise <= 0
    ? 0
    : (totalPaise / stepPaise).round() * stepPaise - totalPaise;
