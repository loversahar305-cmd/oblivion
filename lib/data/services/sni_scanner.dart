import 'dart:async';
import 'dart:io';

import '../models/sni_scan.dart';

/// CDN-fronting SNI scanner.
///
/// For each candidate it opens a TCP connection to a Cloudflare anycast
/// address ([cdnFrontingProbeIp]) and starts a TLS handshake presenting
/// the candidate as the SNI server_name. Cloudflare completes the
/// handshake for any SNI, so success means the name passed the current
/// network's DPI; a reset or timeout means it is filtered here. The
/// certificate is deliberately not verified: it only matches
/// Cloudflare-fronted names, and this scan measures SNI filtering, not
/// identity. Results therefore depend on the carrier/network the phone
/// is on right now and say nothing about other networks.
class SniScanner {
  const SniScanner({this.timeout = const Duration(seconds: 6)});

  final Duration timeout;

  Future<SniProbeResult> probe(String domain) async {
    final stopwatch = Stopwatch()..start();
    Socket? socket;
    try {
      socket = await Socket.connect(
        cdnFrontingProbeIp,
        cdnFrontingProbePort,
        timeout: timeout,
      );
      final remaining = timeout - stopwatch.elapsed;
      if (remaining <= Duration.zero) {
        return SniProbeResult(
          domain: domain,
          reachable: false,
          error: 'timeout',
        );
      }
      final secure = await SecureSocket.secure(
        socket,
        host: domain,
        onBadCertificate: (_) => true,
      ).timeout(remaining);
      stopwatch.stop();
      secure.destroy();
      return SniProbeResult(
        domain: domain,
        reachable: true,
        latencyMs: stopwatch.elapsedMilliseconds,
      );
    } on TimeoutException {
      socket?.destroy();
      return SniProbeResult(domain: domain, reachable: false, error: 'timeout');
    } on HandshakeException {
      socket?.destroy();
      return SniProbeResult(
        domain: domain,
        reachable: false,
        error: 'handshake',
      );
    } on SocketException {
      socket?.destroy();
      return SniProbeResult(domain: domain, reachable: false, error: 'socket');
    } catch (_) {
      socket?.destroy();
      return SniProbeResult(domain: domain, reachable: false, error: 'error');
    }
  }

  /// Probes every domain in parallel and returns them ranked fastest
  /// reachable first (see [rankSniResults]).
  Future<List<SniProbeResult>> scanAll(List<String> domains) async {
    final results = await Future.wait(<Future<SniProbeResult>>[
      for (final domain in domains) probe(domain),
    ]);
    return rankSniResults(results);
  }
}
