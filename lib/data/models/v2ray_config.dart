import 'dart:convert';

/// A user-imported V2Ray-family share link (vmess / vless / trojan).
///
/// Pure Dart on purpose: parsing and sing-box outbound generation must stay
/// testable without Flutter, and the same model feeds the Android core
/// launcher later. Nothing here opens a socket.
enum V2rayProtocol { vmess, vless, trojan }

/// uTLS fingerprints the user can force on V2Ray configs. Empty selection
/// in the UI means "keep whatever the config link itself carries".
const utlsFingerprintOptions = <String>[
  'chrome',
  'firefox',
  'safari',
  'edge',
  'ios',
  'android',
  'random',
];

class V2rayConfig {
  const V2rayConfig({
    required this.protocol,
    required this.name,
    required this.server,
    required this.port,
    required this.credential,
    required this.rawLink,
    this.alterId = 0,
    this.encryption = '',
    this.flow = '',
    this.security = 'none',
    this.sni = '',
    this.fingerprint = '',
    this.publicKey = '',
    this.shortId = '',
    this.spiderX = '',
    this.network = 'tcp',
    this.path = '',
    this.host = '',
    this.serviceName = '',
    this.allowInsecure = false,
    this.alpn = const <String>[],
  });

  final V2rayProtocol protocol;
  final String name;
  final String server;
  final int port;

  /// UUID for vmess/vless, password for trojan.
  final String credential;
  final String rawLink;
  final int alterId;

  /// vmess cipher (`scy`) or vless `encryption` (usually `none`).
  final String encryption;

  /// vless flow, e.g. `xtls-rprx-vision`.
  final String flow;

  /// `none`, `tls` or `reality`.
  final String security;
  final String sni;
  final String fingerprint;

  /// REALITY public key / short id / spiderX.
  final String publicKey;
  final String shortId;
  final String spiderX;

  /// Transport: tcp, ws, grpc, httpupgrade, xhttp, http.
  final String network;
  final String path;
  final String host;
  final String serviceName;
  final bool allowInsecure;
  final List<String> alpn;

  bool get tlsEnabled => security == 'tls' || security == 'reality';

  /// The SNI actually sent: explicit override (SNI spoofing) wins, then the
  /// link's own SNI, then the host header, then the server itself.
  String effectiveSni({String? sniOverride}) {
    if (sniOverride != null && sniOverride.isNotEmpty) return sniOverride;
    if (sni.isNotEmpty) return sni;
    if (host.isNotEmpty) return host;
    return server;
  }

  /// Fingerprints sing-box accepts for `tls.utls.fingerprint`.
  static const singBoxFingerprints = <String>{
    'chrome',
    'firefox',
    'edge',
    'safari',
    '360',
    'qq',
    'ios',
    'android',
    'random',
    'randomized',
  };

  /// Normalizes an Xray-style fingerprint (`hellochrome_120`,
  /// `hellofirefox_120`, `helloios_17`, `unsafe`, ...) to a value
  /// sing-box accepts. Unknown values become empty (no uTLS block)
  /// instead of making the core exit with "unknown uTLS fingerprint".
  static String normalizeFingerprint(String value) {
    var v = value.trim().toLowerCase();
    if (v.isEmpty) return '';
    if (v.startsWith('hello')) v = v.substring(5);
    v = v.replaceAll(RegExp(r'[_\-.].*$'), '');
    if (v == 'unsafe' || v == 'none') return '';
    return singBoxFingerprints.contains(v) ? v : '';
  }

  /// The uTLS fingerprint actually sent: explicit user override wins,
  /// then the link's own `fp` parameter. Empty means no uTLS block.
  String effectiveFingerprint({String? fingerprintOverride}) {
    final chosen = fingerprintOverride?.trim() ?? '';
    return normalizeFingerprint(chosen.isNotEmpty ? chosen : fingerprint);
  }

  V2rayConfig withSni(String newSni) => V2rayConfig(
    protocol: protocol,
    name: name,
    server: server,
    port: port,
    credential: credential,
    rawLink: rawLink,
    alterId: alterId,
    encryption: encryption,
    flow: flow,
    security: security == 'none' ? 'tls' : security,
    sni: newSni,
    fingerprint: fingerprint,
    publicKey: publicKey,
    shortId: shortId,
    spiderX: spiderX,
    network: network,
    path: path,
    host: host,
    serviceName: serviceName,
    allowInsecure: allowInsecure,
    alpn: alpn,
  );

  /// sing-box outbound object for this config. [sniOverride] is the
  /// SNI-spoofing hook: it replaces only the TLS server_name, never the
  /// dialed server address.
  Map<String, Object?> toSingBoxOutbound({
    String tag = 'proxy',
    String? sniOverride,
    String? fingerprintOverride,
  }) {
    final outbound = <String, Object?>{
      'type': protocol.name,
      'tag': tag,
      'server': server,
      'server_port': port,
    };
    switch (protocol) {
      case V2rayProtocol.vmess:
        outbound['uuid'] = credential;
        outbound['security'] = encryption.isEmpty ? 'auto' : encryption;
        outbound['alter_id'] = alterId;
      case V2rayProtocol.vless:
        outbound['uuid'] = credential;
        if (flow.isNotEmpty) outbound['flow'] = flow;
      case V2rayProtocol.trojan:
        outbound['password'] = credential;
    }
    if (tlsEnabled || (sniOverride != null && sniOverride.isNotEmpty)) {
      final tls = <String, Object?>{
        'enabled': true,
        'server_name': effectiveSni(sniOverride: sniOverride),
        if (allowInsecure) 'insecure': true,
        if (alpn.isNotEmpty) 'alpn': alpn,
        if (effectiveFingerprint(
          fingerprintOverride: fingerprintOverride,
        ).isNotEmpty)
          'utls': <String, Object?>{
            'enabled': true,
            'fingerprint': effectiveFingerprint(
              fingerprintOverride: fingerprintOverride,
            ),
          },
      };
      if (security == 'reality') {
        tls['reality'] = <String, Object?>{
          'enabled': true,
          'public_key': publicKey,
          'short_id': shortId,
        };
      }
      outbound['tls'] = tls;
    }
    final transport = _transport();
    if (transport != null) outbound['transport'] = transport;
    return outbound;
  }

  /// Full sing-box configuration that runs this config behind the same
  /// local SOCKS/HTTP ports the Aether core uses, so the existing
  /// hev-socks5-tunnel tun routing works unchanged: tun -> SOCKS
  /// [socksPort] -> sing-box -> this config's server.
  ///
  /// DNS: the proxy server's own domain is resolved with the local
  /// resolver ([domain_resolver] on the outbound); everything else goes
  /// to a DNS-over-HTTPS server reached through the proxy, so lookups do
  /// not leak to the local network. [dnsServer] must be an IP literal.
  Map<String, Object?> toSingBoxConfig({
    required int socksPort,
    int? httpPort,
    String? sniOverride,
    String? fingerprintOverride,
    String dnsServer = '1.1.1.1',
  }) {
    final outbound = toSingBoxOutbound(
      sniOverride: sniOverride,
      fingerprintOverride: fingerprintOverride,
    );
    outbound['domain_resolver'] = 'local';
    return <String, Object?>{
      'log': <String, Object?>{'level': 'warn', 'timestamp': false},
      'dns': <String, Object?>{
        'servers': <Map<String, Object?>>[
          <String, Object?>{'type': 'local', 'tag': 'local'},
          <String, Object?>{
            'type': 'https',
            'tag': 'remote',
            'server': dnsServer,
            'detour': 'proxy',
          },
        ],
        'final': 'remote',
        'strategy': 'prefer_ipv4',
      },
      'inbounds': <Map<String, Object?>>[
        <String, Object?>{
          'type': 'socks',
          'tag': 'socks-in',
          'listen': '127.0.0.1',
          'listen_port': socksPort,
        },
        if (httpPort != null)
          <String, Object?>{
            'type': 'http',
            'tag': 'http-in',
            'listen': '127.0.0.1',
            'listen_port': httpPort,
          },
      ],
      'outbounds': <Map<String, Object?>>[
        outbound,
        <String, Object?>{'type': 'direct', 'tag': 'direct'},
      ],
      'route': <String, Object?>{
        'final': 'proxy',
        'default_domain_resolver': 'local',
      },
    };
  }

  /// [toSingBoxConfig] encoded as the JSON file the core is started with.
  String singBoxConfigJson({
    required int socksPort,
    int? httpPort,
    String? sniOverride,
    String? fingerprintOverride,
    String dnsServer = '1.1.1.1',
  }) => jsonEncode(
    toSingBoxConfig(
      socksPort: socksPort,
      httpPort: httpPort,
      sniOverride: sniOverride,
      fingerprintOverride: fingerprintOverride,
      dnsServer: dnsServer,
    ),
  );

  Map<String, Object?>? _transport() {
    switch (network) {
      case 'ws':
        return <String, Object?>{
          'type': 'ws',
          if (path.isNotEmpty) 'path': path,
          if (host.isNotEmpty) 'headers': <String, Object?>{'Host': host},
        };
      case 'grpc':
        return <String, Object?>{
          'type': 'grpc',
          'service_name': serviceName.isNotEmpty ? serviceName : path,
        };
      case 'httpupgrade':
        return <String, Object?>{
          'type': 'httpupgrade',
          if (host.isNotEmpty) 'host': host,
          if (path.isNotEmpty) 'path': path,
        };
      case 'http':
      case 'h2':
        return <String, Object?>{
          'type': 'http',
          if (host.isNotEmpty) 'host': <String>[host],
          if (path.isNotEmpty) 'path': path,
        };
      default:
        return null;
    }
  }

  static V2rayConfig parse(String link) {
    final trimmed = link.trim();
    if (trimmed.startsWith('vmess://')) return _parseVmess(trimmed);
    if (trimmed.startsWith('vless://')) {
      return _parseUri(trimmed, V2rayProtocol.vless);
    }
    if (trimmed.startsWith('trojan://')) {
      return _parseUri(trimmed, V2rayProtocol.trojan);
    }
    throw FormatException('Unsupported share link scheme', link);
  }

  static V2rayConfig? tryParse(String link) {
    try {
      return parse(link);
    } on FormatException {
      return null;
    }
  }

  /// Parses a pasted blob: one link per line, or a base64 subscription body.
  /// Unparseable lines are skipped, never fatal.
  static List<V2rayConfig> parseMany(String text) {
    var body = text.trim();
    if (!body.contains('://')) {
      final decoded = _tryBase64Decode(body);
      if (decoded != null) body = decoded;
    }
    final configs = <V2rayConfig>[];
    for (final line in body.split(RegExp(r'[\r\n]+'))) {
      final config = tryParse(line);
      if (config != null) configs.add(config);
    }
    return configs;
  }

  static String? _tryBase64Decode(String text) {
    try {
      final normalized = text.replaceAll(RegExp(r'\s'), '');
      final padded = normalized.padRight(
        normalized.length + (4 - normalized.length % 4) % 4,
        '=',
      );
      return utf8.decode(base64.decode(padded));
    } on FormatException {
      return null;
    }
  }

  static V2rayConfig _parseVmess(String link) {
    final payload = link.substring('vmess://'.length).trim();
    final decoded = _tryBase64Decode(payload);
    if (decoded == null) {
      throw FormatException('vmess payload is not base64', link);
    }
    final Object? json;
    try {
      json = jsonDecode(decoded);
    } on FormatException {
      throw FormatException('vmess payload is not JSON', link);
    }
    if (json is! Map) throw FormatException('vmess payload is not an object');
    final map = json.cast<String, Object?>();
    String str(String key) => (map[key] ?? '').toString().trim();
    final server = str('add');
    final port = int.tryParse(str('port')) ?? 0;
    final uuid = str('id');
    if (server.isEmpty || port <= 0 || uuid.isEmpty) {
      throw FormatException('vmess link misses server/port/id', link);
    }
    final tls = str('tls').toLowerCase();
    return V2rayConfig(
      protocol: V2rayProtocol.vmess,
      name: str('ps').isEmpty ? server : str('ps'),
      server: server,
      port: port,
      credential: uuid,
      rawLink: link,
      alterId: int.tryParse(str('aid')) ?? 0,
      encryption: str('scy'),
      security: tls == 'tls' ? 'tls' : 'none',
      sni: str('sni'),
      fingerprint: str('fp'),
      network: str('net').isEmpty ? 'tcp' : str('net').toLowerCase(),
      path: str('path'),
      host: str('host'),
      serviceName: str('path'),
      alpn: str(
        'alpn',
      ).split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
    );
  }

  static V2rayConfig _parseUri(String link, V2rayProtocol protocol) {
    final uri = Uri.tryParse(link);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isEmpty) {
      throw FormatException('Malformed ${protocol.name} link', link);
    }
    final q = uri.queryParameters;
    String param(String key) => (q[key] ?? '').trim();
    final security = param('security').toLowerCase();
    final name = uri.fragment.isNotEmpty
        ? Uri.decodeComponent(uri.fragment)
        : uri.host;
    return V2rayConfig(
      protocol: protocol,
      name: name,
      server: uri.host,
      port: uri.hasPort ? uri.port : 443,
      credential: Uri.decodeComponent(uri.userInfo),
      rawLink: link,
      encryption: param('encryption'),
      flow: param('flow'),
      security: security.isEmpty
          ? (protocol == V2rayProtocol.trojan ? 'tls' : 'none')
          : security,
      sni: param('sni'),
      fingerprint: param('fp'),
      publicKey: param('pbk'),
      shortId: param('sid'),
      spiderX: param('spx'),
      network: param('type').isEmpty ? 'tcp' : param('type').toLowerCase(),
      path: param('path'),
      host: param('host'),
      serviceName: param('serviceName'),
      allowInsecure: param('allowInsecure') == '1' || param('insecure') == '1',
      alpn: param(
        'alpn',
      ).split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
    );
  }

  @override
  String toString() => '${protocol.name}://$name@$server:$port';
}
