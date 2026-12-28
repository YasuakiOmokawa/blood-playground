type State = { rm: number[]; tm: number; prepared: number; sent: number; commit: boolean; abort: boolean };
type Step = { name: string; next: State };

const n = Number(process.argv[2]);
const commitWithoutAllPrepared = process.argv[3] === "bug";
const everyone = 2 ** n - 1;

const key = (s: State) => {
  let rm = 0;
  for (let r = 0; r < n; r++) rm = rm * 4 + s.rm[r];
  return ((rm * 2 ** n + s.prepared) * 2 ** n + s.sent) * 16 + s.tm * 4 + (s.commit ? 2 : 0) + (s.abort ? 1 : 0);
};
const withRm = (s: State, r: number, v: number) => s.rm.map((old, i) => (i === r ? v : old));

const steps = (s: State): Step[] => {
  const out: Step[] = [];
  if (s.tm === 0) {
    if (commitWithoutAllPrepared || s.prepared === everyone) out.push({ name: "TMCommit", next: { ...s, tm: 1, commit: true } });
    out.push({ name: "TMAbort", next: { ...s, tm: 2, abort: true } });
  }
  for (let r = 0; r < n; r++) {
    const bit = 2 ** r;
    if (s.tm === 0 && Math.floor(s.sent / bit) % 2 === 1)
      out.push({ name: `TMRcvPrepared(${r})`, next: { ...s, prepared: Math.floor(s.prepared / bit) % 2 === 1 ? s.prepared : s.prepared + bit } });
    if (s.rm[r] === 0) {
      out.push({ name: `RMPrepare(${r})`, next: { ...s, rm: withRm(s, r, 1), sent: s.sent + bit } });
      out.push({ name: `RMChooseToAbort(${r})`, next: { ...s, rm: withRm(s, r, 3) } });
    }
    if (s.commit) out.push({ name: `RMRcvCommitMsg(${r})`, next: { ...s, rm: withRm(s, r, 2) } });
    if (s.abort) out.push({ name: `RMRcvAbortMsg(${r})`, next: { ...s, rm: withRm(s, r, 3) } });
  }
  return out;
};
const broken = (s: State) => s.rm.includes(3) && s.rm.includes(2);

const init: State = { rm: Array(n).fill(0), tm: 0, prepared: 0, sent: 0, commit: false, abort: false };
const cameFrom = new Map<number, { from: number; by: string } | null>([[key(init), null]]);
let frontier: State[] = [init];
let depth = 1;
let edges = 0;
const traceTo = (k: number) => {
  const names: string[] = [];
  for (let at = cameFrom.get(k); at; at = cameFrom.get(at.from)) names.unshift(at.by);
  return names;
};
search: while (frontier.length > 0) {
  const nextFrontier: State[] = [];
  for (const s of frontier) {
    const from = key(s);
    for (const { name, next } of steps(s)) {
      edges++;
      const k = key(next);
      if (cameFrom.has(k)) continue;
      cameFrom.set(k, { from, by: name });
      if (broken(next)) {
        const names = traceTo(k);
        console.log(`violated: aborted-and-committed after ${names.length} steps: ${names.join(" -> ")}`);
        process.exitCode = 1;
        break search;
      }
      nextFrontier.push(next);
    }
  }
  frontier = nextFrontier;
  if (frontier.length > 0) depth++;
}
if (process.exitCode !== 1) console.log(`proved: ${cameFrom.size} distinct states, ${edges} edges, depth ${depth}`);
