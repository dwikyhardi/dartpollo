import type { Options } from './build-yaml.ts';

/** One request header row. Values are secrets: never put them in links, logs or errors. */
export interface Header {
  name: string;
  value: string;
  enabled: boolean;
}

/** The work a visitor edits. Headers are deliberately not part of it. */
export interface Work {
  schema: string;
  operations: string;
  fragments: string;
  options: Options;
  variables: string;
  endpoint: string;
  /**
   * Host that came from a share link or an example and that the visitor has not
   * confirmed. Headers must not be sent there without asking first. It stays
   * while the address is edited, so a corrected scheme or port still asks.
   */
  linkHost?: string;
}

/** What a share link may hold. `variables` and `endpoint` only when ticked. */
export type Shared = Pick<Work, 'schema' | 'operations' | 'fragments' | 'options'> &
  Partial<Pick<Work, 'variables' | 'endpoint'>>;

/** An operation as the generator sees it, ready to send. */
export interface Operation {
  name: string | null;
  type: 'query' | 'mutation' | 'subscription';
  text: string;
}

export interface GeneratorProblem {
  message: string;
  path: string | null;
  line: number | null;
  column: number | null;
  scalar: string | null;
}

/** The worker's answer to `{buildYaml, files}`. */
export interface GeneratorResult {
  outputs: { path: string; content: string; readable: string | null }[];
  operations: Operation[];
  error: GeneratorProblem | null;
}
