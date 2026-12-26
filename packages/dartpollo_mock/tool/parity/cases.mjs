// Each case runs through graphql-js and through the Dart engine. Resolvers
// read plain JSON on both sides: {"$error": "text"} throws, and {"$args": true}
// returns the coerced arguments.

export const schemas = {
  zoo: `
    "A zoo"
    schema { query: Root mutation: Change subscription: Watch }

    directive @tag(name: String! = "none", list: [Int]) repeatable on FIELD | QUERY | FRAGMENT_SPREAD | INLINE_FRAGMENT | FRAGMENT_DEFINITION | VARIABLE_DEFINITION
    directive @once on FIELD

    scalar JSON @specifiedBy(url: "https://example.com/json")
    scalar Date

    interface Node { id: ID! }
    interface Animal implements Node {
      id: ID!
      name: String!
      friends(first: Int = 2): [Animal]
    }
    type Dog implements Animal & Node {
      id: ID!
      name: String!
      friends(first: Int = 2): [Animal]
      barks: Boolean!
      size(unit: Unit = METRE): Float
      owner: Person
      tags: [String!]
    }
    type Cat implements Animal & Node {
      id: ID!
      name: String!
      friends(first: Int = 2): [Animal]
      lives: Int!
      size(unit: Unit = FOOT): Int
      owner: Person!
      tags: [String]
    }
    type Person implements Node {
      id: ID!
      fullName: String
      pets: [Animal!]!
      strictPets: [Animal!]
      born: Date
      boss: Person
      strictBoss: Person!
    }
    type Rock { weight: Float }
    union Thing = Dog | Cat | Person
    union Solid = Rock

    enum Unit { METRE FOOT "Old" CUBIT @deprecated(reason: "Too old") }

    input Where {
      name: String
      unit: Unit = METRE
      ages: [Int!]
      nested: Where
      limit: Int! = 10
      matrix: [[Int]]
    }
    input Needed { id: ID!, note: String = "hi" }
    input Pick @oneOf { id: ID, name: String }

    type Root {
      dog: Dog
      cat: Cat!
      maybeCat: Cat
      animals: [Animal]
      things: [Thing!]
      node(id: ID!): Node
      rock: Rock
      solid: Solid
      people: [Person!]!
      maybePeople: [Person]
      int: Int
      float: Float
      string: String
      bool: Boolean
      id: ID
      unit: Unit
      units: [Unit!]
      json: JSON
      matrix: [[Int!]]
      fails: String
      mustWork: String!
      echo(
        int: Int
        float: Float
        string: String
        bool: Boolean
        id: ID
        unit: Unit
        json: JSON
        where: Where
        needed: Needed
        pick: Pick
        ints: [Int]
        strict: [Int!]!  = [1]
        deflt: String = "fallback"
        must: Int! = 3
      ): JSON
      required(a: Int!, b: [String!]!): JSON
      old: String @deprecated
      older(a: Int @deprecated(reason: "unused")): String @deprecated(reason: "Use \`string\`")
    }
    type Change { rename(id: ID!, name: String): Dog  setAge(age: Int!): Int  boom: Int! }
    type Watch { tick: Int  tock: Int }
    extend type Rock { colour: String }
    extend enum Unit { INCH }
  `,
  defaults: `
    interface Sized { size(unit: Int = 0): JSON }
    type Box implements Sized { size(unit: Int = 1): JSON }
    type Bag implements Sized { size(unit: Int = 2): JSON }
    type Jar implements Sized { size(unit: Int = 3, must: Int = 4): JSON }
    scalar JSON
    type Query { list: [Sized] }
  `,
  small: 'type Query { a: Int b: String self: Query list: [Query] arg(x: Int, y: String): String }',
};

const dog = { __typename: 'Dog', id: 1, name: 'Rex', barks: true, size: 1.5, tags: ['a', 'b'] };
const cat = { __typename: 'Cat', id: 'c2', name: 'Tom', lives: 9, size: 2, tags: ['x', null] };
const ann = { __typename: 'Person', id: 'p1', fullName: 'Ann', born: '2020-01-01' };
dog.friends = [cat, null];
dog.owner = ann;
cat.friends = [];
cat.owner = ann;
export const root = {
  dog, cat, maybeCat: { ...cat, lives: null },
  animals: [dog, cat, null],
  things: [dog, cat, ann],
  node: ann, rock: { weight: 3, colour: 'grey' }, solid: { __typename: 'Rock', weight: 1 },
  people: [{ ...ann, pets: [dog, cat], boss: { ...ann, strictBoss: null }, strictBoss: ann, strictPets: [dog, null] }],
  maybePeople: [ann, { id: null, fullName: 'No id' }, { ...ann, fullName: { $error: 'No name' } }],
  int: 5, float: 2.5, string: 'text', bool: false, id: 12, unit: 'FOOT', units: ['METRE', 'INCH'],
  json: { any: ['thing', 1, null, { deep: true }] }, matrix: [[1, 2], null, [3]],
  fails: { $error: 'It broke' }, mustWork: 'yes',
  echo: { $args: true }, required: { $args: true }, old: 'old', older: 'older',
  rename: { ...dog, name: 'Max' }, setAge: 4, boom: { $error: 'Boom' },
  a: 1, b: 'two', arg: { $args: true },
};
const with_ = (changes) => ({ ...root, ...changes });

export const cases = [];
const add = (group, query, extra = {}) =>
  cases.push({ group, schema: 'zoo', query, ...extra });
const each = (group, queries, extra) => queries.forEach((q) => add(group, q, extra));

each('fields and aliases', [
  '{ int }',
  '{ int float string bool id unit units json matrix }',
  '{ one: int two: int int }',
  '{ dog { id name } d: dog { name barks } }',
  '{ dog { name } dog { barks } }',
  '{ dog { a: name b: name name } }',
  '{ __typename }',
  '{ t: __typename dog { __typename owner { __typename } } }',
  '{ animals { __typename name } }',
  '{ rock { weight colour } }',
  'query Named { int }',
]);
each('fragments', [
  'query { dog { ...D } } fragment D on Dog { name barks }',
  'query { dog { ...D ...D } } fragment D on Dog { name }',
  'query { dog { ...A } } fragment A on Dog { name ...B } fragment B on Animal { id }',
  '{ animals { name ... on Dog { barks } ... on Cat { lives } } }',
  '{ animals { ...F } } fragment F on Animal { ... on Node { id } ... on Dog { size } }',
  '{ dog { ... { name } ... @include(if: true) { id } } }',
  '{ things { __typename ... on Animal { name } ... on Person { fullName } ... on Node { id } } }',
  '{ things { ... on Dog { size } ... on Cat { livesLeft: lives } } }',
  '{ node(id: 1) { id ... on Person { fullName } ... on Dog { name } } }',
  '{ dog { owner { ...P } } cat { owner { ...P } } } fragment P on Person { fullName }',
  '{ dog { friends { name ... on Cat { lives } } friends { ... on Cat { id } } } }',
]);
each('skip and include', [
  '{ int @skip(if: true) float }',
  '{ int @skip(if: false) float @include(if: false) }',
  '{ int @include(if: true) @skip(if: true) }',
  '{ int @include(if: false) @skip(if: false) }',
  '{ int int @skip(if: true) }',
  '{ dog { ...D @skip(if: true) name } } fragment D on Dog { barks }',
  '{ dog { ...D @skip(if: true) ...D } } fragment D on Dog { barks }',
  '{ dog { ... on Dog @include(if: false) { barks } id } }',
  '{ int @skip(if: true) }',
]);
for (const v of [true, false, null, undefined, 'yes', 1]) {
  add('skip and include', 'query($v: Boolean!) { int @skip(if: $v) float @include(if: $v) }', { variables: { v } });
  add('skip and include', 'query($v: Boolean = true) { int @skip(if: $v) string }', { variables: { v } });
}

const echo = (name, type, values) => {
  for (const v of values) add('variables', `query($v: ${type}) { echo(${name}: $v) }`, { variables: { v } });
  add('variables', `query($v: ${type}) { echo(${name}: $v) }`, type.endsWith('!') ? { variables: {} } : {});
};
echo('int', 'Int', [1, -1, 0, null, 1.0, 1.5, '1', true, 2147483647, 2147483648, -2147483649, [1], {}]);
echo('int', 'Int!', [1, null]);
echo('float', 'Float', [1, 1.5, '1.5', true, 1e50, null]);
echo('string', 'String', ['x', '', 1, true, ['a'], null, 'é✓😀']);
echo('bool', 'Boolean', [true, false, 0, 'true', null]);
echo('id', 'ID', ['x', 1, 1.5, true, null, '']);
echo('unit', 'Unit', ['METRE', 'INCH', 'metre', 'METER', 1, null, true]);
echo('json', 'JSON', [1, 'x', null, { a: [1, { b: null }] }, [], true]);
echo('ints', '[Int]', [[1, 2], [], 1, null, [null], [1, 'x'], [[1]], 'x']);
echo('ints', '[Int!]', [[1, 2], [1, null]]);
echo('strict', '[Int!]!', [[1], 1, [null], null]);
echo('where', 'Where', [
  {}, { name: 'x' }, { name: null }, { unit: 'FOOT' }, { unit: 'BAD' }, { ages: 1 }, { ages: [1, null] },
  { nested: { nested: { name: 'deep', limit: 1 } } }, { limit: null }, { matrix: [[1], 2, null] }, { matrix: 3 },
  { wrong: 1 }, { nam: 'x' }, { name: 1, unit: 2 }, 'text', [{}], { nested: { ages: ['a', 'b'] } },
]);
echo('needed', 'Needed', [{ id: 1 }, {}, { id: null }, { id: 'a', note: null }, { id: 'a', note: 'n' }]);
echo('pick', 'Pick', [{ id: 1 }, { name: 'n' }, {}, { id: 1, name: 'n' }, { id: null }, { id: 1, name: null }]);
each('variables', [
  'query($v: Int = 7) { echo(int: $v) }',
  'query($v: Int = null) { echo(int: $v) }',
  'query($v: Where = {name: "d", ages: 3}) { echo(where: $v) }',
  'query($v: String = "q") { echo(deflt: $v) }',
  'query($v: String) { echo(deflt: $v) }',
  'query($v: Int = 2) { echo(must: $v) }',
  'query($v: String) { echo(where: {name: $v}) }',
  'query($v: Unit) { echo(where: {unit: $v}) }',
  'query($v: Int) { echo(ints: [1, $v, 3]) }',
  'query($v: Int!) { echo(ints: [1, $v, 3]) }',
  'query($v: String) { echo(json: {a: $v, b: [$v]}) }',
  'query($v: ID!) { echo(pick: {id: $v}) }',
  'query($v: ID) { echo(pick: {id: $v}) }',
  'query($v: String) { v: int echo(string: $v) }',
]);
each('variables', [
  'query($v: Int = 7) { echo(int: $v) }',
  'query($v: Int = 2) { echo(must: $v) }',
  'query($v: String) { echo(deflt: $v) }',
  'query($v: String = "q") { echo(where: {name: $v}) }',
  'query($v: Int) { echo(ints: [1, $v, 3]) }',
], { variables: { v: null } });

for (const [name, values] of Object.entries({
  int: ['1', '-5', '1.5', '"1"', 'true', 'null', '2147483648', '[1]', 'METRE', '{}'],
  float: ['1', '1.5', '-1e3', '"1"', 'null'],
  string: ['"x"', '""', '1', 'X', '"""block\n  text"""', '"tab\\t quote\\" slash\\/ u\\u00e9"'],
  bool: ['true', 'false', '1', '"true"', 'TRUE'],
  id: ['"x"', '1', '1.5', 'true', 'x'],
  unit: ['METRE', 'INCH', 'INCHES', '"METRE"', '1', 'CUBIT'],
  json: ['1', '"x"', '{a: 1, b: [true, null, X], c: {d: 1.5}}', 'null', '[]'],
  ints: ['1', '[1, 2]', '[]', '[null]', '["a"]', '[[1]]', 'null'],
  strict: ['1', '[1]', '[null]', 'null'],
  where: ['{}', '{name: "x"}', '{name: null}', '{limit: null}', '{limit: 1, unit: FOOT}', '{nam: "x"}', '{unknown: 1}',
    '{ages: 1}', '{ages: [1, "2"]}', '{nested: {nested: {unit: BAD}}}', '1', '[{}]', '{matrix: [[1, null], 2]}'],
  needed: ['{id: 1}', '{}', '{id: null}', '{note: "x"}'],
  pick: ['{id: 1}', '{}', '{id: 1, name: "x"}', '{id: null}', '{bad: 1}'],
})) for (const v of values) add('literals', `{ echo(${name}: ${v}) }`);
each('literals', [
  '{ echo }', '{ required(a: 1, b: "x") }', '{ required(a: 1, b: ["x", "y"]) }', '{ required(a: 1) }',
  '{ required }', '{ required(a: null, b: []) }', '{ dog { size friends(first: 1) { name } } }',
]);

each('null propagation', [
  '{ maybeCat { name lives } int }',
  '{ dog { name } fails string }',
  '{ maybePeople { id fullName } }',
  '{ maybePeople { fullName } }',
  '{ people { fullName strictPets { name } } }',
  '{ people { boss { strictBoss { id } fullName } } }',
  '{ people { strictBoss { strictBoss { id } } } }',
  '{ people { pets { ... on Cat { tags } ... on Dog { tags } } } }',
]);
const changed = (group, query, changes) => add(group, query, { root: with_(changes) });
changed('null propagation', '{ int cat { name } string }', { cat: null });
changed('null propagation', '{ int mustWork }', { mustWork: null });
changed('null propagation', '{ int mustWork fails }', { mustWork: { $error: 'No' }, fails: { $error: 'Also no' } });
changed('null propagation', '{ fails mustWork }', { mustWork: { $error: 'No' } });
changed('null propagation', '{ matrix }', { matrix: [[1, null], [2], null] });
changed('null propagation', '{ units }', { units: ['METRE', null] });
changed('null propagation', '{ things { __typename } int }', { things: [dog, null] });
changed('null propagation', '{ people { id } }', { people: [ann, null] });
changed('null propagation', '{ people { pets { name } } }', { people: [{ ...ann, pets: [dog, { ...cat, name: null }] }] });
changed('null propagation', '{ animals { name } }', { animals: [{ ...dog, name: null }, cat, { ...cat, name: { $error: 'x' } }] });
changed('null propagation', '{ a: maybeCat { lives } b: maybeCat { name } }', {});

for (const [field, values] of Object.entries({
  int: ['5', 'x', '', 5.5, true, false, 3e9, 5.0, {}, [1]],
  float: ['2.5', 'x', '', true, 3, {}, [1]],
  string: [1, 1.5, true, {}, ['a'], ''],
  bool: [1, 0, 'true', {}, []],
  id: [1, 'x', 1.5, true, {}],
  unit: ['METRE', 'BAD', 1, {}],
  units: ['METRE', ['BAD', 'METRE'], {}],
  matrix: [[1], [[1, 'x']], 5],
  dog: [null, { name: 'Only name' }],
  animals: [[{ name: 'No type' }], [{ __typename: 'Rock' }], [{ __typename: 'Nope' }], [{ __typename: 'Node' }], {}, 'text'],
})) for (const v of values) {
  const sub = field === 'dog' ? ' { name }' : field === 'animals' ? ' { name }' : '';
  changed('output values', `{ ${field}${sub} }`, { [field]: v });
}

each('operations', [
  'query A { int } query B { float }',
  'mutation { rename(id: 1, name: "Max") { name } setAge(age: 4) }',
  'mutation { setAge(age: 1) boom }',
  'mutation M($id: ID!) { rename(id: $id) { id } }',
  '{ int } { float }',
  'query A { int } query A { float }',
  '{ int } query A { float }',
  'fragment F on Dog { name }',
  'type T { a: Int } query { int }',
  'query A { int } schema { query: A }',
  '',
  '   # only a comment\n',
]);
add('operations', 'query A { int } query B { float }', { operationName: 'B' });
add('operations', 'query A { int } query B { float }', { operationName: 'C' });
add('operations', 'query A { int }', { operationName: 'A' });
add('operations', 'mutation { a }', { schema: 'small' });
add('operations', 'subscription { a }', { schema: 'small' });

each('invalid operations', [
  '{ nope }', '{ dog { nam } }', '{ dog { barks { x } } }', '{ dog }', '{ animals }', '{ dog { owner } }',
  '{ animals { barks } }', '{ animals { lives size } }', '{ things { name } }', '{ things { id } }', '{ solid { weight } }',
  '{ int(a: 1) }', '{ echo(itn: 1) }', '{ echo(int: 1, int: 2) }', '{ echo(where: {name: "a", name: "b"}) }',
  '{ dog { ...Missing } }', '{ dog { ...C } } fragment C on Cat { lives }', '{ dog { ... on Cat { lives } } }',
  '{ dog { ... on Rock { weight } } }', '{ animals { ... on Rock { weight } } }', '{ solid { ... on Rock { weight } ... on Dog { name } } }',
  '{ dog { ... on Nope { name } } }', '{ dog { ... on Unit { name } } }', '{ dog { ...U } } fragment U on Unit { x }',
  '{ dog { ...U } } fragment U on Dgo { name }', '{ int } fragment Unused on Dog { name }',
  '{ dog { ...A } } fragment A on Dog { name ...B } fragment B on Dog { id ...A }',
  '{ dog { ...A } } fragment A on Dog { name ...A }', '{ dog { ...A } } fragment A on Dog { friends { ...A } }',
  '{ dog { ...A } } fragment A on Dog { name } fragment A on Dog { id }',
  'query($a: Int) { int }', 'query Q($a: Int) { int }', '{ echo(int: $a) }', 'query Q { echo(int: $a) }',
  'query($a: Int, $a: Int) { echo(int: $a) }', 'query($a: Nope) { echo(int: $a) }', 'query($a: Dog) { echo(int: $a) }',
  'query($a: [Dog!]!) { echo(json: $a) }', 'query($a: String) { echo(int: $a) }', 'query($a: Int) { required(a: $a, b: []) }',
  'query($a: Int = 1) { required(a: $a, b: []) }', 'query($a: Int = null) { required(a: $a, b: []) }',
  'query($a: [Int]) { echo(strict: $a) }', 'query($a: Int) { echo(ints: $a) }', 'query($a: [Int!]) { echo(ints: $a) }',
  'query($a: Int = "x") { echo(int: $a) }', 'query($a: Where = {nam: 1}) { echo(where: $a) }',
  'query($a: Int) { dog { ...F } } fragment F on Dog { friends(first: $a) { name } }',
  'query A { dog { ...F } } fragment F on Dog { friends(first: $a) { name } }',
  '{ int @nope }', '{ int @once @once }', '{ int @tag @tag(name: "x") }', 'query @once { int }', '{ int @skip }',
  '{ int @skip(if: 1) }', '{ int @include(when: true) }', '{ dog { ...D @once } } fragment D on Dog { name }',
  '{ int @tag(nme: "x") }', '{ int @deprecated }', 'query($a: Int @tag) { echo(int: $a) }',
  '{ x: int x: float }', '{ x: int x: int }', '{ dog { name: id name } }', '{ echo(int: 1) echo(int: 2) }',
  '{ echo(int: 1) echo }', '{ echo(int: 1, string: "a") echo(string: "a", int: 1) }',
  '{ dog { x: name } dog { x: id } }', '{ dog { owner { x: id } } dog { owner { x: fullName } } }',
  '{ animals { ... on Dog { x: barks } ... on Cat { x: lives } } }',
  '{ animals { ... on Dog { size } ... on Cat { size } } }',
  '{ animals { ... on Dog { x: name } ... on Cat { x: id } } }',
  '{ animals { ... on Dog { tags } ... on Cat { tags } } }',
  '{ animals { ... on Dog { o: owner { id } } ... on Cat { o: owner { id } } } }',
  '{ dog { ...A ...B } } fragment A on Dog { x: name } fragment B on Dog { x: id }',
  '{ dog { ...A } } fragment A on Dog { x: name x: id }',
  '{ echo(json: {a: 1, b: 2}) echo(json: {b: 2, a: 1}) }',
  '{ __schema { queryType } }', '{ __type { name } }', '{ dog { __schema { queryType { name } } } }',
  '{ __type(name: "Dog") { fields { type { fields { type { fields { name } } } } } } }',
  'query($p: Pick) { echo(pick: $p) }', 'mutation { nope }', 'mutation { rename { id } }',
  '{ dog { name ' , '{ dog { name } } }', '{ int: }', 'query Q(', '{ echo(int: ) }', '{ a b: }', 'hello', '{ int(}', '{ "x" }',
]);

each('introspection', [
  '{ __type(name: "Dog") { kind name description fields { name type { kind name ofType { kind name } } args { name defaultValue } } interfaces { name } } }',
  '{ __type(name: "Animal") { kind possibleTypes { name } interfaces { name } } }',
  '{ __type(name: "Thing") { kind possibleTypes { name } fields { name } } }',
  '{ __type(name: "Unit") { enumValues { name } all: enumValues(includeDeprecated: true) { name isDeprecated deprecationReason description } } }',
  '{ __type(name: "Where") { inputFields { name defaultValue type { name kind ofType { name } } } isOneOf } p: __type(name: "Pick") { isOneOf } }',
  '{ __type(name: "JSON") { kind specifiedByURL } __type2: __type(name: "Nope") { name } }',
  '{ __type(name: "Root") { fields { name } all: fields(includeDeprecated: true) { name isDeprecated deprecationReason args { name } every: args(includeDeprecated: true) { name isDeprecated deprecationReason } } } }',
  '{ __schema { description queryType { name } mutationType { name } subscriptionType { name } } }',
  '{ __type(name: "__Type") { name fields { name } } __typename }',
  'query($n: String!) { __type(name: $n) { name } }',
]);
add('introspection', 'query($n: String!) { __type(name: $n) { name __typename } }', { variables: { n: 'Cat' } });

const sized = (...names) => ({ list: names.map((n) => ({ __typename: n, size: { $args: true } })) });
for (const query of [
  '{ list { size } }',
  '{ list { ... on Sized { size } } }',
  '{ list { size(unit: 9) } }',
  'query($u: Int) { list { size(unit: $u) } }',
]) add('defaults of one field in several types', query, { schema: 'defaults', root: sized('Box', 'Bag', 'Jar', 'Box') });

each('invalid operations', [
  // The rest of an operation that goes too deep is still checked.
  '{ __schema { types { ...F } } } fragment F on __Type { fields { type { fields { type { fields { name } } } } } }',
  'query($n: Boolean) { __schema { types { fields { type { fields { type { fields(includeDeprecated: $n) { name } } } } } } } }',
  '{ __schema { types { fields { type { fields { type { fields { nope } } } } } } } }',
]);
each('locations', [
  '{ echo(string: "\\\\") nope }',
  '{ echo(string: "a\\\\b\\\\" int: "\\\\") nope }\n',
  '{ echo(string: "\\\\")\n  nope }',
  '{ echo(string: "\\\\") { x ',
  '{ echo(string: "\\\\") fails }',
  '{ echo(string: "\\\\u0041 \\u0041") }',
  '{ dog { ...on Cat { lives } } }',
  '{ dog { ...  on   Cat { lives } } }',
  '{ dog { ... # on Cat\n on Cat { lives } } }',
  '{ dog { ... C } } fragment C on Cat { lives }',
  '{ dog { ... , # ...C\n C } } fragment C on Cat { lives }',
  '{ int } fragment   Unused on Dog { name }',
  '{ int } fragment\nUnused on Dog { name }',
  '{ dog { ...  A } } fragment A on Dog { name ... A }',
  'query($ a: Int) { int }',
  'query($ a: Int) { echo(string: $ a) }',
  '{ int @ nope }',
  '{ int @ once @once }',
  '{ int @ skip }',
  'query($ v: Int!) { echo(int: $v) }',
]);
each('empty selections', [
  '{ }',
  '{ dog { } }',
  '{ dog { ... on Dog { } name } }',
  '{ dog { ...F } } fragment F on Dog { }',
  '{ animals { } }',
  '{ int { } }',
  '{ nope dog { } }',
  '{ nope { } }',
  '{ dog { name } dog { } }',
]);
