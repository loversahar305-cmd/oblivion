/// SNI-spoofing candidate domains and probe-result ranking.
///
/// Pure Dart: the actual TLS probing happens in the platform layer, this
/// file only decides which candidate won, so the choice stays testable.
class SniProbeResult {
  const SniProbeResult({
    required this.domain,
    required this.reachable,
    this.latencyMs,
    this.error = '',
  });

  final String domain;

  /// The TLS handshake with this SNI completed (not reset/filtered).
  final bool reachable;

  /// Handshake latency when [reachable]; null otherwise.
  final int? latencyMs;
  final String error;
}

/// Default spoofing candidates: high-traffic domains that are usually
/// allowed through DPI. Users can edit the list; the scanner tests each
/// one against the real server and [bestSni] picks the winner.
const List<String> defaultSniCandidates = <String>[
  'www.google.com',
  'www.microsoft.com',
  'www.apple.com',
  'www.cloudflare.com',
  'speed.cloudflare.com',
  'www.amazon.com',
  'www.wikipedia.org',
  'dl.google.com',
  'fonts.googleapis.com',
  'www.gstatic.com',
];

/// Reachable candidates first, fastest handshake first. Unreachable ones
/// keep their input order at the end so the UI can still show them.
List<SniProbeResult> rankSniResults(List<SniProbeResult> results) {
  final indexed = results.indexed.toList();
  indexed.sort((a, b) {
    final ra = a.$2;
    final rb = b.$2;
    if (ra.reachable != rb.reachable) return ra.reachable ? -1 : 1;
    if (ra.reachable && rb.reachable) {
      final byLatency = (ra.latencyMs ?? 1 << 30).compareTo(
        rb.latencyMs ?? 1 << 30,
      );
      if (byLatency != 0) return byLatency;
    }
    return a.$1.compareTo(b.$1);
  });
  return indexed.map((e) => e.$2).toList();
}

/// The winning SNI, or null when every candidate was filtered/reset.
String? bestSni(List<SniProbeResult> results) {
  for (final result in rankSniResults(results)) {
    if (result.reachable) return result.domain;
  }
  return null;
}
