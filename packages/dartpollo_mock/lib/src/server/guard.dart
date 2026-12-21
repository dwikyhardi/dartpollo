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

/// Whether [address] is this computer: a loopback address, also written as
/// an IPv6 form of an IPv4 address, or one in [own].
bool isThisComputer(
  InternetAddress address, [
  Set<String> own = const {},
]) {
  if (address.isLoopback || own.contains(address.address)) return true;
  final raw = address.rawAddress;
  final isMapped =
      address.type == InternetAddressType.IPv6 &&
      raw.take(10).every((byte) => byte == 0) &&
      raw[10] == 0xff &&
      raw[11] == 0xff;
  if (!isMapped) return false;
  final ipv4 = raw.skip(12).join('.');
  return raw[12] == 127 || own.contains(ipv4);
}

/// Refuses unknown names. Without this, a website could point its own name
/// at this computer and read the control page (DNS rebinding).
void checkHost(HttpRequest request) {
  final name = _hostOf(request)?.host ?? '';
  if (name != 'localhost' && InternetAddress.tryParse(name) == null) {
    final port = request.connectionInfo?.localPort ?? 4000;
    throw Refusal(
      403,
      'Open the control page at http://127.0.0.1:$port/control/. It does '
      'not open with a host name.',
    );
  }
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
    if (wanted == null ||
        wanted.host.toLowerCase() != uri.host.toLowerCase() ||
        (wanted.hasScheme && wanted.scheme != uri.scheme) ||
        (wanted.hasPort && wanted.port != uri.port)) {
      continue;
    }
    return true;
  }
  return false;
}

Uri? _hostOf(HttpRequest request) =>
    Uri.tryParse('http://${request.headers.value('host') ?? ''}');

/// Whether [origin] is this server.
bool isOwn(String origin, HttpRequest request) {
  final uri = Uri.tryParse(origin);
  final host = request.headers.value('host')?.toLowerCase();
  return uri != null &&
      const {'http', 'https'}.contains(uri.scheme) &&
      uri.authority == host;
}
