/// Generates a stable positive 31-bit integer notification ID from a string
/// key (such as a deterministic DoseRecord ID) using FNV-1a 32-bit hashing.
int stableNotificationId(String key) {
  const int fnvOffsetBasis = 0x811c9dc5;
  const int fnvPrime = 0x01000193;

  var hash = fnvOffsetBasis;
  for (var i = 0; i < key.length; i++) {
    hash ^= key.codeUnitAt(i);
    hash = (hash * fnvPrime) & 0xffffffff;
  }
  // Keep strictly positive within signed 32-bit int range for Android.
  final positive = hash & 0x7fffffff;
  return positive == 0 ? 1 : positive;
}
