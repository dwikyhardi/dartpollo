# Playground generator

This package compiles the checkout's `dartpollo_generator` to JavaScript for the [documentation playground](https://dwikyhardi.github.io/dartpollo/playground/). It is never published: it has `publish_to: none`, sits outside the root workspace, and no release workflow reads it.

## How it works

`lib/bridge.dart` runs the real `GraphQLQueryBuilder.build()`. The builder only needs to find, read and write files, so the bridge gives it a `BuildStep` backed by a map of paths to text. No generator logic is copied. Options come from the same `build.yaml` text the page offers to copy.

| File | Purpose |
|---|---|
| `lib/bridge.dart` | Runs the builder, lays the result out for reading, and lists the operations to send |
| `lib/problem.dart` | Turns exceptions into messages with a file, line and column where known |
| `web/generator.dart` | Web Worker entry point: one JSON request in, one JSON response out |
| `../../tool/introspection.dart` | Introspection query and SDL conversion, shared with `tool/fetch_schema.dart` |

The compiled file goes to `docs/src/playground/generated/`, which Git ignores.

## Commands

Run these from `docs/`. They need Dart `^3.12.1` and Node 22.18 or later.

```sh
npm run build:generator   # compile to JavaScript
npm run build             # compile, then build the site
npm run test:generator    # Dart tests in this package
npm run test:unit         # request, share link and storage modules
npm run test:browser      # the built site in an installed Chrome
```

Run `npm run build:generator` again after changing this package or the generator. The Dart tests stop when the compiled file is older than its sources.

| Suite | What it compares or checks |
|---|---|
| `test/parity_test.dart` | The real builder inside `build_runner`'s build, the bridge on the Dart VM, and the compiled JavaScript in Node. Covers the repository's examples and every option, changed one at a time. |
| `test/build_runner_test.dart` | Files written by `dart run build_runner build` in a temporary package, byte for byte, then analyzes them. Downloads packages from pub.dev. |
| `test/bridge_test.dart` | Error messages and positions, operations with their fragments, and hostile introspection text. |

`test/github_subset.graphql` is a hand-written part of GitHub's schema, because the real one is not in this repository.

## Dependencies

`build:generator` runs `dart pub get`, which keeps the versions in `pubspec.lock`, so a release of a dependency cannot change the page. The generator and the annotations are path packages, so they always come from the checkout. When their version changes, pub writes the new version into the lockfile during the build, and the build does not fail. The lockfile must work with the Dart version CI pins. Refresh it with that version:

```sh
dart pub upgrade
```

With a newer Dart, pub picks packages that CI cannot use. `_PUB_TEST_SDK_VERSION=3.14.0 dart pub upgrade` makes pub resolve for 3.14.0, the version CI uses, instead. That variable exists for pub's own tests, so check the result in CI.

## Limits

- `json_serializable` does not run here, so there is no `.g.dart` file.
- The `sources` list in `build.yaml` is not applied. A project whose `sources` misses a file fails in `build_runner` but not here.
- JavaScript has a smaller stack than the Dart VM. Very deep selections, or input types that refer to each other thousands of times, stop with a clear error that a real build may not give.
- Generation time grows with the number of operations times the size of the schema. Hundreds of operations on a schema with thousands of types can take longer than the page's time limit.
- The readable view is skipped above 400,000 characters. Copy and download always use the exact output.
- Some internal failures name Dart classes, which compiling renames. The page shows a general message for those.

## Requests from the browser

Tried in Chrome 159 only. Safari and Firefox were not tested.

| Case | What happens |
|---|---|
| `https` page to `http://localhost`, `127.0.0.1` or `[::1]` | Works from a page served on the same computer. From a public page, such as GitHub Pages, Chrome fails the request unless the visitor allows access to the local network. |
| `https` page to any other plain `http` address | Always blocked as mixed content. The page says so before it sends anything. |
| Server that does not allow other websites (CORS) | The browser hides the reason, so the page names CORS as the likely cause. |
| `Cookie`, `Host` and `Origin` headers | The browser leaves them out without an error. The page warns next to the header. |
| Redirect | Not followed, because the operation and custom headers would reach the second server. |

Headers go to a host from a share link or an example only after a question. The host stays marked while the address is edited, until the visitor answers "Send headers" or other work is opened.
