class User {
  const User({required this.id, required this.name, required this.email});

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as String,
    name: json['name'] as String,
    email: json['email'] as String,
  );

  final String id;
  final String name;
  final String email;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'email': email};
}

/// Result of POST /auth/login.
class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.expiresAt,
    required this.user,
  });

  /// [now] is injectable so tests do not depend on the wall clock.
  factory AuthSession.fromLoginJson(
    Map<String, dynamic> json, {
    DateTime? now,
  }) {
    final expiresIn = (json['expires_in'] as num).toInt();
    return AuthSession(
      accessToken: json['access_token'] as String,
      expiresAt: (now ?? DateTime.now()).add(Duration(seconds: expiresIn)),
      user: User.fromJson(json['user'] as Map<String, dynamic>),
    );
  }

  final String accessToken;
  final DateTime expiresAt;
  final User user;

  bool isExpired([DateTime? now]) =>
      !(now ?? DateTime.now()).isBefore(expiresAt);
}
