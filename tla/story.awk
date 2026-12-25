function fields(text, into,   i, pair) {
  split("", into)
  while (match(text, /(transfer|promoteC|leaveC|leaveD) \|-> ("[A-Za-z]*"|\{[^}]*\})/)) {
    pair = substr(text, RSTART, RLENGTH)
    i = index(pair, " |-> ")
    into[substr(pair, 1, i - 1)] = substr(pair, i + 5)
    text = substr(text, RSTART + RLENGTH)
  }
}
function finish_state(   tx) {
  if (pc == "") return
  fields(pc, now_pc); fields(to_lock, now_lock)
  if (steps++) {
    for (tx in now_pc) if (now_pc[tx] != was_pc[tx] || now_lock[tx] != was_lock[tx]) {
      label = was_pc[tx]; gsub(/"/, "", label)
      printf "  %2d. [%s] %s%s\n", steps - 1, tx, label, (role != was_role ? "  X, C, D = " role : "")
    }
  }
  for (tx in now_pc) { was_pc[tx] = now_pc[tx]; was_lock[tx] = now_lock[tx] }
  was_role = role; pc = to_lock = role = ""
}
/^Error: (Invariant|Deadlock)|^Model checking completed/ { print "  " $0 }
/^State [0-9]+:/ { finish_state(); variable = ""; next }
/^$/ { variable = ""; next }
/^\/\\ / { variable = $2; sub(/^\/\\ [A-Za-z]+ = /, "") }
variable == "pc" { pc = pc " " $0 }
variable == "toLock" { to_lock = to_lock " " $0 }
variable == "role" { role = $0; gsub(/<<|>>|"/, "", role) }
END { finish_state() }
