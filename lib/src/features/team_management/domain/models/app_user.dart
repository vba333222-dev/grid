import 'package:flutter/foundation.dart';

enum AppRole {
  admin,
  manager,
  fieldWorker,
}

@immutable
class AppUser {
  final String id;
  final String email;
  final String fullName;
  final AppRole role;
  final String? avatarUrl;

  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.avatarUrl,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['fullName'] as String,
      role: AppRole.values.firstWhere(
        (e) => e.toString().split('.').last.toLowerCase() == (json['role'] as String).toLowerCase(),
        orElse: () => AppRole.fieldWorker,
      ),
      avatarUrl: json['avatarUrl'] as String?,
    );
  }
}
