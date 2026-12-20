import 'dart:convert';
import 'dart:io';

import '../settings.dart';

/// A request that is not answered, with the reason.
class Refusal implements Exception {
  const Refusal(this.status, this.message, [this.headers = const {}]);

  final int status;
  final String message;
  final Map<String, String> headers;
}

/// What a visitor may do with the control page.
class Access {
  const Access({required this.canRead, required this.canChange});

  final bool canRead;
  final bool canChange;
}

/// Decides who may use the control page, and how often anyone may ask.
class Guard {
  Guard(this.settings, String? token)
    : token = token == null || token.isEmpty ? null : token;

  static const _minTokenLength = 8;
  static const _maxWrongTokens = 10;
  static const _defaultRate = 600;
  static const _maxAddresses = 10000;

  final MockServerSettings settings;

  /// The password of the control page.
  final String? token;

  final Map<String, int> _requests = {};
  final Map<String, int> _wrongTokens = {};
  int _minute = 0;

  static bool isLocal(String host) =>
      host == 'localhost' ||
      (InternetAddress.tryParse(host)?.isLoopback ?? false);

  /// Why the server must not start, or null.
  String? get problem {
    final token = this.token;
    if (token != null && token.length < _minTokenLength) {
      return 'The password of the control page must have at least '
          '$_minTokenLength characters.';
    }
    if (token != null) return null;
    final reason = !isLocal(settings.host)
        ? 'Others can reach the server on ${settings.host}'
        : settings.hosts.isNotEmpty
        ? '"hosts" opens the control page for other names'
        : settings.trustProxy
        ? '"trustProxy" means that others can reach the server'
        : null;
    if (reason == null) return null;
    return '$reason, so the control page needs a password. Set the environment '
        'variable DARTPOLLO_MOCK_TOKEN, or "tokenFile" under "server".';
  }

  /// The address of the visitor. Behind a trusted proxy that is the last one
  /// in `X-Forwarded-For`, because visitors can write the ones before it.
  String addressOf(HttpRequest request) {
    if (settings.trustProxy) {
      final forwarded = request.headers['x-forwarded-for']?.lastOrNull;
      final last = forwarded?.split(',').last.trim();
      if (last != null && last.isNotEmpty) {
        return last.length > 64 ? last.substring(0, 64) : last;
      }
    }
    return request.connectionInfo?.remoteAddress.address ?? 'unknown';
  }

  void _startMinute() {
    final minute = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    if (minute == _minute && _requests.length < _maxAddresses) return;
    _minute = minute;
    _requests.clear();
    _wrongTokens.clear();
  }

  void checkRate(String address, int? perMinute) {
    final limit =
        perMinute ??
        (isLocal(settings.host) && !settings.trustProxy ? 0 : _defaultRate);
    if (limit == 0) return;
    _startMinute();
    final count = _requests.update(address, (n) => n + 1, ifAbsent: () => 1);
    if (count > limit) {
      throw Refusal(
        429,
        'More than $limit requests in a minute. Try again later.',
        const {'retry-after': '60'},
      );
    }
  }

  /// Refuses unknown names. Without this, a website could point its own name
  /// at this computer and read the control page (DNS rebinding).
  void checkHost(HttpRequest request) {
    final name = _hostOf(request)?.host ?? '';
    final isKnown =
        name == 'localhost' ||
        InternetAddress.tryParse(name) != null ||
        settings.hosts.contains(name);
    if (!isKnown) {
      throw const Refusal(
        403,
        'The control page does not know this host name. Add it to "hosts" '
        'under "server" in the settings.',
      );
    }
    final isForwarded = const [
      'x-forwarded-for', 'x-forwarded-host', 'forwarded', 'x-real-ip', 'via', //
    ].any((name) => request.headers[name] != null);
    if (isForwarded && token == null) {
      throw const Refusal(
        403,
        'This request came through a proxy, so the control page needs a '
        'password. Set DARTPOLLO_MOCK_TOKEN.',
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
  static bool allowsOrigin(List<String> allowed, String origin) {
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

  static Uri? _hostOf(HttpRequest request) =>
      Uri.tryParse('http://${request.headers.value('host') ?? ''}');

  /// Whether [origin] is this server. The scheme may differ, because a proxy
  /// can add HTTPS.
  static bool isOwn(String origin, HttpRequest request) {
    final uri = Uri.tryParse(origin);
    final host = request.headers.value('host')?.toLowerCase();
    return uri != null &&
        const {'http', 'https'}.contains(uri.scheme) &&
        uri.authority == host;
  }

  /// What this visitor may do. Throws when a password is missing or wrong.
  Access access(HttpRequest request, String address) {
    final token = this.token;
    if (token == null) {
      return Access(canRead: true, canChange: !settings.demo);
    }
    final header = request.headers.value('authorization');
    if (header == null) {
      if (settings.demo) return const Access(canRead: true, canChange: false);
      throw const Refusal(401, 'The control page needs the password.');
    }
    _startMinute();
    if ((_wrongTokens[address] ?? 0) >= _maxWrongTokens) {
      throw const Refusal(429, 'Too many wrong passwords. Wait a minute.', {
        'retry-after': '60',
      });
    }
    if (!header.startsWith('Bearer ') ||
        !_isSame(header.substring('Bearer '.length), token)) {
      _wrongTokens.update(address, (n) => n + 1, ifAbsent: () => 1);
      throw const Refusal(401, 'The password is wrong.');
    }
    return const Access(canRead: true, canChange: true);
  }

  /// Compares without telling by its duration how much was right.
  static bool _isSame(String a, String b) {
    final left = utf8.encode(a);
    final right = utf8.encode(b);
    var difference = left.length ^ right.length;
    for (var i = 0; i < left.length; i++) {
      difference |= left[i] ^ right[i % right.length];
    }
    return difference == 0;
  }
}
