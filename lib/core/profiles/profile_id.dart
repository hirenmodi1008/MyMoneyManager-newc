import 'dart:math';

/// Opaque, random profile identifier. Never use a profile name in file paths.
class ProfileId {
  const ProfileId(this.value);
  final String value;

  static ProfileId generate() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    // UUID-v4 bit layout, encoded without an external dependency.
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return ProfileId('${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}');
  }

  @override
  String toString() => value;

  @override
  bool operator ==(Object other) => other is ProfileId && other.value == value;

  @override
  int get hashCode => value.hashCode;
}
