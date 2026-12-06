import '../../features/profiles/domain/profile.dart';

/// Explicit schema mapping keeps encrypted registry serialization versionable.
Map<String, Object?> encodeFinanceProfile(FinanceProfile profile) => {
      'id': profile.id,
      'name': profile.name,
      'createdAt': profile.createdAt.toUtc().toIso8601String(),
      'iconCodePoint': profile.iconCodePoint,
      'colorValue': profile.colorValue,
      'isArchived': profile.isArchived,
    };

FinanceProfile decodeFinanceProfile(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('Invalid profile registry entry.');
  }
  final id = value['id'];
  final name = value['name'];
  final createdAt = value['createdAt'];
  final icon = value['iconCodePoint'];
  final color = value['colorValue'];
  final archived = value['isArchived'];
  if (id is! String ||
      id.isEmpty ||
      name is! String ||
      name.trim().isEmpty ||
      createdAt is! String ||
      icon is! int ||
      color is! int ||
      archived is! bool) {
    throw const FormatException('Profile registry entry has invalid fields.');
  }
  final date = DateTime.tryParse(createdAt);
  if (date == null)
    throw const FormatException('Invalid profile creation date.');
  return FinanceProfile(
    id: id,
    name: name,
    createdAt: date.toUtc(),
    iconCodePoint: icon,
    colorValue: color,
    isArchived: archived,
  );
}
