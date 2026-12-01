# Patches

Applied in name order on `release_3_2_4-branch` at `82947b0d` (rc2 plus 8 commits). 0001 and 0002 come unchanged
from `fixes_3_2`; 0003 and 0004 are ours, the 3.2.4 ports of 3.3.1's patches 0146 and 0144.

| patch | upstream | why |
|---|---|---|
| 0001 | `d3f0905b` | A forked child of a threaded program can deadlock converting `TProcess.CurrentDirectory`. lwpt and GocciaScript's compliance runner set it. Unix only. |
| 0002 | `c118291b` | The same deadlock when the child opens `/dev/null` for `poNoConsole`, which lwpt's tests use. Unix only. |
| 0003 | none | At `-O2` an `Exit` taken before the function result moves to another register returned that register's stale value ([#24](https://github.com/frostney/fpc-toolchain/issues/24), FPC issue #41558). GocciaScript hit it with 3.3.1. All targets. |
| 0004 | none | On aarch64 and mips a nested `inline` routine, inlined into its parent, read the parent's stack-passed parameters from other slots of the frame ([#25](https://github.com/frostney/fpc-toolchain/issues/25)). GocciaScript hit it with 3.3.1. aarch64 and mips. |

0003 keeps the function result where an exit statement returns it from. `maybe_change_load_node_reg` (`hlcgobj.pas`)
moves a variable to another register when it is loaded, and `tcgassignmentnode.maybechangetemp` (`ncgld.pas`) moves
one to another temp. For the function result they did so only while `fc_exit` was clear in the flow control flags,
since an exit taken earlier returns the result from where it was. But the body of an inlined routine and the body of
a constructor (blocks with an exit label of their own, `tcgblocknode`) and a finally block (`tcgtryfinallynode`)
start with flags without the `fc_exit` of the exit statements before them. So given the result as a value parameter,
an inlined routine moved it to a new register, and an exit before it returned what that register held: on
x86_64-linux the caller's value in a callee-saved register, on i386 another stale value, at `-O2` and above
(`tests/test/tinlexit1.pp`). On i386 the program of FPC issue #41558 (`tinlexit2.pp`), an inline method called on
the result after an exit, returned a stale value instead of nil, with only the register variable switch on. And a
class constructor compiled without implicit exceptions, as the compiler itself is, moved `Self` for its inherited
call after its own `if self=nil then exit`, so when `NewInstance` returned nil it returned a parameter instead
(`tinlexit3.pp`, `-O2`, x86_64 and i386; trunk keeps `Self` in place there). `tprocinfo.exitgenerated` now records
that an exit statement of the procedure, or of a routine inlined into it, was generated, and stays set; the two
moves test it instead of `fc_exit`, for the function result and for an inlined function's result temp. The code is
the same as trunk's, and so is the change. Unlike trunk, 3.2.4 keeps no register variables in a procedure with
try..finally, so `tinlexit1.pp`'s finally case passes there either way, and it has no `noinline` directive, which
the tests leave out. Compiling the compiler's own 235 units at `-O2` changes 250 functions in 41 of them, all class
constructors, by 638 instructions in all: `Self` no longer moves after the nil check. Before the patch, 94 of the
628 class constructors a scan of the listings could follow returned on that path another register than the one the
nil check tested, such as `TAsmSymbol.Create`, which returned its `AList` parameter; with it, none of 549 does. The
smoke row `<target>:inlexit` (`SMOKE_INLEXIT`) runs the cases on x86_64 and i386.

0004 fixes how a nested routine inlined into its parent reads the parent's locals and parameters
(`tcgloadnode.generate_nested_access`, `compiler/ncgld.pas`). The nested routine reaches them through the parent's
frame pointer (a loadparentfp node) plus each variable's offset. Inlined into the parent, that node loaded the
current routine's frame pointer, and the offset was added to it whatever register the variable's location was based
on. On aarch64 and mips the frame pointer is sp, while the parameters passed on the stack are addressed from x29 or
fp, so the inlined code read other slots of the frame: with 3.2.4-rc2+2 on aarch64, the inlined routine of
[#25](https://github.com/frostney/fpc-toolchain/issues/25) read its parent's `Dest` and `Count` (at x29+16 and
x29+24) from the slots of `A3` and `A4` (sp+16 and sp+24), and `tests/test/tinlnest1.pp` stopped with runtime error
216 on aarch64, mips and mipsel. A variable of the current routine now takes its own location, as the routine's own
code does. The code is the same as trunk's, and so is the change. Compiling the compiler's own units at `-O2`
changes no x86_64 code; for aarch64 it changes 2 of 196 units, where reads of locals use sp directly instead of a
copy of it. The smoke row `<target>:nestinl` (`SMOKE_NESTINL`) runs the case on aarch64 and mips.

Not carried from `fixes_3_2` (checked with `git cherry` on 2026-10-22): `0c1734db` and `e44e2fd4` touch only
fcl-pdf, which nothing of ours uses; `f6b198e6` is an fcl-pdf example; `043a6603` is a test file; `0eeb544f` is
OS/2 only.

## Candidates

Compiler bugs from the GocciaScript bug hunt that also affect 3.2.4. The ones in the table below are not carried,
since none of our projects hits them. If one does, start from the trunk fix in `versions/3.3.1/patches/`.

[#24](https://github.com/frostney/fpc-toolchain/issues/24) (0003) is carried by the owner's decision of
2026-11-30. GocciaScript hit it with 3.3.1 (frostney/GocciaScript#2232), and 3.2.4 compiles the same program the
same wrong way. The wrong value comes back without a diagnostic and depends on unrelated code in the caller, and
the code it needs (an early `Exit`, an inlined call given the result) is common at `-O2`.

[#25](https://github.com/frostney/fpc-toolchain/issues/25) (0004) is carried by the owner's decision of
2026-12-01. GocciaScript hit it with 3.3.1 (frostney/GocciaScript#2353), and 3.2.4 compiles the same program the
same wrong way on aarch64 and mips. The wrong slot is read without a diagnostic, and the code it needs (a nested
`inline` routine that reads a parameter its parent got on the stack) compiles correctly on x86_64, so tests there
do not show it.

| bug | effect | switches | trunk fix |
|---|---|---|---|
| F03 | wrong code: shr/sar narrowing in the x86 peephole optimiser | -O1+ | 0011 |
| F09 | rejects valid code: constant propagation overflow | -O3, -O4, inline | 0017 |
| F13 | internal error and wrong code: Abs/Sqr/Sqrt constant type | -O3, -O4 | 0026 |
| F14 | internal error: constref Boolean (fixed in trunk by #39292, #40650) | all | draft |
| F34 | internal error: `(S*[]) = []` on large sets | -O1+ | 0043 |
| F36 | compile failure: `shr 31` / `shl n` assembler bounds | -O1+ | 0045 |
| F37 | rejects valid code: Swap of a signed constant | all | 0046 |
| F38 | wrong code: bitpacked all-ones store with a variable index | all | 0047 |
| F39 | false range error: `{$R-}` Inc/Dec under CONSTPROP with -Cr | -O3 -Cr | 0048 |

For 3.2.4 final, drop the patches the final contains (`git cherry`) and tag `3.2.4-b1`.
