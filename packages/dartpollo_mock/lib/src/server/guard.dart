import 'dart:io';

/// A request that is not answered, with the reason.
class Refusal implements Exception {
  const Refusal(this.status, this.message, [this.headers = const {}]);

  final int status;
  final String message;
  final Map<String, String> headers;
}

// These checks keep websites in the browser of the user away from the local
// server. They are not about attackers on the network: the server is only for
// this computer. Without them, any website that is open in the browser could
// use it.

/// Pages on this computer may use the GraphQL address.
const localOrigins = ['localhost', '127.0.0.1', '[::1]'];

/// Whether [address] is a loopback address, also written as an IPv6 form of
/// an IPv4 address.
bool isLoopback(InternetAddress address) {
  if (address.isLoopback) return true;
  final raw = address.rawAddress;
  return address.type == InternetAddressType.IPv6 &&
      raw.take(10).every((byte) => byte == 0) &&
      raw[10] == 0xff &&
      raw[11] == 0xff &&
      raw[12] == 127;
}

/// The host name of [request] in lower case: null without a `Host` header,
/// and empty when it cannot be read.
String? hostName(HttpRequest request) {
  final host = request.headers.value('host');
  if (host == null) return null;
  return Uri.tryParse('http://$host')?.host.toLowerCase() ?? '';
}

/// Whether [name], a host name in lower case, is `localhost`, a name under
/// it, or a loopback address. Browsers and the operating system answer these
/// names themselves, without asking the network, so a website cannot point
/// them at another computer and back (DNS rebinding).
bool isLoopbackName(String name) {
  if (InternetAddress.tryParse(name) case final address?) {
    return isLoopback(address);
  }
  return name == 'localhost' || name.endsWith('.localhost');
}

/// Whether [name], a host name in lower case, means this computer for apps:
/// an [isLoopbackName], or the address of this computer in the Android
/// emulator (10.0.2.2) and in the Genymotion emulator (10.0.3.2). An address
/// cannot be pointed elsewhere, unlike a name.
bool isLocalName(String name) =>
    isLoopbackName(name) || name == '10.0.2.2' || name == '10.0.3.2';

/// Whether [name], a host name in lower case, is one of [allowed]. An entry
/// with a leading dot also allows every name under it.
bool allowsHost(Iterable<String> allowed, String name) {
  for (final entry in allowed.map((entry) => entry.toLowerCase())) {
    if (name == entry ||
        entry.startsWith('.') &&
            (name == entry.substring(1) || name.endsWith(entry))) {
      return true;
    }
  }
  return false;
}

/// Refuses other websites.
void checkOrigin(HttpRequest request) {
  final origin = request.headers.value('origin');
  final site = request.headers.value('sec-fetch-site');
  final isOther =
      origin != null && !isOwn(origin, request) ||
      site == 'cross-site' ||
      site == 'same-site';
  // A link from another website may open the page, but not use its API.
  final isPage =
      request.headers.value('sec-fetch-mode') == 'navigate' &&
      request.method == 'GET' &&
      origin == null;
  if (isOther && !isPage) {
    throw const Refusal(403, 'Other websites cannot use the control page.');
  }
}

/// Whether [origin], the value of an `Origin` header, is one of [allowed].
/// An entry without a scheme allows both, and one without a port allows
/// every port.
bool allowsOrigin(Iterable<String> allowed, String origin) {
  if (allowed.contains('*')) return true;
  final uri = Uri.tryParse(origin);
  // Sandboxed pages and files send "null".
  if (uri == null || !uri.hasAuthority) return allowed.contains(origin);
  for (final entry in allowed) {
    final wanted = Uri.tryParse(entry.contains('://') ? entry : '//$entry');
    // From the text: Uri drops a default port, such as 80 in "http://a:80".
    final port = RegExp(r':(\d+)$').firstMatch(entry)?[1];
    if (wanted == null ||
        wanted.host.toLowerCase() != uri.host.toLowerCase() ||
        (wanted.hasScheme && wanted.scheme != uri.scheme) ||
        (port != null && int.parse(port) != uri.port)) {
      continue;
    }
    return true;
  }
  return false;
}

/// Whether [origin] is this server.
bool isOwn(String origin, HttpRequest request) {
  final uri = Uri.tryParse(origin);
  final host = request.headers.value('host')?.toLowerCase();
  return uri != null &&
      const {'http', 'https'}.contains(uri.scheme) &&
      uri.authority == host;
}
