import 'dart:async';
import 'dart:convert';

import 'package:build/build.dart';
import 'package:crypto/crypto.dart';
import 'package:dart_style/dart_style.dart';
import 'package:dartpollo_annotation/schema/schema_options.dart';
import 'package:dartpollo_generator/generator/data/data.dart'
    show QueryDefinition;
import 'package:dartpollo_generator/generator/data/query_definition.dart'
    show QueryDefinition;
import 'package:dartpollo_generator/services/file_service.dart';
import 'package:glob/glob.dart';
import 'package:gql/ast.dart';
import 'package:pub_semver/pub_semver.dart' show Version;
import 'package:source_gen/source_gen.dart';

import 'generator.dart';
import 'generator/data/library_definition.dart';
import 'generator/errors.dart';
import 'generator/graphql_helpers.dart';
import 'generator/graphql_source.dart';
import 'generator/print_helpers.dart';
import 'optimization/batched_ast_processor.dart';
import 'optimization/streaming_file_processor.dart';
import 'transformer/add_typename_transformer.dart';

/// [GraphQLQueryBuilder] instance, to be used by `build_runner`.
GraphQLQueryBuilder graphQLQueryBuilder(BuilderOptions options) =>
    GraphQLQueryBuilder(options);

String _addGqlExtensionToPathIfNeeded(String path) {
  if (!path.endsWith('.graphql.dart')) {
    return path.replaceAll(RegExp(r'\.dart$'), '.graphql.dart');
  }
  return path;
}

/// Cached output with input hash for validation
class _CachedOutput {
  _CachedOutput({
    required this.inputHash,
    required this.result,
  });

  final String inputHash;
  final _SchemaProcessingResult result;
}

/// Result of processing a single schema mapping
class _SchemaProcessingResult {
  _SchemaProcessingResult({
    required this.outputFileId,
    required this.content,
    required this.libDefinition,
  });

  final AssetId outputFileId;
  final String content;
  final LibraryDefinition libDefinition;
}

/// Generate automatic output path when output is null
/// Takes queries_glob path, detects operation type, and creates output in __generated__ folder
String _generateAutoOutputPath(String queriesGlob) {
  final uri = Uri.parse(queriesGlob);
  final pathSegments = uri.pathSegments.toList();

  // Remove the last segment (filename) and go up one level
  if (pathSegments.isNotEmpty) {
    pathSegments.removeLast(); // Remove filename
    if (pathSegments.isNotEmpty) {
      pathSegments.removeLast(); // Go up one directory level
    }
  }

  // Add __generated__ folder (lib/ prefix is added automatically by build system)
  final outputSegments = ['__generated__'];

  // Extract filename from original queries_glob
  final originalFilename = FileService.extractBasename(
    uri.pathSegments.last,
  ).split('.').first;

  // Add .dart extension
  final outputFilename = '$originalFilename.dart';
  outputSegments.add(outputFilename);
  if (pathSegments.isNotEmpty) {
    pathSegments.removeAt(0);
  }
  outputSegments.insertAll(0, pathSegments);
  return outputSegments.join('/');
}

List<String> _builderOptionsToExpectedOutputs(BuilderOptions builderOptions) {
  final schemaMapping = GeneratorOptions.fromJson(
    builderOptions.config,
  ).schemaMapping;

  if (schemaMapping.isEmpty) {
    throw MissingBuildConfigurationException('schema_mapping');
  }

  return schemaMapping
      .map((s) {
        if (s.queriesGlob == null) {
          throw MissingBuildConfigurationException(
            'schema_mapping => queries_glob required',
          );
        }

        // Generate paths for all possible operation types since we detect at build time
        final operationTypes = ['query', 'mutation', 'subscription', 'model'];
        return operationTypes.map((operationType) {
          final outputPath = _generateAutoOutputPath(s.queriesGlob!);
          return _addGqlExtensionToPathIfNeeded(outputPath);
        }).toList();
      })
      .expand((e) => e)
      .toSet() // Remove duplicates
      .toList();
}

/// Main Dartpollo builder.
class GraphQLQueryBuilder implements SharedPartBuilder {
  /// Creates a builder from [BuilderOptions].
  GraphQLQueryBuilder(BuilderOptions builderOptions)
    : options = GeneratorOptions.fromJson(builderOptions.config),
      expectedOutputs = _builderOptionsToExpectedOutputs(builderOptions);

  /// This generator options, gathered from `build.yaml` file.
  final GeneratorOptions options;

  /// List FragmentDefinitionNode in fragments_glob.
  // List<FragmentDefinitionNode> fragmentsCommon = [];

  /// The generated output file.
  final List<String> expectedOutputs;

  /// Callback fired when the generator processes a [QueryDefinition].
  OnBuildQuery? onBuild;

  /// Cache for file contents to avoid redundant reads
  final Map<String, List<DocumentNode>> _fileCache = {};

  /// Cache for content hashes to track file changes
  final Map<String, String> _contentHashCache = {};

  /// Cache for generated outputs to avoid regeneration
  final Map<String, _CachedOutput> _outputCache = {};

  /// Batched AST processor for optimized transformations
  final BatchedASTProcessor _astProcessor = BatchedASTProcessor();

  /// Streaming file processor for large file handling
  final StreamingFileProcessor _streamingProcessor = StreamingFileProcessor();

  @override
  Map<String, List<String>> get buildExtensions => {
    r'$lib$': expectedOutputs,
  };

  /// Get comprehensive performance statistics from all optimization components
  Map<String, dynamic> getPerformanceStats() {
    return {
      'astProcessor': _astProcessor.getCacheStats(),
      'streamingProcessor': _streamingProcessor.getMemoryStats(),
      'cacheStats': {
        'fileCacheSize': _fileCache.length,
        'contentHashCacheSize': _contentHashCache.length,
        'outputCacheSize': _outputCache.length,
      },
      'timestamp': DateTime.now().toIso8601String(),
    };
  }

  /// Clear all caches and reset performance statistics
  void clearAllCaches() {
    _fileCache.clear();
    _contentHashCache.clear();
    _outputCache.clear();
    _astProcessor.clearCaches();
    _streamingProcessor.reset();
  }

  /// read asset files
  Future<List<DocumentNode>> readGraphQlFiles(
    BuildStep buildStep,
    String schema,
  ) {
    final schemaAssetStream = buildStep.findAssets(Glob(schema));

    return schemaAssetStream
        .asyncMap(
          (asset) async => parseGraphQL(
            await buildStep.readAsString(asset),
            url: asset.path,
          ),
        )
        .toList();
  }

  /// Compute content hash for a set of files matching a glob pattern
  Future<String> _computeContentHash(
    BuildStep buildStep,
    String globPattern,
  ) async {
    final assets = await buildStep.findAssets(Glob(globPattern)).toList();
    final contents = <String>[];

    for (final asset in assets) {
      final content = await buildStep.readAsString(asset);
      contents.add('${asset.path}:$content');
    }

    // Sort to ensure consistent hash regardless of file order
    contents.sort();
    final combinedContent = contents.join('|');
    final bytes = utf8.encode(combinedContent);
    final digest = sha256.convert(bytes);

    return digest.toString();
  }

  /// read asset files with caching and hash-based validation
  /// Uses streaming processing for large files automatically
  Future<List<DocumentNode>> readGraphQlFilesWithCache(
    BuildStep buildStep,
    String schema,
  ) async {
    // Compute current content hash
    final currentHash = await _computeContentHash(buildStep, schema);

    // Check if we have cached content and if hash matches
    if (_fileCache.containsKey(schema) &&
        _contentHashCache.containsKey(schema) &&
        _contentHashCache[schema] == currentHash) {
      return _fileCache[schema]!;
    }

    // Get asset IDs for the schema pattern
    final assetIds = await buildStep.findAssets(Glob(schema)).toList();

    // Always use regular parsing to preserve complete DocumentNode integrity.
    // Streaming/chunked parsing splits large files into multiple documents,
    // which breaks schema resolution (e.g., missing root types).
    List<DocumentNode> documents;
    if (assetIds.isNotEmpty) {
      documents = await Future.wait(
        assetIds.map(
          (asset) async => parseGraphQL(
            await buildStep.readAsString(asset),
            url: asset.path,
          ),
        ),
      );
    } else {
      documents = await readGraphQlFiles(buildStep, schema);
    }

    // Cache the results and hash
    _fileCache[schema] = documents;
    _contentHashCache[schema] = currentHash;

    return documents;
  }

  /// Process a single schema mapping
  Future<_SchemaProcessingResult> _processSchemaMapping(
    BuildStep buildStep,
    SchemaMap schemaMap,
    List<FragmentDefinitionNode> fragmentsCommon,
    GeneratorOptions copyOptions,
  ) async {
    // Compute combined input hash for output caching
    final inputHashes = <String>[];

    // Add schema hash
    if (schemaMap.schema != null) {
      inputHashes.add(await _computeContentHash(buildStep, schemaMap.schema!));
    }

    // Add queries hash
    if (schemaMap.queriesGlob != null) {
      inputHashes.add(
        await _computeContentHash(buildStep, schemaMap.queriesGlob!),
      );
    }

    // Add schema fragments hash
    if (schemaMap.fragmentsGlob != null) {
      inputHashes.add(
        await _computeContentHash(buildStep, schemaMap.fragmentsGlob!),
      );
    }

    // Add common fragments hash
    if (copyOptions.fragmentsGlob != null) {
      inputHashes.add(
        await _computeContentHash(buildStep, copyOptions.fragmentsGlob!),
      );
    }

    // Add options hash
    final optionsStr = '$copyOptions|$schemaMap';
    final optionsHash = sha256.convert(utf8.encode(optionsStr)).toString();
    inputHashes.add(optionsHash);

    // Combine all hashes
    final combinedHash = sha256
        .convert(utf8.encode(inputHashes.join('|')))
        .toString();
    final cacheKey = schemaMap.queriesGlob ?? 'unknown';

    // Check if we have cached output with same hash
    if (_outputCache.containsKey(cacheKey) &&
        _outputCache[cacheKey]!.inputHash == combinedHash) {
      return _outputCache[cacheKey]!.result;
    }
    var schemaCommonFragments = <FragmentDefinitionNode>[
      ...fragmentsCommon,
    ];
    final schemaFragmentsGlob = schemaMap.fragmentsGlob;
    if (schemaFragmentsGlob != null) {
      final schemaFragments =
          (await readGraphQlFilesWithCache(buildStep, schemaFragmentsGlob))
              .map((e) => e.definitions.whereType<FragmentDefinitionNode>())
              .expand((e) => e)
              .toList();

      if (schemaFragments.isEmpty) {
        throw MissingFilesException(schemaFragmentsGlob);
      }

      schemaCommonFragments.addAll(schemaFragments);
    }

    final queriesGlob = schemaMap.queriesGlob;
    final schema = schemaMap.schema;

    if (schema == null) {
      throw MissingBuildConfigurationException('schema_map => schema');
    }

    // Loop through all files in glob
    if (queriesGlob == null) {
      throw MissingBuildConfigurationException('schema_map => queries_glob');
    } else if (Glob(queriesGlob).matches(schema)) {
      throw const QueryGlobsSchemaException();
    }

    final gqlSchema = await readGraphQlFilesWithCache(buildStep, schema);

    if (gqlSchema.isEmpty) {
      throw MissingFilesException(schema);
    }

    // Read GraphQL documents once and reuse for both operation detection and processing
    var gqlDocs = await readGraphQlFilesWithCache(buildStep, queriesGlob);

    if (gqlDocs.isEmpty) {
      throw MissingFilesException(queriesGlob);
    }

    // Always auto-generate output path with operation type detection
    final output = _generateAutoOutputPath(queriesGlob);

    // Apply transformations using BatchedASTProcessor for optimal performance
    final transformers = <TransformingVisitor>[];
    if (schemaMap.appendTypeName) {
      transformers.add(
        AppendTypename(
          schemaMap.typeNameField,
          subscriptionType: rootTypeName(
            gqlSchema.first,
            OperationType.subscription,
          ),
        ),
      );
    }

    if (transformers.isNotEmpty) {
      // Use BatchedASTProcessor for all transformations including AppendTypename
      gqlDocs = await _astProcessor.processBatch(gqlDocs, transformers);
      schemaCommonFragments = await _astProcessor.processFragmentsBatch(
        schemaCommonFragments,
        transformers,
      );
    }

    final libDefinition = generateLibrary(
      _addGqlExtensionToPathIfNeeded(output),
      gqlDocs,
      copyOptions,
      schemaMap,
      schemaCommonFragments,
      gqlSchema.first,
    );

    final buffer = StringBuffer();

    final finalOutputPath = _addGqlExtensionToPathIfNeeded(output);
    final outputFileId = AssetId(
      buildStep.inputId.package,
      'lib/$finalOutputPath', // Add lib/ prefix for build system
    );

    writeLibraryDefinitionToBuffer(
      buffer,
      copyOptions.ignoreForFile,
      libDefinition,
      copyOptions,
    );

    // No forwarder logic needed - all files use .graphql.dart extension

    final result = _SchemaProcessingResult(
      outputFileId: outputFileId,
      content: buffer.toString(),
      libDefinition: libDefinition,
    );

    // Cache the result for future use
    _outputCache[cacheKey] = _CachedOutput(
      inputHash: combinedHash,
      result: result,
    );

    return result;
  }

  @override
  Future<void> build(BuildStep buildStep) async {
    final fragmentsCommon = <FragmentDefinitionNode>[];

    var copyOptions = options;
    if (copyOptions.convertEnumToString) {
      final copyMapping = copyOptions.schemaMapping
          .map(
            (e) => e.copyWith(
              convertEnumToString: copyOptions.convertEnumToString,
            ),
          )
          .toList();

      copyOptions = copyOptions.copyWith(
        schemaMapping: copyMapping,
      );
    }

    final fragmentsGlob = copyOptions.fragmentsGlob;
    if (fragmentsGlob != null) {
      final commonFragments =
          (await readGraphQlFilesWithCache(buildStep, fragmentsGlob))
              .map((e) => e.definitions.whereType<FragmentDefinitionNode>())
              .expand((e) => e)
              .toList();

      if (commonFragments.isEmpty) {
        throw MissingFilesException(fragmentsGlob);
      }

      fragmentsCommon.addAll(commonFragments);
    }

    // Process all schema mappings in parallel
    final futures = copyOptions.schemaMapping.map((schemaMap) {
      return _processSchemaMapping(
        buildStep,
        schemaMap,
        fragmentsCommon,
        copyOptions,
      );
    });

    final results = await Future.wait(futures);

    // Write all outputs
    for (final result in results) {
      if (onBuild != null) {
        onBuild!(result.libDefinition);
      }

      await buildStep.writeAsString(result.outputFileId, result.content);
      // No forwarder files to write
    }
  }

  @override
  bool get allowSyntaxErrors => throw UnimplementedError();

  @override
  String Function(String code, Version languageVersion) get formatOutput =>
      _defaultFormatOutput;
}

String _defaultFormatOutput(String code, Version languageVersion) =>
    DartFormatter(languageVersion: languageVersion).format(code);
