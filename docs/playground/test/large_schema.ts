/** A schema about the size of GitHub's (1,500 types is roughly 2 MB). */
export function largeSchema(types: number): string {
  const parts = ['type Query { node0: Type0 find(filter: Input0): [Type0!]! }', 'scalar DateTime'];
  for (let i = 0; i < types; i++) {
    const next = (i + 1) % types;
    const fields = Array.from({ length: 16 }, (_, f) =>
      `  "Field ${f} of type ${i}, described the way public schemas describe their fields."\n  field${f}(first: Int = 10): ${f % 4 ? 'String!' : `Type${(i * 7 + f) % types}`}`);
    parts.push(
      `"""\nType number ${i}.\n"""\ntype Type${i} {\n  id: ID!\n  next: Type${next}\n${fields.join('\n')}\n}`,
      `enum Enum${i} { ONE TWO THREE }`,
      `input Input${i} { text: String kind: Enum${i} next: Input${next} }`,
    );
  }
  return parts.join('\n\n');
}
