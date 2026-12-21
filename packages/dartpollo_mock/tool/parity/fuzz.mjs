// Random operations, about a third of them broken on purpose. The same count
// always gives the same operations.
import {
  getNamedType, isAbstractType, isCompositeType, isEnumType, isInputObjectType, isListType, isNonNullType,
  isRequiredArgument, isUnionType,
} from 'graphql';

export function fuzz(schema, count) {
  let state = 1234567;
  const random = () => {
    state = (state + 0x6d2b79f5) | 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  const chance = (p) => random() < p;
  const pick = (list) => list[Math.floor(random() * list.length)];

  return Array.from({ length: count }, () => {
    const broken = chance(0.35);
    const variables = {};
    const definitions = [];
    const fragments = [];
    const oops = (p) => broken && chance(p);

    function literal(type, depth = 0) {
      if (oops(0.08)) return pick(['1', '"x"', 'true', 'null', 'BAD', '[1]', '{a: 1}', '1.5']);
      if (isNonNullType(type)) return literal(type.ofType, depth);
      if (chance(0.08)) return 'null';
      if (isListType(type)) {
        return chance(0.2) ? literal(type.ofType, depth)
          : `[${Array.from({ length: Math.floor(random() * 3) }, () => literal(type.ofType, depth)).join(', ')}]`;
      }
      if (isEnumType(type)) return pick(type.getValues()).name;
      if (isInputObjectType(type)) {
        const fields = Object.values(type.getFields()).filter((f) => isNonNullType(f.type) || (depth < 2 && chance(0.3)));
        return `{${fields.map((f) => `${f.name}: ${literal(f.type, depth + 1)}`).join(', ')}}`;
      }
      return { Int: '3', Float: '1.25', String: '"s"', Boolean: 'true', ID: '"id1"' }[type.name] ?? '{any: [1]}';
    }
    function json(type, depth = 0) {
      if (oops(0.08)) return pick([1, 'x', true, null, [1], { a: 1 }, 1.5]);
      if (isNonNullType(type)) return json(type.ofType, depth);
      if (chance(0.08)) return null;
      if (isListType(type)) return Array.from({ length: Math.floor(random() * 3) }, () => json(type.ofType, depth));
      if (isEnumType(type)) return pick(type.getValues()).name;
      if (isInputObjectType(type)) {
        return Object.fromEntries(Object.values(type.getFields())
          .filter((f) => isNonNullType(f.type) || (depth < 2 && chance(0.3)))
          .map((f) => [f.name, json(f.type, depth + 1)]));
      }
      return { Int: 3, Float: 1.25, String: 's', Boolean: true, ID: 'id1' }[type.name] ?? { any: [1] };
    }
    function args(def) {
      const given = def.args.filter((a) => (isRequiredArgument(a) && !oops(0.2)) || chance(0.25));
      const parts = given.map((a) => {
        if (!chance(0.3)) return `${a.name}: ${literal(a.type)}`;
        const name = `v${definitions.length}`;
        const type = oops(0.1) ? pick(['Int', 'String', 'Where', 'Dog', '[ID!]']) : String(a.type);
        definitions.push(`$${name}: ${type}${!isNonNullType(a.type) && chance(0.3) ? ` = ${literal(a.type)}` : ''}`);
        if (!chance(0.15)) variables[name] = json(a.type);
        return `${a.name}: $${oops(0.05) ? 'other' : name}`;
      });
      if (oops(0.04)) parts.push('bogus: 1');
      return parts.length ? `(${parts.join(', ')})` : '';
    }
    const directive = () => chance(0.06) ? ` @${pick(['skip', 'include'])}(if: ${pick(['true', 'false'])})` : oops(0.02) ? ' @nope' : '';

    function selections(type, depth) {
      const names = isUnionType(type) ? [] : Object.keys(type.getFields());
      const parts = [];
      const size = 1 + Math.floor(random() * 4);
      for (let i = 0; i < size; i++) {
        if (depth > 0 && chance(isUnionType(type) ? 0.8 : 0.2)) {
          const options = isAbstractType(type) ? [...schema.getPossibleTypes(type)] : [type, ...type.getInterfaces()];
          const on = oops(0.1) ? schema.getType(pick(['Rock', 'Cat', 'Person', 'Unit'])) : pick(options);
          const body = isCompositeType(on) ? selections(on, depth - 1) : '{ x }';
          if (chance(0.5)) {
            const name = oops(0.1) && fragments.length ? 'F0' : `F${fragments.length}`;
            fragments.push('');
            fragments[fragments.length - 1] = `fragment ${name} on ${on.name} ${body}`;
            parts.push(`...${oops(0.05) ? 'Missing' : name}${directive()}`);
          } else parts.push(`... on ${on.name}${directive()} ${body}`);
          continue;
        }
        if (!names.length || chance(0.1)) { parts.push('__typename'); continue; }
        const name = oops(0.03) ? 'nme' : pick(names);
        const def = type.getFields()[name];
        const alias = chance(0.15) ? `${pick(['a', 'b', 'c'])}: ` : '';
        if (!def) { parts.push(alias + name); continue; }
        const named = getNamedType(def.type);
        const composite = isCompositeType(named);
        if (composite && depth <= 0) { parts.push('__typename'); continue; }
        parts.push(alias + name + args(def) + directive() + (composite && !oops(0.03) ? ` ${selections(named, depth - 1)}` : ''));
      }
      return `{ ${parts.join(' ')} }`;
    }
    const mutation = chance(0.1);
    const body = selections(mutation ? schema.getMutationType() : schema.getQueryType(), 4);
    const head = `${mutation ? 'mutation' : 'query'} Q${definitions.length ? `(${definitions.join(', ')})` : ''}`;
    return { group: 'fuzz', schema: 'zoo', query: [`${head} ${body}`, ...fragments].join('\n'), variables };
  });
}
