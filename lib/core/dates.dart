String _two(int n) => n.toString().padLeft(2, '0');

/// 'YYYY-MM-DD' from local date parts (matches the server and the old web app).
String toDateStr(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// Monday = 0 … Sunday = 6 (the tracker's convention, not Dart's).
int dateToDow(DateTime d) => (d.weekday + 6) % 7;

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime weekStartOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - dateToDow(d));

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

const dayLabels = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
const dayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];
const monthLabels = [
  'JAN',
  'FEB',
  'MAR',
  'APR',
  'MAY',
  'JUN',
  'JUL',
  'AUG',
  'SEP',
  'OCT',
  'NOV',
  'DEC',
];
