/// A storage amount in words, in decimal units: "0 B", "350 KB", "2.4 GB".
/// One decimal under 10 of a unit, none above, so "9.9 MB" and "12 MB".
String formatStorageSize(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes < 0 ? 0.0 : bytes.toDouble();
  var unit = 0;
  while (value >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  if (unit == 0) return '${value.toInt()} B';
  // 999.6 KB rounds to 1000, which reads better as 1.0 MB.
  if (value.round() >= 1000 && unit < units.length - 1) {
    value /= 1000;
    unit++;
  }
  final text = value < 10 ? value.toStringAsFixed(1) : value.round().toString();
  return '$text ${units[unit]}';
}
