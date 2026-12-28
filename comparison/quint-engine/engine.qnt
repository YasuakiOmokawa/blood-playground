module engine {
  type Option[a] = Some(a) | None
  type Strength = KeyShare | Share | NoKeyUpdate | Update
  type Pace = Snapshot | Whole
  type Outcome = Done | Pauses | Waits | RolledBack

  type Session[k, r, o] = {
    op: Option[o],
    at: int,
    started: bool,
    todo: Set[k],
    writes: k -> Option[r],
    held: Set[(k, Strength)],
  }

  type Tx[k, r, o, c] = {
    me: Session[k, r, o],
    rows: k -> Option[r],
    order: List[k],
    around: Set[(k, Strength)],
    changes: Set[c],
    pace: Pace,
    acted: bool,
    stopped: bool,
    ended: bool,
    outcome: Outcome,
    told: List[(str, bool)],
  }

  type Version[c, u] = { changes: Set[c], breaks: Set[u] }

  pure def version(changes: Set[c], breaks: Set[u]): Version[c, u] = { changes: changes, breaks: breaks }

  pure def rank(strength: Strength): int = match strength {
    | KeyShare => 0
    | Share => 1
    | NoKeyUpdate => 2
    | Update => 3
  }

  pure def view(t: Tx[k, r, o, c]): k -> Option[r] =
    t.rows.keys().mapBy(key => if (t.me.writes.keys().contains(key)) t.me.writes.get(key) else t.rows.get(key))

  pure def changed(t: Tx[k, r, o, c], change: c): bool = t.changes.contains(change)

  pure def holdsAtLeast(me: Session[k, r, o], key: k, strength: Strength): bool =
    me.held.exists(lock => lock._1 == key and rank(lock._2) >= rank(strength))

  pure def refusedByOthers(t: Tx[k, r, o, c], key: k, strength: Strength): bool =
    t.around.exists(lock => lock._1 == key and rank(lock._2) >= 3 - rank(strength))

  pure def waitsForTurn(t: Tx[k, r, o, c]): bool = t.acted and t.pace != Whole

  pure def halted(t: Tx[k, r, o, c]): Tx[k, r, o, c] = { ...t, stopped: true }

  pure def done(t: Tx[k, r, o, c]): Tx[k, r, o, c] =
    { ...t, me: { ...t.me, at: t.me.at + 1, started: false, todo: Set() }, acted: true, outcome: Done }

  pure def touch(
    t: Tx[k, r, o, c], label: str, strength: Strength, writes: bool,
    matches: (k, r) => bool, becomes: r => Option[r]
  ): Tx[k, r, o, c] =
    if (waitsForTurn(t)) halted(t) else {
      val seen: k -> Option[r] = view(t)
      val fresh = not(t.me.started)
      val snapshot: Set[k] = seen.keys().filter(key => match seen.get(key) {
        | Some(row) => matches(key, row)
        | None => false
      })
      val begun: Tx[k, r, o, c] = if (fresh) { ...t, me: { ...t.me, started: true, todo: snapshot }, told: t.told.append((label, false)) }
                  else { ...t, told: t.told.append((label, true)) }
      if (fresh and t.pace == Snapshot and begun.me.todo.exists(key => not(holdsAtLeast(begun.me, key, strength))))
        { ...begun, stopped: true, outcome: Pauses }
      else {
        val locked: Tx[k, r, o, c] = begun.order.foldl(begun, (acc, key) =>
          if (acc.stopped or not(acc.me.todo.contains(key))) acc
          else match view(acc).get(key) {
            | None => { ...acc, me: { ...acc.me, todo: acc.me.todo.exclude(Set(key)) } }
            | Some(row) =>
              if (not(holdsAtLeast(acc.me, key, strength)) and refusedByOthers(acc, key, strength))
                { ...acc, stopped: true, outcome: Waits }
              else { ...acc, me: { ...acc.me,
                todo: acc.me.todo.exclude(Set(key)),
                held: if (holdsAtLeast(acc.me, key, strength)) acc.me.held else acc.me.held.union(Set((key, strength))),
                writes: if (writes and matches(key, row)) acc.me.writes.put(key, becomes(row)) else acc.me.writes,
              } }
          })
        if (locked.stopped) locked else done(locked)
      }
    }

  pure def check(t: Tx[k, r, o, c], label: str, holds: (k -> Option[r]) => bool): Tx[k, r, o, c] =
    if (waitsForTurn(t)) halted(t)
    else if (holds(view(t))) done({ ...t, told: t.told.append((label, false)) })
    else { ...t, stopped: true, outcome: RolledBack, told: t.told.append((label, false)) }

  pure def lock(t: Tx[k, r, o, c], label: str, strength: Strength, matches: (k, r) => bool): Tx[k, r, o, c] =
    touch(t, label, strength, false, matches, row => Some(row))

  pure def update(t: Tx[k, r, o, c], label: str, matches: (k, r) => bool, becomes: r => r): Tx[k, r, o, c] =
    touch(t, label, NoKeyUpdate, true, matches, row => Some(becomes(row)))

  pure def delete(t: Tx[k, r, o, c], label: str, matches: (k, r) => bool): Tx[k, r, o, c] =
    touch(t, label, Update, true, matches, row => None)

  pure def commit(t: Tx[k, r, o, c]): Tx[k, r, o, c] =
    if (waitsForTurn(t)) halted(t)
    else done({ ...t, rows: view(t), me: { ...t.me, writes: Map(), held: Set() }, told: t.told.append(("COMMIT", false)) })

  pure def when(t: Tx[k, r, o, c], present: bool, statement: Tx[k, r, o, c] => Tx[k, r, o, c]): Tx[k, r, o, c] =
    if (present) statement(t) else { ...t, me: { ...t.me, at: t.me.at + 1 } }

  pure def statementAt(t: Tx[k, r, o, c], index: int, statement: Tx[k, r, o, c] => Tx[k, r, o, c]): Tx[k, r, o, c] =
    if (t.stopped or t.me.at != index) t else statement(t)

  pure def endsAfter(t: Tx[k, r, o, c], statements: int): Tx[k, r, o, c] =
    { ...t, ended: not(t.stopped) and t.me.at == statements }

  pure def inOrder4(
    t: Tx[k, r, o, c],
    s0: Tx[k, r, o, c] => Tx[k, r, o, c], s1: Tx[k, r, o, c] => Tx[k, r, o, c],
    s2: Tx[k, r, o, c] => Tx[k, r, o, c], s3: Tx[k, r, o, c] => Tx[k, r, o, c]
  ): Tx[k, r, o, c] =
    t.statementAt(0, s0).statementAt(1, s1).statementAt(2, s2).statementAt(3, s3).endsAfter(4)

  pure def inOrder5(
    t: Tx[k, r, o, c],
    s0: Tx[k, r, o, c] => Tx[k, r, o, c], s1: Tx[k, r, o, c] => Tx[k, r, o, c], s2: Tx[k, r, o, c] => Tx[k, r, o, c],
    s3: Tx[k, r, o, c] => Tx[k, r, o, c], s4: Tx[k, r, o, c] => Tx[k, r, o, c]
  ): Tx[k, r, o, c] =
    t.statementAt(0, s0).statementAt(1, s1).statementAt(2, s2).statementAt(3, s3).statementAt(4, s4).endsAfter(5)

  pure def inOrder6(
    t: Tx[k, r, o, c],
    s0: Tx[k, r, o, c] => Tx[k, r, o, c], s1: Tx[k, r, o, c] => Tx[k, r, o, c], s2: Tx[k, r, o, c] => Tx[k, r, o, c],
    s3: Tx[k, r, o, c] => Tx[k, r, o, c], s4: Tx[k, r, o, c] => Tx[k, r, o, c], s5: Tx[k, r, o, c] => Tx[k, r, o, c]
  ): Tx[k, r, o, c] =
    t.statementAt(0, s0).statementAt(1, s1).statementAt(2, s2).statementAt(3, s3).statementAt(4, s4).statementAt(5, s5).endsAfter(6)
}
