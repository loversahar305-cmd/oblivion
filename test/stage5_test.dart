import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oblivion/data/models/masque_config.dart';
import 'package:oblivion/data/models/sni_scan.dart';
import 'package:oblivion/data/models/v2ray_config.dart';

void main() {
  group('sing-box full config', () {
    final config = V2rayConfig.parse(
      'vless://11111111-2222-3333-4444-555555555555@example.com:443'
      '?encryption=none&security=tls&sni=example.com&type=ws'
      '&path=%2Fws&host=cdn.example.com#srv',
    );

    test('serves the app socks/http ports and routes to the proxy', () {
      final json = config.toSingBoxConfig(
        socksPort: 1819,
        httpPort: 1820,
        sniOverride: 'chatgpt.com',
        fingerprintOverride: 'firefox',
      );
      final inbounds = (json['inbounds'] as List).cast<Map<String, Object?>>();
      expect(inbounds[0]['type'], 'socks');
      expect(inbounds[0]['listen_port'], 1819);
      expect(inbounds[1]['type'], 'http');
      expect(inbounds[1]['listen_port'], 1820);

      final outbounds = (json['outbounds'] as List)
          .cast<Map<String, Object?>>();
      final proxy = outbounds.first;
      expect(proxy['type'], 'vless');
      expect(proxy['domain_resolver'], 'local');
      final tls = proxy['tls'] as Map<String, Object?>;
      expect(tls['server_name'], 'chatgpt.com');
      expect((tls['utls'] as Map)['fingerprint'], 'firefox');

      final dns = json['dns'] as Map<String, Object?>;
      expect(dns['final'], 'remote');
      final route = json['route'] as Map<String, Object?>;
      expect(route['final'], 'proxy');

      // The JSON the core is started with must encode cleanly.
      expect(jsonDecode(config.singBoxConfigJson(socksPort: 1819)), isMap);
    });
  });

  group('sni manager list', () {
    test('merges presets, psiphon names and custom without duplicates', () {
      final merged = mergeSniDomains(
        psiphon: parseSniLines('chatgpt.com\npsiphon.example\n'),
        custom: const <String>['Mine.Example', 'www.google.com'],
      );
      expect(merged.first, 'www.cloudflare.com');
      expect(merged.where((d) => d == 'chatgpt.com').length, 1);
      expect(merged, contains('psiphon.example'));
      expect(merged, contains('mine.example'));
      expect(merged.where((d) => d == 'www.google.com').length, 1);
    });

    test('parseSniLines cleans blanks and case', () {
      expect(parseSniLines(' A.com \n\nB.com, c.com '), <String>[
        'a.com',
        'b.com',
        'c.com',
      ]);
    });
  });

  group('masque profile', () {
    final key = base64.encode(List<int>.filled(32, 7));
    final identity =
        '''
device_id = "dev-1"
access_token = "tok"
cert_pem = """
-----BEGIN CERTIFICATE-----
abc
-----END CERTIFICATE-----
"""
key_pem = ""
ipv4 = "172.16.0.2"
ipv6 = "fd00::2"
wg_private_key = "$key"
wg_peer_public_key = "$key"
client_id = "AAEC"
''';

    test('valid identity toml passes, including pem blocks', () {
      expect(masqueIdentityProblem(identity), isNull);
      final fields = parseMasqueIdentityToml(identity)!;
      expect(fields['device_id'], 'dev-1');
      expect(fields['cert_pem'], contains('BEGIN CERTIFICATE'));
    });

    test('missing fields and bad keys are reported', () {
      expect(masqueIdentityProblem(''), isNull);
      expect(masqueIdentityProblem('hello'), 'not_toml');
      expect(masqueIdentityProblem('device_id = "x"'), 'missing:access_token');
      final badKey = identity.replaceAll(key, 'AAAA');
      expect(masqueIdentityProblem(badKey), 'bad_key:wg_private_key');
    });

    test('profile list round-trips through storage json', () {
      const profiles = <MasqueProfile>[
        MasqueProfile(
          name: 'mine',
          endpoint: '162.159.198.1:443',
          sni: 'chatgpt.com',
          transport: 'h2',
          identityToml: 'device_id = "x"',
        ),
      ];
      final decoded = MasqueProfile.decodeList(
        MasqueProfile.encodeList(profiles),
      );
      expect(decoded.single.name, 'mine');
      expect(decoded.single.usesHttp2, isTrue);
      expect(decoded.single.hasIdentity, isTrue);
      expect(MasqueProfile.decodeList('broken'), isEmpty);
    });
  });
}
