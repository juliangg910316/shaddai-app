class UserModel {
  final String uid;
  final String email;
  final String displayName;
  final String? photoUrl;
  final String? phoneNumber;
  final String role; // 'cliente' or 'admin'
  final bool isBlocked;

  /// Obsoleto (spec 011, plan D-13): los dispositivos de la admin van en
  /// `users/{uid}/pushDevices`. Se sigue leyendo de las fichas antiguas, pero
  /// ya no se escribe.
  final String? fcmToken;

  /// Si se le pide seña al reservar (spec 014, RF-30 a RF-32). Sin el campo,
  /// `true`: las fichas existentes no se migran. Solo lo cambia la admin
  /// (`UserRepository.setDepositRequired`); [toMap] no lo escribe.
  final bool depositRequired;

  UserModel({
    required this.uid,
    required this.email,
    required this.displayName,
    this.photoUrl,
    this.phoneNumber,
    this.role = 'cliente',
    this.isBlocked = false,
    this.fcmToken,
    this.depositRequired = true,
  });

  factory UserModel.fromMap(Map<String, dynamic> data, String uid) {
    return UserModel(
      uid: uid,
      email: data['email'] ?? '',
      displayName: data['displayName'] ?? '',
      photoUrl: data['photoUrl'],
      phoneNumber: data['phoneNumber'],
      role: data['role'] ?? 'cliente',
      isBlocked: data['isBlocked'] ?? false,
      fcmToken: data['fcmToken'],
      depositRequired: data['depositRequired'] != false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'displayName': displayName,
      'photoUrl': photoUrl,
      'phoneNumber': phoneNumber,
      'role': role,
      'isBlocked': isBlocked,
    };
  }

  UserModel copyWith({
    String? uid,
    String? email,
    String? displayName,
    String? photoUrl,
    String? phoneNumber,
    String? role,
    bool? isBlocked,
    String? fcmToken,
    bool? depositRequired,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      photoUrl: photoUrl ?? this.photoUrl,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      role: role ?? this.role,
      isBlocked: isBlocked ?? this.isBlocked,
      fcmToken: fcmToken ?? this.fcmToken,
      depositRequired: depositRequired ?? this.depositRequired,
    );
  }
}
