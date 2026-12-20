class ServerProfile {
  final String id;
  final String name;
  final String localUrl;
  final String remoteUrl;

  const ServerProfile({
    required this.id,
    required this.name,
    required this.localUrl,
    required this.remoteUrl,
  });

  factory ServerProfile.fromJson(Map<String, dynamic> json) => ServerProfile(
        id: json['id'] as String,
        name: json['name'] as String,
        localUrl: json['localUrl'] as String,
        remoteUrl: json['remoteUrl'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'localUrl': localUrl,
        'remoteUrl': remoteUrl,
      };
}
