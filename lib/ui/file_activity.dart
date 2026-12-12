/// What was last done to a file or folder.
enum FileActivityKind {
  created('Created'),
  uploaded('Uploaded'),
  edited('Edited'),
  shared('Shared'),
  renamed('Renamed'),
  moved('Moved'),
  downloaded('Downloaded');

  const FileActivityKind(this.label);

  final String label;
}

/// The last action done to a file or folder, and when.
class FileActivity {
  const FileActivity(this.kind, this.at);

  final FileActivityKind kind;
  final DateTime at;

  /// When it happened as shown on a row, short: see [formatActivityTime].
  String time(DateTime now) => formatActivityTime(at, now);

  /// When it happened with the clock time, for a details view and for screen
  /// readers: see [formatActivityDateTime].
  String detailedTime(DateTime now) => formatActivityDateTime(at, now);
}

/// Someone who has some kind of access to a file or folder.
class Collaborator {
  const Collaborator(this.name);

  final String name;

  /// The owner, the person looking at the screen. The signed-in user is always
  /// the owner of what they see for now.
  static const owner = Collaborator('You');

  /// Everyone who can see something, as a group: the owner first, then the
  /// [others] in order.
  static List<Collaborator> group(List<Collaborator> others) => [
    owner,
    ...others,
  ];

  /// Who has access, in words: "You", or "You and 2 others".
  static String summary(List<Collaborator> others) => switch (others.length) {
    0 => 'You',
    1 => 'You and 1 other',
    final count => 'You and $count others',
  };

  /// Up to two capital letters: the first letters of the first two words.
  String get initials {
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return words.take(2).map((w) => w[0].toUpperCase()).join();
  }
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String _clock(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:'
    '${at.minute.toString().padLeft(2, '0')}';

int _daysBetween(DateTime at, DateTime now) => DateTime(
  now.year,
  now.month,
  now.day,
).difference(DateTime(at.year, at.month, at.day)).inDays;

/// When an action happened, short, for a row: "Today", "Yesterday", "3 days
/// ago" within the last week, then the date ("Mar 3"), with the year when it is
/// not this one ("Mar 3, 2025"). The clock time is left for [formatActivityDateTime].
String formatActivityTime(DateTime at, DateTime now) {
  final days = _daysBetween(at, now);

  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 7) return '$days days ago';

  final date = '${_months[at.month - 1]} ${at.day}';
  return at.year == now.year ? date : '$date, ${at.year}';
}

/// The time of an action with the clock, relative to [now]: "Today, 14:30",
/// "Yesterday, 09:12", a weekday and time within the last week ("Mon, 18:05"),
/// then the date ("Mar 3, 14:30"), with the year when it is not this one.
String formatActivityDateTime(DateTime at, DateTime now) {
  final days = _daysBetween(at, now);

  if (days <= 0) return 'Today, ${_clock(at)}';
  if (days == 1) return 'Yesterday, ${_clock(at)}';
  if (days < 7) return '${_weekdays[at.weekday - 1]}, ${_clock(at)}';

  final date = '${_months[at.month - 1]} ${at.day}';
  return at.year == now.year ? '$date, ${_clock(at)}' : '$date, ${at.year}';
}

/// "1.2 MB | Edited": the size (or a folder's file count) and the last action,
/// the line under a name in a list row and a grid card. Null when there is
/// neither.
String? fileSubtitle(String? details, FileActivity? activity) {
  final parts = [
    if (details != null && details.isNotEmpty) details,
    ?activity?.kind.label,
  ];
  return parts.isEmpty ? null : parts.join(' | ');
}
