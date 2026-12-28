module fn_as_param {
  type Rows = str -> int
  pure def check(rows: Rows, holds: Rows => bool): bool = holds(rows)
  pure val ok = check(Map("a" -> 1), r => r.get("a") > 0)
}
