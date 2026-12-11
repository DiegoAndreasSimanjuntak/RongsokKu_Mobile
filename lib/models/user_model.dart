class UserModel {
  final int? id;
  final String name;
  final String email;
  final String phone;
  final String role;
  final String status;
  final String avatarImage;
  final String sessionToken;

  const UserModel({
    this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    this.status = 'active',
    this.avatarImage = '',
    this.sessionToken = '',
  });

  UserModel copyWith({
    int? id,
    String? name,
    String? email,
    String? phone,
    String? role,
    String? status,
    String? avatarImage,
    String? sessionToken,
  }) => UserModel(
    id: id ?? this.id,
    name: name ?? this.name,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    role: role ?? this.role,
    status: status ?? this.status,
    avatarImage: avatarImage ?? this.avatarImage,
    sessionToken: sessionToken ?? this.sessionToken,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'email': email,
    'phone': phone,
    'role': role,
    'status': status,
    'avatar_image': avatarImage,
  };

  factory UserModel.fromMap(Map<String, dynamic> map) => UserModel(
    id: int.tryParse(map['id']?.toString() ?? ''),
    name: map['name']?.toString() ?? '',
    email: map['email']?.toString() ?? '',
    phone: map['phone']?.toString() ?? '',
    role: map['role']?.toString() ?? 'warga',
    status: map['status']?.toString() ?? 'active',
    avatarImage: map['avatar_image']?.toString() ?? '',
    sessionToken: map['session_token']?.toString() ?? '',
  );
}
