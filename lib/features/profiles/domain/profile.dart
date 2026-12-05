/// A profile is a hard data boundary. Its id is immutable and never derived
/// from its display name, so renaming a profile cannot move or merge data.
class FinanceProfile {
  const FinanceProfile({
    required this.id,
    required this.name,
    required this.createdAt,
    this.iconCodePoint = 0xe491,
    this.colorValue = 0xff6750a4,
    this.isArchived = false,
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final int iconCodePoint;
  final int colorValue;
  final bool isArchived;

  FinanceProfile copyWith({
    String? name,
    int? iconCodePoint,
    int? colorValue,
    bool? isArchived,
  }) =>
      FinanceProfile(
        id: id,
        name: name ?? this.name,
        createdAt: createdAt,
        iconCodePoint: iconCodePoint ?? this.iconCodePoint,
        colorValue: colorValue ?? this.colorValue,
        isArchived: isArchived ?? this.isArchived,
      );
}
