## 0.3.0-alpha.1

- **Breaking:** the package needs Dart `^3.12.0`, like the generator

## 0.2.0

- **Breaking:** members that nothing used are removed:
  - `MockApi.check` and `MockValue.kindNames`. The documentation lists the kinds of `MockValue.like`
  - `MockStore.isEmpty`. Use `store.changed.isEmpty`
  - The parameter `store` of `MockLink`: every link has its own store. `MockSettings.copyWith` no longer takes `failures` and `limits`: give them to the constructor
  - The answers of the control API no longer have `path` and `seed` in the state, and `key` in an object

## 0.1.0-alpha.3

- A list argument such as `statuses`, `buses`, `movies` or `sizes` now filters by `status`, `bus`, `movie` or `size`. It had no effect
- A list of IDs for a related object, such as `authors: ["User-1"]`, now returns the items that fit instead of an empty list
- A mutation input such as `categoryIds` now sets the field `categories`
- A `page` argument without a size now returns 20 items for each page of a plain list. Page 1 returned the whole list, and page 2 repeated part of it
- Names such as `after`, `before` and `count` in a filter now compare the field, as in `filter: {createdAt: {after: "2025-06-01"}}`. They were read as paging arguments, which failed or cut the list
- A field that a query selects through an interface now uses the argument defaults of each object type. Every object got the defaults of the first type
- A query that goes too deep in introspection no longer gets extra errors about fragments and variables that are "never used"
- Errors now point to the right column after an escaped backslash in a string, and for fragments, variables and directives with unusual spacing such as `...on User` or `... UserFields`
- An empty selection such as `{ user { } }` is now accepted, like in `graphql-js` 17, and returns an empty object. It gave a syntax error
- A schema in which the default of an input field uses itself, such as `input A { b: A = {} }`, is now refused with a message. A query with that input crashed
- A malformed default value in introspection JSON now always gives a readable message
- A number that is too large, such as `1e400`, is now refused as a `Float` variable, and no longer stops the request
- `MockLink` now answers with a GraphQL error when a custom value cannot be sent as JSON, like the server. It threw a raw JSON error
- Cancelling a request that waits for a `timeout` or `status` failure of `MockLink` now ends quietly. It waited for the delay and then threw the failure
- The time in `MockTimeoutException` and `MockRequest.duration` now includes the delays of failures when a test controls the clock with `fake_async`. It was about 0
- Creating an object no longer hangs when the rule for its ID has only a few values, such as `types: {Currency: {key: currency}}`. The new ID gets a number, as in `USD-11`
- A new object now gets the time in `createdAt` and `updatedAt` when the input has these fields and the request leaves them out. They were null
- When a request asks for more than `limits.listLength`, `totalPages`, `page` and `pageSize` now describe the size that is returned, and `last` returns the end of the list
- A `MockValue.custom` function for an ID field now gets the name of the field. It was empty
- `MockValue.between` with small numbers, such as `between(0.001, 0.002)`, now stays in its range. It was rounded to two decimals, which gave 0
- A field that returns a list of lists, such as `[[Int!]!]!`, now has generated data. It always gave an error
- A rule inside a fixed list, such as `tags: [{$oneOf: [new, sale]}]`, now gives its value. It gave an error
- A mutation that returns a list of IDs, or a payload with a list of edges, now returns a list. It changed the data and then answered with an error
- A connection whose nodes are plain values, such as `String`, now has data. It always gave an error
- A list of a union or interface no longer shows an object twice after it was created with an ID of the generated data
- A null in an `ids` argument now returns null. It returned an object with the ID `null`
- When the control page gets a schema from another server, a key with a character that cannot be sent, such as "…", now gives a message about the key. It blamed the address
- `dartpollo_mock init` now gives a message when it cannot write the settings file. It crashed with a stack trace
- The example record in the file of `dartpollo_mock init` no longer names the ID twice, as in `{id: my-id, id: "Always this"}`
- After you delete the last object of a page, the control page now shows the page before it. It showed "26 to 25 of 25" and no objects
- The control page no longer offers "Undo all changes" for an object that was created, because it removed the object
- With `--port 0`, a reload no longer asks you to restart the server when nothing about the port changed
- A server that started with a mistake in the settings file now says when the fixed `port` or `lan` needs a restart
- A mistake in the schema or settings file is now also shown on the control page while the last working version keeps running
- A data file (`stateFile`) that cannot be read or copied now gives a message and is left as it is. The command crashed
- A change that arrives while the data file is being written is now saved too. It waited for the next change or a clean stop
- A number that is too large, such as `1e400`, no longer stops the command when the data is saved. Its field is saved as null
- When the data file cannot be written, the server now tries again when it closes. The changes were lost
- A GET request with an empty `variables=` is no longer refused
- A wrong field name under `set` of a mutation is now refused with a message, also without `type`. It was stored and never shown
- `path: /healthz` is now refused, because GraphQL could not be reached there
- Saving an object on the control page no longer puts back old values of fields that the app changed while the editor was open
- The control page now shows failures that a reload or another page added or removed. "Remove" and the switch no longer change a different failure when the list is out of date
- A slow answer to an earlier search no longer replaces the result of the last one on the control page

## 0.1.0-alpha.2

- Text in a schema or an operation now has the value the GraphQL spec gives it. `gql` 1.0.1 read an escaped backslash before `u0041`, as in `"\\u0041"`, as `A` instead of `\u0041`. This also applies to default values in a schema fetched from a GraphQL server

## 0.1.0-alpha.1

The mock server is a tool for local development. Never expose it to the internet: it has no password, and anyone who can reach it can use it.

- First version: a mock GraphQL server from a schema, with realistic and repeatable data, filters, paging and Relay connections
- `MockApi` and `MockLink` answer operations in tests, without a server or network
- `MockLink` reads the printed text of a document, like the HTTP server, so text values with escapes written by the generator are stored the same way
- File uploads with the GraphQL multipart request format. Results show the name, type and size of the file.
- Failure controls, remembered mutations, and settings in YAML or Dart
- The `dartpollo_mock` command with reload, a starter settings file and a control page
- `dartpollo_mock` without arguments finds the schema in the folder, uses port 4000 or the next free port, and opens the control page in the browser. `--no-open` and `DARTPOLLO_MOCK_OPEN=false` keep the browser closed, `--open` comes before the environment variable, and CI never opens it.
- Without a schema, the control page asks for one, or fetches it from the address of a GraphQL server. When the settings or `build.yaml` name a schema file that is not there, it says where to put the file instead.
- Local only by default: the server listens on `127.0.0.1` and `::1`. `--lan` lets phones on the same network reach it. The control page only opens on the computer that runs the server, also with `--lan`, and only with `localhost`, names under it, loopback addresses and the names in `allowedHosts`.
- GraphQL only answers to names of this computer: `localhost` and `*.localhost`, loopback addresses, `10.0.2.2` for the Android emulator and `10.0.3.2` for the Genymotion emulator, and with `--lan` the network addresses and the `.local` name of the computer. Other names get 403, so a website cannot point its own name at the computer and use the server (DNS rebinding). `allowedHosts` (`--allow-host`, `DARTPOLLO_MOCK_ALLOW_HOSTS`) adds names of your own that point to the computer, such as a name in `/etc/hosts`. `host.docker.internal` for Docker is safe only when this computer answers it from its hosts file: Docker Desktop on Windows writes it there, and on macOS you add a line such as `127.0.0.1 host.docker.internal` to `/etc/hosts`. Otherwise the network's DNS answers it, so only allow it on a trusted network. `*` and empty names are refused.
- In a browser, only pages on this computer may use the server: `localhost`, `127.0.0.1` and `[::1]` on any port, and with `--lan` the network addresses of the computer. `origins` allows more, and other websites get 403.
- Limits against mistakes: `requestBytes` for the size of a request (100 MB) and `listLength` for the items in one list (1000)
- Executables for macOS, Windows and Linux, attached to the GitHub release of each `dartpollo_mock-v*` tag
