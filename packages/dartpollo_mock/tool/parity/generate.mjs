import { writeFileSync } from 'node:fs';
import {
  buildSchema, execute, getIntrospectionQuery, graphqlSync, parse, specifiedRules, validate, version,

} from 'graphql';
import { cases, root, schemas } from './cases.mjs';
import { fuzz } from './fuzz.mjs';

const built = Object.fromEntries(
  Object.entries(schemas).map(([name, sdl]) => [name, buildSchema(sdl)]),
);
const isObject = (v) => typeof v === 'object' && v !== null;

function fieldResolver(source, args, _context, info) {
  const value = isObject(source) ? source[info.fieldName] : undefined;
  if (isObject(value) && '$error' in value) throw new Error(value.$error);
  if (isObject(value) && '$args' in value) return args;
  return value;
}

function run({ schema, query, variables, operationName, root: rootValue = root }) {
  let document;
  try {
    document = parse(query);
  } catch (error) {
    return { errors: [error.toJSON()], syntax: true };
  }
  const errors = validate(built[schema], document, specifiedRules);
  if (errors.length) return { errors: errors.map((e) => e.toJSON()) };
  const result = execute({
    schema: built[schema], document, rootValue, operationName,
    variableValues: variables, fieldResolver,
    typeResolver: (value) => (isObject(value) ? value.__typename : undefined),
  });
  return JSON.parse(JSON.stringify(result));
}

const args = process.argv.slice(2);
const count = args[0] === '--fuzz' ? Number(args[1]) : 0;
const target = args.at(-1);
const list = count ? fuzz(built.zoo, count) : cases;
const output = {
  graphqlJs: version,
  schemas,
  root,
  cases: list.map((item) => ({
    ...item,
    // JSON drops undefined, which is what "no value for this variable" means.
    expected: run({ ...item, variables: JSON.parse(JSON.stringify(item.variables ?? {})) }),
  })),
  introspection: Object.fromEntries(
    Object.keys(schemas).map((name) => [
      name,
      graphqlSync({
        schema: built[name],
        source: getIntrospectionQuery({ specifiedByUrl: true, directiveIsRepeatable: true, schemaDescription: true, inputValueDeprecation: true, oneOf: true }),
      }).data,
    ]),
  ),
};
writeFileSync(target, `${JSON.stringify(output, null, count ? 0 : 1)}\n`);
console.log(`${output.cases.length} cases from graphql-js ${version} written to ${target}`);
