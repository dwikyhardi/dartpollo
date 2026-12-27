# Developer guide consumer fixture

[Documentation](https://dwikyhardi.github.io/dartpollo/) · [Getting started](https://dwikyhardi.github.io/dartpollo/getting-started/)

This Dart package checks the examples on the website against the published `dartpollo_generator` `0.2.0`. It is outside the root pub workspace and has no path dependencies or overrides. The Dartpollo runtime is compiled separately, because `graphql` 5.2.x and `dartpollo` 0.2.0 need incompatible versions of the dedupe link.

Run from this directory:

```sh
dart pub get
dart run build_runner build
dart analyze --fatal-infos
dart run lib/main.dart
dart test
```

`main.dart` prints `octocat`. The tests cover the serialization of nested inputs and enums, and values that are absent, null or default. They also cover union types, unknown enum values, scalar round trips, query errors and requests through fake links. They do not call live endpoints. `lib/github.dart` is a separate example that calls the live GitHub API and needs `GITHUB_TOKEN`.

`build.yaml` turns off two known warnings in generated files, `must_be_immutable` and `unused_import`. The second comes from the global scalar imports. All other warnings stay on, in generated files and in your own. You can delete the generated files and the local lockfile. CI resolves the documented version constraints in a clean package.

## Documentation checks

Run from the repository root:

```sh
python3 -m unittest discover -s docs/scripts
python3 docs/scripts/check_quickstart.py
npm --prefix docs ci
npm --prefix docs run build
npm --prefix docs run check:links
```

`check_quickstart.py` extracts the five named files from Getting started into a temporary directory, installs the published dependencies, generates and analyzes the code, and checks the printed output. It then compiles the two documented clients, each with its own dependency resolution. It does not call their live endpoints. With `--local`, it uses the packages of this checkout instead of the published ones. The complete recipes that have an `example` tag must match their source files in this package. `check_links.py` checks local links, assets and fragments in built HTML.

On pull requests, CI runs these checks. It also generates the code of this package, analyzes it, checks its formatting and runs its tests. CI uses Dart 3.14.0, and this package declares 3.10 as its minimum SDK. Pub selects compatible transitive versions. Do not add overrides here to test unpublished packages. Use a separate package, as the next section shows.

## Test local packages

To test changes to Dartpollo, put a copy of the quickstart package next to your Dartpollo checkout. Replace its generator dependency and override the annotation package:

```yaml
dev_dependencies:
  build_runner: ^2.10.0
  dartpollo_generator:
    path: ../dartpollo/packages/dartpollo_generator
  json_serializable: ^6.11.0

dependency_overrides:
  dartpollo_annotation:
    path: ../dartpollo/packages/dartpollo_annotation
```

Keep the quickstart's regular dependencies and change the paths to match your checkout. With the override, pub uses the local annotation package even when its version is not published yet.

To use the Dartpollo runtime, add `dartpollo` as a regular path dependency on `../dartpollo/packages/dartpollo`. Set `generate_helpers: true` and leave `optimize_document_nodes` false. Do not add `graphql` 5.2.x to the same package, because their link dependencies conflict.

Then run `dart pub get`, generate the code again, and run the analyzer and the tests. The root workspace needs Dart `^3.12.1`.
