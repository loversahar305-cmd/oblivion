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

/// Built-in SNI list for the unified SNI manager: the Aether/MASQUE
/// presets, CDN-fronting names that currently pass on Iranian carriers,
/// and [defaultSniCandidates]. The manager merges these with the
/// Psiphon CDN SNI names from settings and the user's own additions.
const List<String> builtinSniPresets = <String>[
  'www.cloudflare.com',
  'consumer-masque.cloudflareclient.com',
  'chatgpt.com',
  'www.chess.com',
  'speed.cloudflare.com',
  'www.google.com',
  'www.microsoft.com',
  'www.apple.com',
  'www.amazon.com',
  'www.wikipedia.org',
  'dl.google.com',
  'fonts.googleapis.com',
  'www.gstatic.com',
];

/// Cloudflare anycast address the fronting scanner handshakes against:
/// it completes a TLS handshake for any SNI, so a reset/timeout means
/// the SNI itself was filtered on the current network, which is exactly
/// what the scan measures. The certificate is not checked (it only
/// matches Cloudflare-fronted names); only handshake completion counts.
const String cdnFrontingProbeIp = '104.16.0.1';
const int cdnFrontingProbePort = 443;

/// Splits a stored multi-line SNI list (the Psiphon CDN SNI setting is
/// one domain per line) into clean lowercase domains.
List<String> parseSniLines(String text) => <String>[
  for (final line in text.split(RegExp(r'[\r\n,;]+')))
    if (line.trim().isNotEmpty) line.trim().toLowerCase(),
];

/// One de-duplicated SNI list from every source, presets first so the
/// order stays stable in the UI.
List<String> mergeSniDomains({
  List<String> presets = builtinSniPresets,
  List<String> psiphon = const <String>[],
  List<String> custom = const <String>[],
}) {
  final seen = <String>{};
  return <String>[
    for (final domain in <String>[...presets, ...psiphon, ...custom])
      if (domain.trim().isNotEmpty && seen.add(domain.trim().toLowerCase()))
        domain.trim().toLowerCase(),
  ];
}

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
