import { defaultOptions, list, namingSchemes, type Options, type ScalarOption } from './build-yaml.ts';
import type { Shared } from './types.ts';

/** Longer links get cut off by chat and mail programs. */
export const maxLinkLength = 32_000;

const maxContentBytes = 5 * 1024 * 1024;

/** The page draws each option and scalar as a form field; more than this freezes it. */
const maxScalars = 500;
export const maxFieldLength = 2000;

class WrongShape extends Error {}

function record(value: unknown): Record<string, unknown> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) throw new WrongShape();
  return value as Record<string, unknown>;
}

/** The value when it has the type of [fallback], and [fallback] when it is missing. */
function typed<T>(value: unknown, fallback: T): T {
  if (value === undefined) return fallback;
  if (typeof value !== typeof fallback) throw new WrongShape();
  return value as T;
}

const field = (value: unknown, fallback: string) => typed(value, fallback).slice(0, maxFieldLength);

function readScalar(value: unknown): ScalarOption {
  const from = record(value);
  return {
    graphqlType: field(from.graphqlType, ''),
    dartType: field(from.dartType, ''),
    imports: field(from.imports, ''),
    parserImport: field(from.parserImport, ''),
  };
}

function readOptions(value: unknown): Options {
  const from = value === undefined ? {} : record(value);
  const scalars = from.scalars ?? [];
  const namingScheme = typed(from.namingScheme, defaultOptions.namingScheme);
  if (!Array.isArray(scalars) || !namingSchemes.includes(namingScheme)) throw new WrongShape();
  return {
    fileName: field(from.fileName, defaultOptions.fileName),
    generateHelpers: typed(from.generateHelpers, defaultOptions.generateHelpers),
    generateQueries: typed(from.generateQueries, defaultOptions.generateQueries),
    optimizeDocumentNodes: typed(from.optimizeDocumentNodes, defaultOptions.optimizeDocumentNodes),
    convertEnumToString: typed(from.convertEnumToString, defaultOptions.convertEnumToString),
    appendTypeName: typed(from.appendTypeName, defaultOptions.appendTypeName),
    typeNameField: field(from.typeNameField, defaultOptions.typeNameField),
    namingScheme,
    ignoreForFile: field(from.ignoreForFile, defaultOptions.ignoreForFile),
    scalars: scalars.slice(0, maxScalars).map(readScalar),
  };
}

/**
 * Copies the fields a link may hold, by name, from data of any shape. Headers
 * and unknown fields cannot pass. Throws when a field has the wrong type.
 */
export function readShared(value: unknown): Shared {
  const from = record(value);
  return {
    schema: typed(from.schema, ''),
    operations: typed(from.operations, ''),
    fragments: typed(from.fragments, ''),
    options: readOptions(from.options),
    ...(from.variables === undefined ? {} : { variables: typed(from.variables, '') }),
    ...(from.endpoint === undefined ? {} : { endpoint: typed(from.endpoint, '') }),
  };
}

const shown = (text: string) => JSON.stringify(text.length > 60 ? `${text.slice(0, 60)}…` : text);
const one = (shape: RegExp) => (text: string) => !text.trim() || shape.test(text.trim());
const each = (shape: RegExp) => (text: string) => list(text).every((item) => shape.test(item));
const graphqlName = /^[_A-Za-z]\w*$/;
const dartType = /^[A-Za-z_$][\w$]*(\.[A-Za-z_$][\w$]*)?(<[\w$.<>?, ]*>)?\??$/;
const dartImport = /^(dart:\w+|package:\w+\/[\w\-./]*\w\.dart|[\w\-./]*\w\.dart)$/;

/**
 * Puts the default in place of each option value that does not have the shape
 * its option needs, and says which. Values from a link or from storage are
 * untrusted, and the generator writes these into the code, where a line break
 * or a quote could end a comment or a string.
 */
export function keepShaped(options: Options): { options: Options; refused: string[] } {
  const refused: string[] = [];
  const check = (label: string, value: string, fits: (text: string) => boolean, shape: string, fallback: string) => {
    if (fits(value)) return value;
    refused.push(`${label} was reset, because ${shown(value)} is not ${shape}.`);
    return fallback;
  };
  return {
    options: {
      ...options,
      fileName: check('The operations file name', options.fileName, one(/^\w+$/), 'made of letters, digits and _', defaultOptions.fileName),
      typeNameField: check('type_name_field', options.typeNameField, one(graphqlName), 'a GraphQL name', defaultOptions.typeNameField),
      ignoreForFile: check('ignore_for_file', options.ignoreForFile, each(/^(type=)?[A-Za-z_]\w*$/), 'a list of lint names', ''),
      scalars: options.scalars.map((scalar, index) => {
        const label = (key: string) => `${key} of scalar_mapping ${index + 1}`;
        return {
          graphqlType: check(label('graphql_type'), scalar.graphqlType, one(graphqlName), 'a GraphQL name', ''),
          dartType: check(label('dart_type'), scalar.dartType, one(dartType), 'a Dart type', ''),
          imports: check(label('imports'), scalar.imports, each(dartImport), 'a list of Dart imports', ''),
          parserImport: check(label('custom_parser_import'), scalar.parserImport, one(dartImport), 'a Dart import', ''),
        };
      }),
    },
    refused,
  };
}

/** The part of the address after `#`. Compare its length with [maxLinkLength]. */
export async function encodeShare(shared: Shared): Promise<string> {
  const json = new Blob([JSON.stringify(readShared(shared))]);
  const packed = await new Response(json.stream().pipeThrough(new CompressionStream('deflate-raw'))).arrayBuffer();
  const binary = Array.from(new Uint8Array(packed), (byte) => String.fromCharCode(byte)).join('');
  return `v1=${btoa(binary).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '')}`;
}

/** Reads a share link, or gives null when [hash] is not one. */
export async function decodeShare(hash: string): Promise<Shared | null> {
  const match = /^#?v(\d+)=(.*)$/s.exec(hash);
  if (!match) return null;
  if (match[1] !== '1') throw new Error('This link was made by another version of the playground and cannot be opened here.');

  let text: string | null;
  try {
    const packed = Uint8Array.from(atob(match[2].replaceAll('-', '+').replaceAll('_', '/')), (c) => c.charCodeAt(0));
    text = await unpack(packed);
    if (text !== null) return readShared(JSON.parse(text));
  } catch {
    throw new Error('This link is damaged or incomplete. Ask for it again, and copy the whole address.');
  }
  throw new Error('This link holds too much content to open safely.');
}

/** The unpacked text, or null once it grows over the limit. */
async function unpack(packed: Uint8Array<ArrayBuffer>): Promise<string | null> {
  const reader = new Blob([packed]).stream().pipeThrough(new DecompressionStream('deflate-raw')).getReader();
  const decoder = new TextDecoder('utf-8', { fatal: true });
  let text = '';
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) return text + decoder.decode();
    size += value.length;
    if (size > maxContentBytes) {
      reader.cancel().catch(() => {});
      return null;
    }
    text += decoder.decode(value, { stream: true });
  }
}
