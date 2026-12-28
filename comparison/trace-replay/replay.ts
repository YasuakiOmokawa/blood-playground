import { readdirSync, readFileSync } from "node:fs";

type Rm = "Working" | "Prepared" | "Committed" | "Aborted";
type Impl = { rm: Rm[]; tm: "Init" | "TmCommitted" | "TmAborted"; prepared: number[]; msgs: string[] };

const add = <T>(xs: T[], x: T) => (xs.includes(x) ? xs : [...xs, x]);
const setRm = (s: Impl, rm: number, v: Rm) => s.rm.map((old, i) => (i === rm - 1 ? v : old));
const wrongAbort = process.argv[3] === "wrong-abort";

const operations: Record<string, (s: Impl, rm: number) => Impl> = {
  tmCommit: (s) => ({ ...s, tm: "TmCommitted", msgs: add(s.msgs, "CommitMsg") }),
  tmAbort: (s) => ({ ...s, tm: "TmAborted", msgs: add(s.msgs, "AbortMsg") }),
  tmRcvPrepared: (s, rm) => ({ ...s, prepared: add(s.prepared, rm) }),
  rmPrepare: (s, rm) => ({ ...s, rm: setRm(s, rm, "Prepared"), msgs: add(s.msgs, `PreparedMsg(${rm})`) }),
  rmChooseToAbort: (s, rm) => ({ ...s, rm: setRm(s, rm, "Aborted") }),
  rmRcvCommitMsg: (s, rm) => ({ ...s, rm: setRm(s, rm, "Committed") }),
  rmRcvAbortMsg: (s, rm) => ({ ...s, rm: setRm(s, rm, wrongAbort ? "Committed" : "Aborted") }),
};

const int = (v: { "#bigint": string }) => Number(v["#bigint"]);
const message = (m: { tag: string; value: unknown }) => (m.tag === "PreparedMsg" ? `PreparedMsg(${int(m.value as { "#bigint": string })})` : m.tag);
const expected = (state: any): Impl => ({
  rm: [...state.rmState["#map"]].sort((a: any, b: any) => int(a[0]) - int(b[0])).map((pair: any) => pair[1].tag),
  tm: state.tmState.tag,
  prepared: state.tmPrepared["#set"].map(int),
  msgs: state.msgs["#set"].map(message),
});
const same = (a: Impl, b: Impl) =>
  a.rm.join() === b.rm.join() && a.tm === b.tm && [...a.prepared].sort().join() === [...b.prepared].sort().join() && [...a.msgs].sort().join() === [...b.msgs].sort().join();

const dir = process.argv[2];
let traces = 0;
let steps = 0;
let mismatches = 0;
for (const file of readdirSync(dir).filter((name) => name.endsWith(".itf.json"))) {
  const trace = JSON.parse(readFileSync(`${dir}/${file}`, "utf8"));
  let impl = expected(trace.states[0]);
  traces++;
  for (const state of trace.states.slice(1)) {
    const picked = state["mbt::nondetPicks"].rm;
    impl = operations[state["mbt::actionTaken"]](impl, picked.tag === "Some" ? int(picked.value) : 0);
    steps++;
    if (!same(impl, expected(state))) {
      mismatches++;
      break;
    }
  }
}
console.log(`${traces} traces, ${steps} steps, ${mismatches} traces where the implementation left the model`);
process.exitCode = mismatches === 0 ? 0 : 1;
