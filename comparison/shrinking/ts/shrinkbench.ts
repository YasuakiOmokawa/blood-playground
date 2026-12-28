import * as fc from "fast-check";

const int = fc.integer({ min: 0, max: 1000 });
const ints = fc.array(int, { maxLength: 32 });
const lists = fc.array(fc.array(int, { maxLength: 16 }), { maxLength: 16 });
const pair = fc.tuple(fc.integer({ min: 0, max: 100 }), fc.integer({ min: 0, max: 100 }));
const distinct = (xs: number[]) => new Set(xs).size;

const subjects: Record<string, fc.IAsyncProperty<[unknown]> | fc.IProperty<[unknown]>> = {
  reverse: fc.property(ints, (xs) => xs.every((x, i) => x === xs[xs.length - 1 - i])) as never,
  lengthlist: fc.property(
    fc.integer({ min: 1, max: 100 }).chain((n) => fc.array(int, { minLength: n, maxLength: n })),
    (xs) => Math.max(...xs) < 900,
  ) as never,
  distinct: fc.property(ints, (xs) => distinct(xs) < 3) as never,
  nestedlists: fc.property(lists, (xss) => xss.reduce((total, xs) => total + xs.length, 0) <= 10) as never,
  diff_zero: fc.property(pair, ([x, y]) => x < 10 || x !== y) as never,
  diff_small: fc.property(pair, ([x, y]) => x < 10 || Math.abs(x - y) < 1 || Math.abs(x - y) > 4) as never,
  coupling: fc.property(
    fc.array(fc.integer({ min: 0, max: 10 }), { maxLength: 11 }).filter((xs) => xs.every((x) => x < xs.length)),
    (xs) => xs.every((j, i) => j === i || xs[j] !== i),
  ) as never,
  deletion: fc.property(
    fc.array(int, { minLength: 1, maxLength: 32 }).chain((xs) => fc.tuple(fc.constant(xs), fc.constantFrom(...xs))),
    ([xs, x]) => {
      const rest = [...xs];
      rest.splice(rest.indexOf(x), 1);
      return !rest.includes(x);
    },
  ) as never,
  large_union: fc.property(lists, (xss) => distinct(xss.flat()) < 5) as never,
};

const [subject, seeds] = [process.argv[2], Number(process.argv[3])];
for (let k = 1; k <= seeds; k++) {
  const seed = k * 7919000;
  let details!: fc.RunDetails<[unknown]>;
  await fc.assert(subjects[subject] as fc.IProperty<[unknown]>, {
    seed,
    numRuns: 1000,
    noDefaultPlugins: true,
    plugins: [() => ({ onAllRunsComplete(result: fc.RunDetails<[unknown]>) { details = result; } })],
  });
  if (details.failed) console.log([subject, k, "found", details.numShrinks, JSON.stringify(details.counterexample![0])].join("\t"));
  else console.log([subject, k, "notfound"].join("\t"));
}
