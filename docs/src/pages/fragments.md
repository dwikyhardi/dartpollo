---
layout: ../layouts/DocsLayout.astro
title: Fragments
description: Reuse local, mapping-level, and global fragments while generating typed mixins and complete documents.
---

<header class="page-lead">

# Fragments

Reuse a group of selected fields across operations.

</header>

## Keep a fragment beside an operation

Put a fragment in the operation file when only that file uses it.

<span class="filename">lib/graphql/viewer.graphql</span>

```graphql
query Viewer {
  viewer {
    ...UserIdentity
  }
}

fragment UserIdentity on User {
  id
  login
}
```

The generated response class has the fields of the fragment. Dartpollo also generates a mixin named `<FragmentName>Mixin`, here `UserIdentityMixin`.

## Share fragments through globs

The fragments of the top-level `fragments_glob` are available to every mapping. The fragments of a mapping are available only to that mapping.

<span class="filename">build.yaml</span>

```yaml
options:
  fragments_glob: lib/graphql/common/*.fragment.graphql
  schema_mapping:
    - schema: schema.graphql
      queries_glob: lib/graphql/account/viewer.graphql
      fragments_glob: lib/graphql/account/fragments/*.graphql
```

Put fragments that fit only one schema in the mapping of that schema.

## Documents include nested fragments

If an operation references `UserIdentity`, and that fragment references `AvatarFields`, the `DocumentNode` of the operation contains both. It does not contain other fragments that the globs match.

<span class="filename">lib/graphql/common/user.fragment.graphql</span>

```graphql
fragment UserIdentity on User {
  id
  login
  ...AvatarFields
}

fragment AvatarFields on User {
  avatarUrl
}
```

## Resolve missing fragments

The fragment of a spread must be in one of these places:

1. the operation file
2. the mapping's `fragments_glob`
3. the top-level `fragments_glob`

The build target's `sources` must also include the fragment file. Otherwise the build stops with a `MissingFragmentException`, whose message begins with `Can't find the "FragmentName" in "ClassName"`.

Fragment-only files belong in `fragments_glob`, not in `queries_glob`. A `queries_glob` that matches no operation stops the build with a `MissingOperationException`.

Continue with [GraphQL features](../graphql-features/) for interfaces, unions and scalars. [Troubleshooting](../troubleshooting/) explains the error messages.
