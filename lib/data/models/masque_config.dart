import 'dart:convert';

/// A user-added MASQUE (WARP) profile.
///
/// The Aether core keeps its MASQUE identity in `aether-masque.toml`
/// (the `PersistedIdentity` TOML written by the core: device_id,
/// access_token, cert_pem/key_pem, ipv4/ipv6, wg keys, client_id).
/// A profile can carry that identity text verbatim — pasted from
/// another Aether/Oblivion install — plus the connection knobs the app
/// already exposes: endpoint, SNI and h2/h3 transport. When the
/// profile is active and the user connects with Aether, the identity
/// is written where the core expects it and the knobs override the
/// tunnel settings for that session.
class MasqueProfile {
  const MasqueProfile({
    required this.name,
    this.endpoint = '',
    this.sni = '',
    this.transport = 'h3',
    this.identityToml = '',
  });

  final String name;

  /// Manual MASQUE endpoint (IP:port); empty means automatic scan.
  final String endpoint;

  /// MASQUE SNI; empty means the settings/default SNI.
  final String sni;

  /// `h3` (QUIC) or `h2` (HTTP/2).
  final String transport;

  /// Contents of an `aether-masque.toml` identity file, or empty to
  /// keep the identity the core already provisioned on this phone.
  final String identityToml;

  bool get hasIdentity => identityToml.trim().isNotEmpty;
  bool get usesHttp2 => transport == 'h2';

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'endpoint': endpoint,
    'sni': sni,
    'transport': transport,
    'identityToml': identityToml,
  };

  static MasqueProfile? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, Object?>();
    String str(String key) => (map[key] ?? '').toString();
    final name = str('name').trim();
    if (name.isEmpty) return null;
    return MasqueProfile(
      name: name,
      endpoint: str('endpoint').trim(),
      sni: str('sni').trim(),
      transport: str('transport') == 'h2' ? 'h2' : 'h3',
      identityToml: str('identityToml'),
    );
  }

  static String encodeList(List<MasqueProfile> profiles) =>
      jsonEncode(<Map<String, Object?>>[for (final p in profiles) p.toJson()]);

  static List<MasqueProfile> decodeList(String text) {
    if (text.trim().isEmpty) return const <MasqueProfile>[];
    try {
      final decoded = jsonDecode(text);
      if (decoded is! List) return const <MasqueProfile>[];
      return <MasqueProfile>[
        for (final entry in decoded) ?MasqueProfile.fromJson(entry),
      ];
    } on FormatException {
      return const <MasqueProfile>[];
    }
  }
}

/// Fields the core's `PersistedIdentity` requires; cert_pem/key_pem are
/// optional because the core enrolls a MASQUE certificate itself when
/// they are missing.
const List<String> masqueIdentityRequiredFields = <String>[
  'device_id',
  'access_token',
  'ipv4',
  'ipv6',
  'wg_private_key',
  'wg_peer_public_key',
];

/// Parses the flat `key = "value"` pairs of an identity TOML. Handles
/// the triple-quoted multi-line strings the core writes for PEM blocks.
/// Returns null when the text is not recognisable TOML at all.
Map<String, String>? parseMasqueIdentityToml(String text) {
  final fields = <String, String>{};
  final pattern = RegExp(
    r'''^([A-Za-z0-9_]+)\s*=\s*(?:"""(.*?)"""|"([^"]*)"|(\S+))\s*$''',
    multiLine: true,
    dotAll: true,
  );
  for (final match in pattern.allMatches(text)) {
    final key = match.group(1)!;
    final value = match.group(2) ?? match.group(3) ?? match.group(4) ?? '';
    fields[key] = value.trim();
  }
  return fields.isEmpty ? null : fields;
}

/// Validates pasted identity TOML the same way the core will: required
/// fields present and the WireGuard keys base64 for 32 bytes. Returns a
/// short problem code, or null when the identity looks usable. Empty
/// text is valid (it means "keep the phone's own identity").
String? masqueIdentityProblem(String text) {
  if (text.trim().isEmpty) return null;
  final fields = parseMasqueIdentityToml(text);
  if (fields == null) return 'not_toml';
  for (final field in masqueIdentityRequiredFields) {
    if ((fields[field] ?? '').isEmpty) return 'missing:$field';
  }
  for (final field in const <String>['wg_private_key', 'wg_peer_public_key']) {
    try {
      if (base64.decode(fields[field]!).length != 32) return 'bad_key:$field';
    } on FormatException {
      return 'bad_key:$field';
    }
  }
  return null;
}
