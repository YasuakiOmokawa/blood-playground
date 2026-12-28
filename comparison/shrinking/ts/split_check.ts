import * as fc from "fast-check";

const splitAmount = (total: number, heads: number[]) => {
  const all = heads.reduce((a, b) => a + b, 0);
  return heads.map((head) => Math.round((total * head) / all));
};
const sum = (xs: number[]) => xs.reduce((a, b) => a + b, 0);

console.log("例:", splitAmount(100, [1, 1]), splitAmount(100, [1, 1, 1]), sum(splitAmount(100, [1, 1, 1])));
console.log("最小:", splitAmount(1, [1, 1]), sum(splitAmount(1, [1, 1])));
console.log("大きい例:", splitAmount(58291, [4, 9, 2, 7, 5, 3]), sum(splitAmount(58291, [4, 9, 2, 7, 5, 3])));

try {
  await fc.assert(
    fc.property(
      fc.integer({ min: 0, max: 100_000 }),
      fc.array(fc.integer({ min: 1, max: 50 }), { minLength: 1, maxLength: 8 }),
      (total, heads) => sum(splitAmount(total, heads)) === total,
    ),
    { seed: 42 },
  );
  console.log("passed (unexpected)");
} catch (e) {
  console.log(String((e as Error).message).split("\n").slice(0, 4).join(" | "));
}
