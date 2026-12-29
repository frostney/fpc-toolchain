# check.awk [-v word=4] [-v only=TEXT] [-v routines=N] [-v moves=N] DISASSEMBLY FRAMES: for the smoke row
# <host>:frameinfo, for x86_64 Linux programs or, with word=4, for i386 ones. Follows the stack pointer from the start
# of each routine to its first ret or to a change that it cannot follow, and compares the place of the caller's stack
# frame (CFA) and of each register that the routine saved, with a push or with a mov into its frame, with the rules of
# .debug_frame (readelf --debug-dump=frames-interp). The rule of a save with a mov may start later than the save, but
# not after the next instruction that names the register, as that one can change it. An instruction without a rule, or
# with a CFA that starts at another register than the stack or frame pointer, is wrong too. Prints the first wrong
# rule of each routine. Fails when a rule is wrong, or when fewer than <routines> (1000) routines or <moves> (20)
# saves with a mov were compared. With only=TEXT it takes the routines whose symbol has TEXT; else the program's are
# followed by those of the RTL. Left out are routines without rules of their own, for which readelf prints none: they
# are written in assembler, or leave the stack alone. FPC_TLSBLOCK_FIRST, written in assembler, moves the stack
# pointer itself.
function value(hex,   i, n) {
  n = 0
  hex = tolower(hex)
  sub(/^0x/, "", hex)
  for (i = 1; i <= length(hex); i++) n = n * 16 + index("0123456789abcdef", substr(hex, i, 1)) - 1
  return n
}
# the number before "(" or ",", with its sign
function offset(arg) {
  sub(/^\$/, "", arg); sub(/[(,].*/, "", arg)
  if (arg == "") return 0
  return arg ~ /^-/ ? -value(substr(arg, 2)) : value(arg)
}
# the place of a register's copy at arg, below the caller's stack frame
function slot(arg) {
  return (index(arg, "(%" sp ")") ? depth : base) - offset(arg)
}
# the state before the instruction is the one that the rules at its address are for
function check(address,   rule, r) {
  while (row < rows && place[row + 1] <= address) row++
  if (row == 0) { wrong("there is no rule"); return }
  split(cfa[row], rule, "+")
  if (!(rule[1] == sp && rule[2] == depth || rule[1] == bp && rule[2] == base)) wrong("the CFA is " cfa[row])
  for (r in kept) if (saved[row, r] != "c-" kept[r] && !(saved[row, r] == "u" && r in unused))
    wrong(r " is at " saved[row, r] " instead of c-" kept[r])
}
function wrong(text) {
  if (!bad) print name ", " where ": " text " (" depth " bytes on the stack)"
  bad = 1
}
function follow(   i, op, arg, r) {
  depth = word; base = -1; bad = 0; row = 0
  split("", kept)
  split("", used)
  split("", unused)
  for (i = first[start]; i in address_of && address_of[i] < stop; i++) {
    where = text_of[i]
    check(address_of[i])
    op = op_of[i]; arg = arg_of[i]
    if (op ~ /^push/) {
      depth += word
      r = substr(arg, 2)
      if ((r == bp || r in names) && !(r in kept)) kept[r] = depth
    } else if (op ~ /^pop/) {
      depth -= word
      delete kept[substr(arg, 2)]
    } else if (op ~ /^(sub|add)/ && arg ~ ("^\\$0x[0-9a-f]+,%" sp "$")) {
      if (length(arg) > 16) break
      depth += op ~ /^sub/ ? offset(arg) : -offset(arg)
    } else if (op == "lea" && arg ~ ("^-?0x[0-9a-f]+\\(%" sp "\\),%" sp "$")) depth -= offset(arg)
    else if (op == "mov" && arg == "%" sp ",%" bp) base = depth
    else if (op == "leave") { depth = base - word; delete kept[bp] }
    else if (op == "mov" && arg ~ ("^%(" list "),(-?0x[0-9a-f]+)?" frame "$")) {
      # the first instruction that names such a register saves it
      r = substr(arg, 2, 3)
      if (!(r in used)) {
        sub(/^[^,]*,/, "", arg)
        kept[r] = slot(arg)
        used[r] = unused[r] = 1
        moved++
        continue
      }
    } else if (op == "mov" && arg ~ ("^(-?0x[0-9a-f]+)?" frame ",%(" list ")$")) {
      r = substr(arg, length(arg) - 2)
      if (r in kept && kept[r] == slot(arg)) delete kept[r]
    } else if (op == "call" && word == 4 && arg_of[i + 1] ~ /^-0x[0-9a-f]+\(%esp\),%esp$/)
      i++  # the called routine removed its parameters
    else if (op ~ /^ret/ || op ~ /^jmp/ || arg ~ (",%" sp "$")) break
    for (r in names) if (arg ~ names[r]) {
      used[r] = 1
      delete unused[r]
    }
  }
  compared++
  if (bad) failed++
}
BEGIN {
  if (!word) word = 8
  if (!routines) routines = 1000
  if (!moves) moves = 20
  sp = word == 8 ? "rsp" : "esp"
  bp = word == 8 ? "rbp" : "ebp"
  frame = "\\(%(" sp "|" bp ")\\)"
  if (word == 8) {
    list = "rbx|r12|r13|r14|r15"
    names["rbx"] = "%([er]?bx|b[lh])"
    names["r12"] = "%r12"; names["r13"] = "%r13"; names["r14"] = "%r14"; names["r15"] = "%r15"
  } else {
    list = "ebx|esi|edi"
    names["ebx"] = "%(e?bx|b[lh])"; names["esi"] = "%e?si"; names["edi"] = "%e?di"
  }
}
FNR == 1 { file++ }
file == 1 && /^[0-9a-f]+ <.*>:$/ {
  if (only != "" ? !index($0, only) : /FPC_TLSBLOCK_FIRST/) {
    address = $1
    sub(/^0+/, "", address)
    skipped[value(address)] = 1
  }
}
file == 1 {
  if (split($0, part, "\t") >= 2 && part[1] ~ /^ *[0-9a-f]+:$/) {
    sub(/^ */, "", part[1]); sub(/:$/, "", part[1])
    n++
    address_of[n] = value(part[1])
    text_of[n] = part[1]
    op_of[n] = part[2]; sub(/ .*/, "", op_of[n])
    arg_of[n] = part[2]; sub(/^[^ ]* */, "", arg_of[n]); sub(/ .*/, "", arg_of[n])
    first[address_of[n]] = n
  }
  next
}
function finish() {
  if (rows > 0 && start in first && !(start in skipped)) follow()
  rows = 0
}
/ FDE / {
  finish()
  split($NF, range, /=|\.\./)
  name = "routine at " range[2]
  start = value(range[2]); stop = value(range[3])
  next
}
/ CIE/ { finish(); start = -1; next }
$1 == "LOC" { columns = NF; for (c = 2; c <= NF; c++) column[c] = $c; next }
length($1) == 2 * word && $1 ~ /^[0-9a-f]+$/ && NF > 1 && start >= 0 {
  rows++
  place[rows] = value($1)
  cfa[rows] = $2
  for (r in names) saved[rows, r] = "u"
  saved[rows, bp] = "u"
  for (c = 3; c <= columns; c++) saved[rows, column[c]] = $c
}
END {
  finish()
  print failed + 0 " of " compared + 0 " routines have a wrong rule, " moved + 0 " saves with a mov"
  exit failed > 0 || compared < routines || moved < moves
}
