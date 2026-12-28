# frames.awk DISASSEMBLY FRAMES: for the smoke row <host>:library on x86_64 Linux. The call that allocates a thread's
# variables is behind the routine's ret, and the jump behind the call leads back into the routine, whose stack frame is
# there all the time. So a debugger must find the same rules for the frame (the readelf output
# --debug-dump=frames-interp) at the call as where the jump leads. Fails when it does not, or without calls.
function pad(address) {
  while (length(address) < 16) address = "0" address
  return address
}
FNR == 1 { file++ }
file == 1 {
  count = split($0, part, "\t")
  split(part[3], code, " ")
  if (count == 3 && call != "") {
    calls++
    from[calls] = call
    to[calls] = pad(code[2])
    call = ""
  }
  if (code[1] ~ /^call/ && /FPC_TLSBLOCK_FIRST>/) {
    call = part[1]
    gsub(/[ :]/, "", call)
    call = pad(call)
  }
  next
}
/ FDE / {
  # "" makes them strings: awk takes 0000000000059e20 for a number
  split($NF, range, /=|\.\./)
  start = range[2] ""
  for (c = 1; c <= calls; c++) if (from[c] >= start && from[c] < range[3] "") routine[c] = start
  next
}
/ CIE/ { start = "" }
start != "" && length($1) == 16 && $1 ~ /^[0-9a-f]+$/ {
  address = $1 ""
  $1 = ""
  for (c = 1; c <= calls; c++)
    if (routine[c] == start) {
      if (address <= from[c]) call_rules[c] = $0
      if (address <= to[c]) back_rules[c] = $0
    }
}
END {
  for (c = 1; c <= calls; c++)
    if (call_rules[c] == "" || call_rules[c] != back_rules[c]) {
      bad++
      example = from[c] call_rules[c] ", " to[c] back_rules[c]
    }
  print calls + 0 " calls, " bad + 0 " with another frame " example
  exit !calls || bad
}
