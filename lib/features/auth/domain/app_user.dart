/// Authenticated user summary used across the presentation and router layers.
class AppUser {
  const AppUser({
    required this.id,
    this.email,
  });

  final String id;
  final String? email;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppUser && other.id == id && other.email == email;
  }

  @override
  int get hashCode => Object.hash(id, email);
}
