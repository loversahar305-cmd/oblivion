import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oblivion/data/models/sni_scan.dart';
import 'package:oblivion/data/models/v2ray_config.dart';

String _vmessLink(Map<String, Object?> json) =>
    'vmess://${base64.encode(utf8.encode(jsonEncode(json)))}';

void main() {
  group('vless reality link', () {
    const link =
        'vless://11111111-2222-3333-4444-555555555555@example.com:443'
        '?encryption=none&flow=xtls-rprx-vision&security=reality'
        '&sni=www.microsoft.com&fp=chrome&pbk=PUBLICKEY&sid=ab12'
        '&type=tcp#My%20Server';

    test('parses fields', () {
      final config = V2rayConfig.parse(link);
      expect(config.protocol, V2rayProtocol.vless);
      expect(config.name, 'My Server');
      expect(config.server, 'example.com');
      expect(config.port, 443);
      expect(config.flow, 'xtls-rprx-vision');
      expect(config.security, 'reality');
      expect(config.effectiveSni(), 'www.microsoft.com');
    });

    test('builds sing-box outbound with reality + utls', () {
      final outbound = V2rayConfig.parse(link).toSingBoxOutbound();
      expect(outbound['type'], 'vless');
      expect(outbound['server_port'], 443);
      final tls = outbound['tls']! as Map<String, Object?>;
      expect(tls['server_name'], 'www.microsoft.com');
      final reality = tls['reality']! as Map<String, Object?>;
      expect(reality['public_key'], 'PUBLICKEY');
      expect(reality['short_id'], 'ab12');
      expect(outbound.containsKey('transport'), isFalse);
    });

    test('sni override changes server_name only, not the dialed server', () {
      final outbound = V2rayConfig.parse(
        link,
      ).toSingBoxOutbound(sniOverride: 'www.google.com');
      expect(outbound['server'], 'example.com');
      final tls = outbound['tls']! as Map<String, Object?>;
      expect(tls['server_name'], 'www.google.com');
    });
  });

  group('utls fingerprint override', () {
    const withFp =
        'vless://11111111-2222-3333-4444-555555555555@example.com:443'
        '?security=tls&sni=example.com&fp=chrome#F';
    const noFp =
        'vless://11111111-2222-3333-4444-555555555555@example.com:443'
        '?security=tls&sni=example.com#F';

    Map<String, Object?> utlsOf(Map<String, Object?> outbound) =>
        (outbound['tls']! as Map<String, Object?>)['utls']!
            as Map<String, Object?>;

    test('options include the usual browsers', () {
      expect(
        utlsFingerprintOptions,
        containsAll(<String>[
          'chrome',
          'firefox',
          'safari',
          'edge',
          'ios',
          'android',
          'random',
        ]),
      );
    });

    test('override wins over the config fingerprint', () {
      final outbound = V2rayConfig.parse(
        withFp,
      ).toSingBoxOutbound(fingerprintOverride: 'firefox');
      expect(utlsOf(outbound)['enabled'], isTrue);
      expect(utlsOf(outbound)['fingerprint'], 'firefox');
    });

    test('empty override keeps the config fingerprint', () {
      final outbound = V2rayConfig.parse(
        withFp,
      ).toSingBoxOutbound(fingerprintOverride: '');
      expect(utlsOf(outbound)['fingerprint'], 'chrome');
    });

    test('override adds utls when the config has none', () {
      final config = V2rayConfig.parse(noFp);
      expect(
        (config.toSingBoxOutbound()['tls']! as Map<String, Object?>)
            .containsKey('utls'),
        isFalse,
      );
      final outbound = config.toSingBoxOutbound(fingerprintOverride: 'safari');
      expect(utlsOf(outbound)['fingerprint'], 'safari');
      expect(config.effectiveFingerprint(), isEmpty);
      expect(config.effectiveFingerprint(fingerprintOverride: 'ios'), 'ios');
    });

    test('xray-style fingerprints normalize to sing-box values', () {
      expect(V2rayConfig.normalizeFingerprint('hellochrome_120'), 'chrome');
      expect(V2rayConfig.normalizeFingerprint('hellofirefox_120'), 'firefox');
      expect(V2rayConfig.normalizeFingerprint('helloios_17'), 'ios');
      expect(V2rayConfig.normalizeFingerprint('unsafe'), isEmpty);
      expect(V2rayConfig.normalizeFingerprint('somethingelse'), isEmpty);
    });
  });

  group('vmess ws+tls link', () {
    test('parses and builds ws transport', () {
      final config = V2rayConfig.parse(
        _vmessLink(<String, Object?>{
          'v': '2',
          'ps': 'vmess-ws',
          'add': 'cdn.example.net',
          'port': '8443',
          'id': 'aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee',
          'aid': '0',
          'scy': 'auto',
          'net': 'ws',
          'host': 'front.example.net',
          'path': '/ws-path',
          'tls': 'tls',
          'sni': 'front.example.net',
        }),
      );
      expect(config.port, 8443);
      expect(config.network, 'ws');
      final outbound = config.toSingBoxOutbound();
      final transport = outbound['transport']! as Map<String, Object?>;
      expect(transport['type'], 'ws');
      expect(transport['path'], '/ws-path');
      expect(
        (transport['headers']! as Map<String, Object?>)['Host'],
        'front.example.net',
      );
    });
  });

  group('trojan link', () {
    test('defaults to tls and keeps password', () {
      final config = V2rayConfig.parse(
        'trojan://secret-pass@trojan.example.org:443?sni=trojan.example.org#T1',
      );
      expect(config.credential, 'secret-pass');
      expect(config.security, 'tls');
      final outbound = config.toSingBoxOutbound();
      expect(outbound['password'], 'secret-pass');
    });
  });

  group('parseMany', () {
    test('skips junk lines and reads a base64 subscription', () {
      const vless =
          'vless://11111111-2222-3333-4444-555555555555@a.example.com:443'
          '?security=tls&sni=a.example.com#A';
      const trojan = 'trojan://pw@b.example.com:443#B';
      final blob = base64.encode(utf8.encode('$vless\nnot a link\n$trojan'));
      final configs = V2rayConfig.parseMany(blob);
      expect(configs, hasLength(2));
      expect(configs.first.name, 'A');
      expect(configs.last.name, 'B');
    });

    test('rejects unknown schemes', () {
      expect(V2rayConfig.tryParse('ss://whatever'), isNull);
      expect(V2rayConfig.tryParse('hello'), isNull);
    });
  });

  group('sni ranking', () {
    test('fastest reachable wins, unreachable go last', () {
      final results = <SniProbeResult>[
        const SniProbeResult(
          domain: 'slow.example',
          reachable: true,
          latencyMs: 300,
        ),
        const SniProbeResult(domain: 'blocked.example', reachable: false),
        const SniProbeResult(
          domain: 'fast.example',
          reachable: true,
          latencyMs: 80,
        ),
      ];
      expect(bestSni(results), 'fast.example');
      expect(rankSniResults(results).last.domain, 'blocked.example');
    });

    test('null when everything is filtered', () {
      expect(
        bestSni(const <SniProbeResult>[
          SniProbeResult(domain: 'a.example', reachable: false),
        ]),
        isNull,
      );
    });
  });
}
