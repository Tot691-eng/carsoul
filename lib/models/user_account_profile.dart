/// Локальный профиль пользователя (как в соцсети: имя, @ник, био, сайт, фото).
class UserAccountProfile {
  final String displayName;
  final String username;
  final String bio;
  final String website;
  final String? avatarUrl;
  final String? avatarPhotoPath;

  const UserAccountProfile({
    this.displayName = '',
    this.username = '',
    this.bio = '',
    this.website = '',
    this.avatarUrl,
    this.avatarPhotoPath,
  });

  UserAccountProfile copyWith({
    String? displayName,
    String? username,
    String? bio,
    String? website,
    String? avatarUrl,
    String? avatarPhotoPath,
    bool clearAvatar = false,
  }) {
    return UserAccountProfile(
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      bio: bio ?? this.bio,
      website: website ?? this.website,
      avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
      avatarPhotoPath: clearAvatar ? null : (avatarPhotoPath ?? this.avatarPhotoPath),
    );
  }

  /// Подпись на карте / в шапке: имя, иначе @ник, иначе «Я».
  String mapLabel() {
    final name = displayName.trim();
    if (name.isNotEmpty) {
      return name.length <= 22 ? name : '${name.substring(0, 22)}…';
    }
    final u = username.trim().replaceFirst(RegExp(r'^@+'), '');
    if (u.isNotEmpty) {
      final at = '@$u';
      return at.length <= 22 ? at : '${at.substring(0, 22)}…';
    }
    return 'Я';
  }
}
