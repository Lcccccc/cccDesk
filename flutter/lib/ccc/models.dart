class CccUser {
  CccUser({required this.id, required this.phone, required this.nickname});

  final String id;
  final String phone;
  final String nickname;

  factory CccUser.fromJson(Map<String, dynamic> json) => CccUser(
        id: json['id']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        nickname: json['nickname']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'nickname': nickname,
      };
}

class CccDevice {
  CccDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.online,
    required this.lastSeenAt,
  });

  final String id;
  final String name;
  final String platform;
  final bool online;
  final int lastSeenAt;

  factory CccDevice.fromJson(Map<String, dynamic> json) => CccDevice(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '设备',
        platform: json['platform']?.toString() ?? '',
        online: json['online'] == true,
        lastSeenAt: (json['lastSeenAt'] as num?)?.toInt() ?? 0,
      );
}

String maskPhone(String phone) {
  if (phone.length >= 7) {
    return '${phone.substring(0, 3)}****${phone.substring(phone.length - 4)}';
  }
  return phone;
}

String formatDeviceId(String id) {
  final clean = id.replaceAll(RegExp(r'\s+'), '');
  if (clean.length == 9) {
    return '${clean.substring(0, 3)} ${clean.substring(3, 6)} ${clean.substring(6)}';
  }
  return clean;
}

String cccPlatformLabel(String platform) {
  final p = platform.toLowerCase();
  if (p.contains('win')) return 'Windows';
  if (p.contains('mac') || p.contains('darwin')) return 'macOS';
  if (p.contains('android')) return 'Android';
  if (p.contains('ios')) return 'iOS';
  if (p.contains('linux')) return 'Linux';
  return platform.isEmpty ? '—' : platform;
}
