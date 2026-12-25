---- MODULE Owners ----
EXTENDS Naturals, TLC
CONSTANT LockCompany

X == 1
C == 2
D == 3
Users == {X, C, D}

Writes == [
  transfer |-> (D :> "OWNER" @@ X :> "ADMIN"),
  promoteC |-> (C :> "OWNER"),
  leaveC   |-> (C :> "ABSENT"),
  leaveD   |-> (D :> "ABSENT")]

(* --algorithm owners
variables
  role = (X :> "OWNER" @@ C :> "ADMIN" @@ D :> "ADMIN"),
  rowLock = [u \in Users |-> "free"],
  companyLock = "free";

define
  Owners(r) == {u \in Users : r[u] = "OWNER"}
  After(tx) == Writes[tx] @@ role
  Allowed(tx) == IF tx \in {"transfer", "promoteC"}
                 THEN role[X] = "OWNER"
                 ELSE \A u \in DOMAIN Writes[tx] : role[u] # "ABSENT"
  KeepsAnOwner == Owners(role) # {}
end define;

process tx \in DOMAIN Writes
variable toLock = {};
begin
  Guard:
    if ~Allowed(self) then goto Done; end if;
  Lock:
    if LockCompany then
      await companyLock = "free";
      companyLock := self;
    else
      toLock := Owners(role);
    end if;
  LockRows:
    while toLock # {} do
      with u = CHOOSE u \in toLock : \A v \in toLock : u <= v do
        await rowLock[u] \in {"free", self};
        if role[u] # "ABSENT" then rowLock[u] := self; end if;
        toLock := toLock \ {u};
      end with;
    end while;
  Write:
    await \A u \in DOMAIN Writes[self] : rowLock[u] \in {"free", self};
    rowLock := [u \in Users |-> IF u \in DOMAIN Writes[self] THEN self ELSE rowLock[u]];
  Count:
    if Owners(After(self)) = {} then goto Release; end if;
  Commit:
    role := After(self);
  Release:
    rowLock := [u \in Users |-> IF rowLock[u] = self THEN "free" ELSE rowLock[u]];
    if companyLock = self then companyLock := "free"; end if;
end process;
end algorithm; *)
====
