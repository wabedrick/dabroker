/// Someone the signed-in person has blocked.
class BlockedPerson {
  const BlockedPerson({required this.userId, required this.name, this.avatar});

  factory BlockedPerson.fromJson(Map<String, dynamic> json) => BlockedPerson(
    userId: (json['user_id'] as num).toInt(),
    name: json['name'] as String? ?? 'Unknown',
    avatar: json['avatar'] as String?,
  );

  final int userId;
  final String name;
  final String? avatar;
}
