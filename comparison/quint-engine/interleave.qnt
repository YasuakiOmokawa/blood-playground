module interleave {
  import engine.* from "./engine"
  import model.* from "./model"

  const VERSION: int
  const HALFWAY: int

  type Slot = Session[Key, Row, Op]

  pure val CHANGES: Set[Change] = if (VERSION == 0) Set() else versions[VERSION - 1].changes
  pure val WATCHED: Set[Rule] = if (VERSION == 0) RULES else versions[VERSION - 1].breaks

  var rows: Rows
  var slots: List[Slot]
  var leftOpen: bool

  pure val starts: Set[Rows] =
    KEYS.foldl(Set(Map()), (tables, key) => tuples(tables, contents(key)).map(((table, content)) => table.put(key, content)))
      .filter(table => RULES.forall(rule => holds(rule, table, true)))

  pure val idle: Slot = { op: None, at: 0, started: false, todo: Set(), writes: Map(), held: Set() }

  pure def fresh(op: Op): Slot = { ...idle, op: Some(op) }

  pure def insideTransaction(t: T): bool = t.ended and (t.me.held != Set() or t.me.writes != Map())

  pure def moved(before: Slot, t: T): bool =
    not((t.outcome == Waits or t.outcome == Pauses) and (t.pace == Whole or t.me == before))

  def advance(session: Slot, me: int, pace: Pace): T = {
    val t: T = {
      me: session, rows: rows, order: KEYS, changes: CHANGES, pace: pace,
      around: slots.indices().filter(other => other != me).map(other => slots[other].held).flatten(),
      acted: false, stopped: false, ended: false, outcome: Done, told: [],
    }
    match session.op {
      | Some(op) => program(op, t)
      | None => { ...t, stopped: true }
    }
  }

  def running: int = slots.indices().filter(index => slots[index] != idle).size()

  action land(me: int, t: T): bool = all {
    rows' = t.rows,
    slots' = if (me < 0) slots else slots.replaceAt(me, if (t.ended or t.outcome == RolledBack) idle else t.me),
    leftOpen' = insideTransaction(t),
  }

  action initWith(table: Rows): bool = all {
    rows' = table,
    slots' = range(0, HALFWAY).foldl([], (list, _) => list.append(idle)),
    leftOpen' = false,
  }

  action init = {
    nondet table = starts.oneOf()
    initWith(table)
  }

  action startWith(op: Op): bool = {
    val free = slots.indices().filter(index => slots[index] == idle)
    val me = free.fold(HALFWAY, (lowest, index) => if (index < lowest) index else lowest)
    val t = advance(fresh(op), me, Snapshot)
    all { free != Set(), moved(fresh(op), t), land(me, t) }
  }

  action visitWith(op: Op): bool = {
    val t = advance(fresh(op), -1, Whole)
    all { moved(fresh(op), t), t.rows != rows or insideTransaction(t), land(-1, t) }
  }

  action resumeWith(me: int): bool = {
    val t = advance(slots[me], me, Snapshot)
    all { slots[me] != idle, moved(slots[me], t), land(me, t) }
  }

  action step = any {
    {
      nondet op = OPS.oneOf()
      any { startWith(op), visitWith(op) }
    },
    {
      nondet me = slots.indices().oneOf()
      resumeWith(me)
    },
  }

  val kept = WATCHED.forall(rule => holds(rule, rows, running == 0))

  invariant everyOperationCommits = not(leftOpen)
  invariant watchedRulesAreKept = kept
}
