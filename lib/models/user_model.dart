class UserModel {
  final int? id;
  final String name;
  final String email;
  final String phone;
  final String role;
  final String status;

  const UserModel({
    this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.role,
    this.status = 'active',
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
        'role': role,
        'status': status,
      };

  factory UserModel.fromMap(Map<String, dynamic> map) => UserModel(
        id: int.tryParse(map['id']?.toString() ?? ''),
        name: map['name']?.toString() ?? '',
        email: map['email']?.toString() ?? '',
        phone: map['phone']?.toString() ?? '',
        role: map['role']?.toString() ?? 'warga',
        status: map['status']?.toString() ?? 'active',
      );
}
