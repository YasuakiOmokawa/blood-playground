module model {
  import engine.* from "./engine"

  type User = Ann | Bob | Cy
  type Key = Team | Membership(User)
  type Row = TeamRow | Member | Admin
  type Op = Promote(User) | Leave(User)
  type Rule = | AnAdminRemains
  type Change = DropTeamLock | DropRecount | LockAdminRows
  type Rows = Key -> Option[Row]
  type T = Tx[Key, Row, Op, Change]

  pure val USERS = Set(Ann, Bob, Cy)
  pure val KEYS = [Team, Membership(Ann), Membership(Bob), Membership(Cy)]
  pure val OPS = USERS.map(user => Promote(user)).union(USERS.map(user => Leave(user)))
  pure val RULES: Set[Rule] = Set(AnAdminRemains)

  pure def contents(key: Key): Set[Option[Row]] = match key {
    | Team => Set(Some(TeamRow))
    | Membership(_) => Set(None, Some(Member), Some(Admin))
  }

  pure def holds(rule: Rule, r: Rows, resting: bool): bool = match rule {
    | AnAdminRemains => hasAdmin(r)
  }

  pure val versions: List[Version[Change, Rule]] = [
    version(Set(DropTeamLock), Set(AnAdminRemains)),
    version(Set(DropRecount), Set(AnAdminRemains)),
    version(Set(DropTeamLock, LockAdminRows), Set(AnAdminRemains)),
  ]

  pure def program(op: Op, t: T): T = match op {
    | Promote(target) => t.inOrder5(
        t1 => t1.check("team.ts:12 someone is an admin and the target is a member", r => hasAdmin(r) and r.get(Membership(target)) == Some(Member)),
        lockTeam,
        lockAdminRows,
        t1 => t1.update("team.ts:15 make the target an admin", (key, _) => key == Membership(target), _ => Admin),
        t1 => t1.commit()
      )
    | Leave(who) => t.inOrder6(
        t1 => t1.check("team.ts:22 the user is in the team", r => r.get(Membership(who)) != None),
        lockTeam,
        lockAdminRows,
        t1 => t1.delete("team.ts:25 remove the membership", (key, _) => key == Membership(who)),
        t1 => t1.when(not(t1.changed(DropRecount)), t2 => t2.check("team.ts:26 an admin remains", r => hasAdmin(r))),
        t1 => t1.commit()
      )
  }

  pure def lockTeam(t: T): T =
    t.when(not(t.changed(DropTeamLock)), t1 => t1.lock("team.ts:5 lock the team", NoKeyUpdate, (key, _) => key == Team))

  pure def lockAdminRows(t: T): T =
    t.when(t.changed(LockAdminRows), t1 => t1.lock("lock the admin rows", Update, (_, row) => row == Admin))

  pure def hasAdmin(r: Rows): bool = r.keys().exists(key => r.get(key) == Some(Admin))
}
