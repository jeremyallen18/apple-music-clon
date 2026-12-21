/// La cuenta de Google con la que se inició sesión. [id] separa los datos
/// guardados de cada cuenta en el teléfono.
class YouTubeUser {
  const YouTubeUser({required this.id, required this.email, this.displayName, this.photoUrl});

  final String id;
  final String email;
  final String? displayName;
  final String? photoUrl;

  /// Nombre para el saludo: el primer nombre, o null si la cuenta no tiene.
  String? get firstName {
    final name = displayName?.trim();
    if (name == null || name.isEmpty) return null;
    return name.split(RegExp(r'\s+')).first;
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'email': email,
        if (displayName != null) 'name': displayName,
        if (photoUrl != null) 'photo': photoUrl,
      };

  factory YouTubeUser.fromJson(Map<String, dynamic> j) => YouTubeUser(
        id: j['id'] as String,
        email: j['email'] as String,
        displayName: j['name'] as String?,
        photoUrl: j['photo'] as String?,
      );
}
