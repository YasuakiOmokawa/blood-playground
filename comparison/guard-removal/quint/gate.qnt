module Guards {
  type Guard = Nothing | AllPreparedBeforeCommit | WorkingBeforeAbort | InitBeforeAbortDecision
}

module TwoPhase {
  import Guards.*
  pure val N = 3
  pure val RM = 1.to(N)
  const without: Guard

  type RmState = Working | Prepared | Committed | Aborted
  type TmState = Init | TmCommitted | TmAborted
  type Message = PreparedMsg(int) | CommitMsg | AbortMsg

  var rmState: int -> RmState
  var tmState: TmState
  var tmPrepared: Set[int]
  var msgs: Set[Message]

  action init = all {
    rmState' = RM.mapBy(_ => Working),
    tmState' = Init,
    tmPrepared' = Set(),
    msgs' = Set(),
  }

  action tmRcvPrepared(rm: int): bool = all {
    tmState == Init,
    msgs.contains(PreparedMsg(rm)),
    tmPrepared' = tmPrepared.union(Set(rm)),
    rmState' = rmState,
    tmState' = tmState,
    msgs' = msgs,
  }

  action tmCommit = all {
    tmState == Init,
    without == AllPreparedBeforeCommit or tmPrepared == RM,
    tmState' = TmCommitted,
    msgs' = msgs.union(Set(CommitMsg)),
    rmState' = rmState,
    tmPrepared' = tmPrepared,
  }

  action tmAbort = all {
    tmState == Init or (without == InitBeforeAbortDecision and not(msgs.contains(AbortMsg))),
    tmState' = TmAborted,
    msgs' = msgs.union(Set(AbortMsg)),
    rmState' = rmState,
    tmPrepared' = tmPrepared,
  }

  action rmPrepare(rm: int): bool = all {
    rmState.get(rm) == Working,
    rmState' = rmState.set(rm, Prepared),
    msgs' = msgs.union(Set(PreparedMsg(rm))),
    tmState' = tmState,
    tmPrepared' = tmPrepared,
  }

  action rmChooseToAbort(rm: int): bool = all {
    rmState.get(rm) == Working or (without == WorkingBeforeAbort and rmState.get(rm) == Prepared),
    rmState' = rmState.set(rm, Aborted),
    tmState' = tmState,
    tmPrepared' = tmPrepared,
    msgs' = msgs,
  }

  action rmRcvCommitMsg(rm: int): bool = all {
    msgs.contains(CommitMsg),
    rmState' = rmState.set(rm, Committed),
    tmState' = tmState,
    tmPrepared' = tmPrepared,
    msgs' = msgs,
  }

  action rmRcvAbortMsg(rm: int): bool = all {
    msgs.contains(AbortMsg),
    rmState' = rmState.set(rm, Aborted),
    tmState' = tmState,
    tmPrepared' = tmPrepared,
    msgs' = msgs,
  }

  action step = any {
    tmCommit,
    tmAbort,
    all {
      nondet rm = RM.oneOf()
      any {
        tmRcvPrepared(rm),
        rmPrepare(rm),
        rmChooseToAbort(rm),
        rmRcvCommitMsg(rm),
        rmRcvAbortMsg(rm),
      },
    },
  }

  invariant consistent = RM.forall(a => RM.forall(b => not(rmState.get(a) == Aborted and rmState.get(b) == Committed)))
}

module Intact { import Guards.* import TwoPhase(without = Nothing).* }
module NoAllPreparedBeforeCommit { import Guards.* import TwoPhase(without = AllPreparedBeforeCommit).* }
module NoWorkingBeforeAbort { import Guards.* import TwoPhase(without = WorkingBeforeAbort).* }
module NoInitBeforeAbortDecision { import Guards.* import TwoPhase(without = InitBeforeAbortDecision).* }
