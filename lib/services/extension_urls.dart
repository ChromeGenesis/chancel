import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Shared validation and bounded download for all extension-related URLs.
///
/// Production requires HTTPS and refuses private/loopback targets. Debug
/// builds allow plain HTTP on loopback so integration tests can use a local
/// server; this path is compiled out of release behavior by [kDebugMode].
Uri validateExtensionUri(
  Uri uri, {
  List<String> allowedHosts = const [],
}) {
  final scheme = uri.scheme.toLowerCase();
  final loopback = isPrivateHost(uri.host.toLowerCase());
  final httpLoopback = kDebugMode && scheme == 'http' && loopback;
  if (scheme != 'https' && !httpLoopback) {
    throw const FormatException('Only https extension URLs are allowed');
  }
  if (!kDebugMode && loopback) {
    throw const FormatException('Private extension URLs are not allowed');
  }
  if (allowedHosts.isNotEmpty && !_hostAllowed(uri.host.toLowerCase(), allowedHosts)) {
    throw StateError('Source host ${uri.host} is not declared by the extension');
  }
  return uri;
}

bool _hostAllowed(String host, List<String> allowed) {
  for (final entry in allowed) {
    final pattern = entry.toLowerCase();
    if (pattern.startsWith('*.')) {
      if (host.endsWith(pattern.substring(1))) return true;
    } else if (host == pattern) {
      return true;
    }
  }
  return false;
}

bool isPrivateHost(String host) {
  var cleaned = host.trim().toLowerCase();
  if (cleaned.endsWith('.')) cleaned = cleaned.substring(0, cleaned.length - 1);
  if (cleaned.isEmpty) return true;
  if (cleaned == 'localhost' || cleaned.endsWith('.localhost')) return true;
  if (cleaned == '::1' || cleaned.startsWith('[::1')) return true;
  if (cleaned.contains('::ffff:')) {
    final mapped = cleaned.split('::ffff:').last.replaceAll(']', '');
    return isPrivateHost(mapped) || mapped == '127.0.0.1';
  }
  if (cleaned.startsWith('fc') ||
      cleaned.startsWith('fd') ||
      cleaned.startsWith('fe80:')) {
    return true; // IPv6 unique-local / link-local
  }
  // Short IPv4 loopback such as 127.1.
  final shortLoopback = RegExp(r'^127(?:\.\d{1,3}){0,3}$').firstMatch(cleaned);
  if (shortLoopback != null) return true;
  final ipv4 = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$')
      .firstMatch(cleaned);
  if (ipv4 != null) {
    final a = int.parse(ipv4.group(1)!);
    final b = int.parse(ipv4.group(2)!);
    if (a == 0 || a == 10 || a == 127) return true;
    if (a == 169 && b == 254) return true;
    if (a == 172 && b >= 16 && b <= 31) return true;
    if (a == 192 && b == 168) return true;
  }
  return false;
}

/// GET [url] with redirect-by-redirect validation and a hard byte cap.
Future<Uint8List> fetchValidatedBytes(
  String url, {
  List<String> allowedHosts = const [],
  int maxBytes = 64 * 1024 * 1024,
  Duration timeout = const Duration(seconds: 30),
}) async {
  var uri = validateExtensionUri(Uri.parse(url), allowedHosts: allowedHosts);
  final client = http.Client();
  try {
    for (var redirects = 0; redirects < 5; redirects++) {
      final request = http.Request('GET', uri)..followRedirects = false;
      final response = await client.send(request).timeout(timeout);
      final status = response.statusCode;
      if (status == 301 ||
          status == 302 ||
          status == 303 ||
          status == 307 ||
          status == 308) {
        final location = response.headers['location'];
        await response.stream.drain<void>();
        if (location == null) throw const FormatException('Redirect without location');
        uri = validateExtensionUri(
          uri.resolve(location),
          allowedHosts: allowedHosts,
        );
        continue;
      }
      if (status != 200) {
        await response.stream.drain<void>();
        throw StateError('Download failed ($status)');
      }
      final bytes = <int>[];
      await for (final chunk in response.stream) {
        bytes.addAll(chunk);
        if (bytes.length > maxBytes) {
          throw StateError('Download is larger than $maxBytes bytes');
        }
      }
      return Uint8List.fromList(bytes);
    }
    throw const FormatException('Too many redirects');
  } finally {
    client.close();
  }
}
