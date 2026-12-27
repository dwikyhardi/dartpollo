---
layout: ../layouts/DocsLayout.astro
title: Transport and links
description: Configure Dio, authentication, GET requests, custom links, subscriptions, and ownership.
---

<header class="page-lead">

# Transport and links

Configure HTTP requests with Dio, or use custom links for routing and subscriptions.

</header>

## Configure Dio

Pass a `Dio` instance to configure authentication, timeouts, proxies or logging.

<span class="filename">lib/graphql_transport.dart</span>

```dart
import 'package:dartpollo/dartpollo.dart';
import 'package:dio/dio.dart';

final dio = Dio(
  BaseOptions(connectTimeout: const Duration(seconds: 10)),
)
  ..interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        options.headers['Authorization'] = 'Bearer ${await readToken()}';
        handler.next(options);
      },
    ),
  );

final client = DartpolloClient(
  'https://api.example.com/graphql',
  client: dio,
  useGETForQueries: true,
);
```

`useGETForQueries` applies only to queries. Mutations still use POST. A GET request has the variables in its URL, so they can appear in browser, proxy and server logs. A large operation can also make the URL too long. Enable this option only when the server and the proxies in between support it.

Use `defaultHeaders` for fixed values. Use a Dio interceptor for credentials that change, because it runs for each request.

## Compose a link chain

`DartpolloClient(...)` uses a chain of `DedupeLink` and `DioLink`. Build the chain yourself when you need another link in it.

<span class="filename">lib/graphql_links.dart</span>

```dart
import 'package:dartpollo/dartpollo.dart';
import 'package:gql_dio_link/gql_dio_link.dart';
import 'package:gql_dedupe_link/gql_dedupe_link.dart';
import 'package:gql_link/gql_link.dart';

final httpLink = DioLink(
  'https://api.example.com/graphql',
  client: dio,
);

final link = Link.from([
  DedupeLink(),
  httpLink,
]);

final client = DartpolloClient.fromLink(link);
```

Requests pass through the links in list order, and responses return in the opposite order. The Dio interceptor above adds the authorization header.

Import each custom link from its own package. A link of your own must pass on the document, variables, operation name and context, so that later links get a complete request.

## Subscriptions and multiple responses

`DioLink` sends HTTP requests and does not support subscriptions. For those, add a link that supports the subscription protocol of your server. Send subscriptions to that link, and queries and mutations to the Dio chain. Then pass the combined link to `DartpolloClient.fromLink`.

Use `client.stream(...)` for subscriptions, multipart responses and any link that responds more than once. `client.execute(...)` waits for the first event and then stops listening, so you do not get later events.

## Cancellation

With `DioLink`, put a Dio cancel token in the request context.

<span class="filename">lib/viewer_request.dart</span>

```dart
import 'package:dartpollo/dartpollo.dart';
import 'package:gql_dio_link/gql_dio_link.dart';
import 'package:dio/dio.dart';
import 'package:gql_exec/gql_exec.dart';

final cancelToken = CancelToken();

final pending = client.execute(
  ViewerQuery(),
  context: const Context().withCancelToken(cancelToken),
);

cancelToken.cancel('Viewer screen disposed');
```

`DioLink` reads the token from the context. Links before it must pass the context on, and a custom transport must support the token itself. After you cancel, the server may still finish a request that it already accepted.

## Resource ownership

Call `dispose()` when the client is no longer used. A client created by the endpoint factory closes its Dio, also one that you passed as `client`. That `Dio` cannot send another request, so do not dispose a client whose `Dio` you still use. `DartpolloCachedClient.fromLink` closes the `dioLink` that you pass. A client created with `fromLink` closes no other links, sockets, stores, or resources.

Keep references to custom transports, and close them with their own methods after the active streams have ended. Do not dispose a shared Dio or subscription link while another client still uses it.