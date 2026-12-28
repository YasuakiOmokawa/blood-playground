module fn_in_data {
  type Rows = str -> int
  type Stmt = Check(Rows => bool) | Commit
  pure val program: List[Stmt] = [Check(r => r.get("a") > 0), Commit]
}
