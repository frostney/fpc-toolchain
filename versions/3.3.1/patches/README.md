# Patches

Applied in name order on FPC `main` at `fa51767875` (2026-10-14). They fix the wrong-code, internal-error and RTL
bugs the GocciaScript compiler bug hunt found, carry the wasm32 work, and (0079) give a library or package the
global-dynamic TLS model that a compiler with section threadvars otherwise used only with `-Cg`. 0080-0113 are the
x86_64 code generation work of the November 2026 benchmark loop against gcc (register variables with exception
handling, loop and induction variable optimisations, inlining at -O3, the SLP vectoriser at -O4 with its `SLP`
optimizer switch, peephole rules), together with the wrong-code bugs it found in the base (constant propagation
inside an assignment, inline routines with try, procvars from inline routines, record promotion with exceptions,
x86 peephole aliasing, flags of float compares) and in its own work. The fixes are not restricted to a target. The
new optimisations were validated on x86_64 only, so they are compiled for x86_64 only, with two exceptions: 0091
makes Math's `IsNan` and `IsInfinite` for Double inline bit tests on every target whose Double is not word-swapped,
and 0111 moves 128-bit vector values (`OS_M128`) with `movaps`/`movups` on i386 too (the same bits as before).
Register variables with exception handling are also off on win64 (SEH) and in compilers built for psABI exception
handling (`-dpsabieh`, LLVM), whose unwinding they were not checked against.

0080 changes behaviour outside the optimiser: a program without a mode directive now inlines `inline` routines, as
`{$mode fpc}` already did. 0081 fixes a defect in the base peephole optimiser that the base itself never triggered
(tests/test/opt/tpeepalias1.pp passes there too) but the later register allocation did. 0110 is defensive since
0113, which gives the loads that the vectoriser copies their DFA index; before 0113, tests/test/opt/tslp1.pp failed
without it. Every other patch that fixes wrong code carries a test under `tests/test`. 0114-0115 fix anonymous
functions nested in anonymous functions of the main block or of initialization/finalization sections (gitlab
#40316) and anonymous functions in both sections of a unit. 0116-0118 complete 0080-0113 after review: SLP pointer
provenance, the target gating above, and loads that move before a loop only when nothing can tell (not past an
inline routine that writes them, a label, or a statement of the first iteration that can raise an exception first,
such as a division or a statement with overflow or range checks). 0119 lets the node DFA of 0103 finish: life sets
are computed in copies, never in a node's own set, so a variable that an `if` condition defines and an exception
handler reads no longer changes on every pass (a function result passed as an `out` parameter in a `try..finally`
hung the compiler at `-O2 -OoDFA`, `-O3` and `-O4`), and a set that grows is always seen as a change. The smoke
row `<target>:dfaexc` (`SMOKE_DFAEXC`) runs the case, and a repeat loop around it with an exit inside, on x86_64
and aarch64 Linux and macOS, each compile stopped after 300 s. 0120-0121 fix two x86 peephole bugs
of trunk itself: 0120 (`CMovMov2CMov` at `-O3`: a CMOV wrote its source register while
instructions before the MOV it replaced still used it; 0089 made it reachable in procedures with exception
handling) and 0121 (`LeaOp2Op` at `-O1` dropped the `@tpoff` relocation of a threadvar, which only the section
threadvars of this build reach). 0122 fixes 0107: a register that a branch placed out of line used first (the
counter of a loop in a raise or halt branch near the start of a routine, which a later loop uses again) had its
live range start in that code, after the routine's end, so the register allocator gave its register to other values
everywhere before (wrong code at `-O2` and above). 0219 fixes it once more, see
[Registers in a branch placed out of line](#registers-in-a-branch-placed-out-of-line). 0123 fixes trunk's internal x86 assembler: it took an
instruction's segment override only from `segprefix`, which `loadref` sets, and an optimisation that puts a reference
in place without it (MovLea2Add folds `mov %fs:B@tpoff,%edx; lea (%edx,%eax),%eax` into an `add`) lost the `%fs` of
a section threadvar, so adding two threadvars at `-O1` read the second at an absolute address (runtime error 216).
0124 is upstream's a7b0e8a265 (trunk #41970, after this base): when an incremental compile recompiles a used unit,
the symbol tables already loaded from `.ppu` files are dereferenced again instead of keeping pointers into the
freed old definitions, which made such a compile fail with "Compilation raised exception internally" or a type
error between unrelated types. The two test programs the upstream commit adds as built binaries are left out.
0125 is upstream's follow-up 82b9e12b93, which ignores those programs in the test directories. 0126 completes 0124
for class helpers: the alias procsym a class helper's implementation makes for each of its methods is not stored,
so it has no dereference data, and the second dereference 0124 runs stopped with internal error 200611031; such an
alias now only clears its list, which the helper's implementation dereference fills again
(`tests/tppu/reloadhelper`).
0127 makes the rest of that second dereference leave what one leaves: a generic constraint's interface list is
rebuilt instead of appended to, a copied enum, record or object def and an overriding indexed property keep their
counted reference to the shared symtable instead of taking another each time, and a class helper's alias gets each
method once (`tests/tppu/reloadcopy`).
0128 limits that second dereference to the defs and syms the table had when it got its dereference data: one the
first dereference added (the array type of a constant's data, such as `#$0100#$0101`) has none, and dereferencing
it stopped with internal error 200306067.
0129 narrows 0112's hoisting of loop-invariant loads (`-O4`, under `SLP`) to values loaded whole: ordinals,
floats, pointers, enumerations, class references, procedure variables, implicit-pointer object types (classes and
interfaces, COM, CORBA and dispatch) and SSE vectors. A field
that is an array or a record went into a temp of its declared size, and the loop then indexed the temp, so the
variable-length idiom (a last field declared `array[0..0]`, indexed past it) read the stack beyond the temp
(`tests/test/opt/tslp4.pp`). 0130 makes that test's record case fail on its own when only record fields are
moved again (it accumulated into the function result, a store that kept every load in the loop).
0131-0134 are for aarch64 only: the peephole optimizer turns a test of one bit (`tst`, or `and` plus `cmp`) and
a `b.eq` or `b.ne` into `tbz` or `tbnz`, which reach only -32768 to +32764 bytes, without knowing how far the
label is, so in a larger procedure the assembler refused one ("conditional branch out of range"). After the
optimizer, every conditional branch whose label in the same procedure can be out of its reach (`tbz` and `tbnz`
+-32 KiB; `cbz`, `cbnz` and `b.cond`, `b.al` included, +-1 MiB) becomes the opposite test over an unconditional
`b`, which reaches +-128 MiB (a `b.al` becomes a `b`). Each rewrite moves the code after it, so the pass repeats
until no branch can be out of reach (`tests/test/opt/ttbz1.pp`, `ttbz2.pp`). Distances are counted in bytes;
alignments no larger than the procedure's own are counted exactly, so with the default alignments a procedure
that assembles as it is stays unchanged. A larger alignment or inline `.lcomm` makes the count a range, and a
branch whose range reaches past its reach is rewritten. A procedure with a numeric pc-relative target in inline
assembler (`b.eq #8`) is left as it is. 0132-0134 correct and extend 0131, which counted instructions with a
margin, gave inline data no size and handled only `tbz` and `tbnz`.
0135-0138 fix the retry loop that upstream's 6c342d7e (FPC #41783, in this base) gave `DoFileLocking`
(`rtl/unix/sysutils.pp`): a lock that fails with `EAGAIN` is retried after `Sleep(1)` up to 30 times, and the loop
read `fpgeterrno` again after that `Sleep`. On Darwin, `nanosleep` returns 0 and leaves `errno` at `ETIMEDOUT`, so the
loop stopped after the first `Sleep`, before retrying, took the error for a system without working locks and kept the
handle: a file open with `fmShareExclusive` could be opened again in the same process with `fmShareDenyWrite` or
`fmShareExclusive`. The loop now keeps the `errno` of each `fpflock` call (`tests/test/units/classes/tfsharelock.pp`,
on Linux, Darwin, FreeBSD, OpenBSD and NetBSD; `tests/test/units/sysutils/tfile2.pp` failed on Darwin too). 0136-0138
limit that test to those targets and give each run a temporary file of its own, created with `O_EXCL`.
0139-0141 fix the Windows exception handling that upstream's 7a76e3ff (FPC #41950, in this base) gave the
exception object stack: a handler links an exception's entry before it unwinds, and an exception that escapes a
finally block during that unwind abandons it, so once that exception is caught the abandoned entry leaves the stack
and its object is freed unless it was acquired. An exception caught inside the finally block leaves the unwind to
go on. On i386-win32 (0139, `rtl/win32/seh32.inc`) that happened only when the replacement was caught at or beyond
the frame the replaced exception unwound to. Caught before it, the entry, which lives in the stack frame of the
handler that started the unwind, stayed on the stack after that frame was gone, and the next exception a handler
caught walked it: an access violation in `ReleaseAbandonedExceptions`, or a hang. The entry now records where its
unwind runs, as on win64: a catch above that point abandons the unwind, a catch inside the finally block leaves it
to go on. On win64 (0140, `rtl/win64/seh64.inc`, which aarch64-win64 shares) the outermost handler did not mark its
entry as unwinding at all, so an exception with no handler that a finally block replaced stayed on the stack and
was never freed (`tests/test/texcreplace1.pp`; it passes on x86_64-linux with and without these patches). 0141
adds the test's case of an exception caught further out than the abandoned unwind's handler.
0142 fixes how a call's result reaches the location its caller gave it, such as the result of an inlined function
that assigns the call to it (`tcgcallnode.handle_return_value`, `compiler/ncgcal.pas`). For a result the call left
in memory and a location in an MM register, it stored the register over the result instead of loading the result
into it, so the caller read whatever that register held. A float result is left in memory there when it comes back
in another kind of register than the one the compiler keeps its type in: in ST(0) on i386 compiled for SSE
(`{$fputype sse2}` and later for Double), in r0/r1 on arm with a VFP fputype and a soft-float ABI (EABI, not
`-CaEABIHF`; checked in the assembly). An inline function whose result is a call of another function, `Result :=
FloorD(T / 10)`, returned 0 or a stale value (`tests/test/tinlsse1.pp`, on i386 at `-O-` to `-O4`). x86_64 returns
Single and Double in xmm0 and aarch64 in d0 or s0, so neither reaches that copy. Upstream main still has it. 0143
makes that test exit 0 on an i386 CPU without SSE2, as `tw7161.pp` does.
0144 fixes how a nested routine inlined into its parent reads the parent's locals and parameters
(`tcgloadnode.generate_nested_access`, `compiler/ncgld.pas`). The nested routine reaches them through the parent's
frame pointer (a loadparentfp node) plus each variable's offset. Inlined into the parent, that node loaded the
current routine's frame pointer, and the offset was added to it whatever register the variable's location was based
on. On aarch64 and mips the frame pointer is sp, while the parameters passed on the stack are addressed from x29 or
fp, so the inlined code read other slots of the frame: on aarch64 a parameter at x29+16 was read from sp+16, on
mipsel from the saved fp and ra. A variable of the current routine now takes its own location, as the routine's own
code does (`tests/test/tinlnest1.pp`, one and two levels deep). arm, i386, x86_64, m68k, powerpc, powerpc64,
riscv32, riscv64, sparc, sparc64 and loongarch64 address such a parameter from their frame pointer or copy it into
the frame, so the inlined code read the right slot there; the x86_64 RTL assembles to the same code. In the aarch64
RTL only reads of locals change, which now use sp directly instead of a copy of it. FPC 3.2.4 and upstream main
have the same code, and 3.2.4 compiles the reproducer the same wrong way on aarch64 (with `{$inline on}`); 3.2.4
carries this change as its patch 0004. The smoke row `<target>:nestinl` (`SMOKE_NESTINL`) runs the case on aarch64
and mips.
0145 fixes trunk's x86 peephole rule OpTest/Or2Op (`PostPeepholeOptTestOr`, `compiler/x86/aoptx86.pas`), which
removes `test %y,%y` or `test $-1,%y` after an instruction that wrote `%y` and already set the zero flag for it. It
compared the two operands with `OpsEqual`, which takes a register's size from the register but compares a reference
without its size, so after `addl $1,-12(%rbp)` it also removed `testb $-1,-12(%rbp)`, and the branch tested the
32-bit sum instead of its low byte. MovAndTest2Test (`OptPass1Mov`) makes that `testb` from `mov`, `and $255` and
`test`, and `OptPass1Test` turns `$255` into `$-1`, so `Inc(I); if (I and 255) = 0` held only when `I` wrapped to 0:
at `-O1` for a local, at every level for a global or a field, on x86_64 and i386. The masks `$FF` and `$FFFF` did
it; other masks never became `test $-1`. The test now stays unless both instructions have the same size
(`tests/test/opt/ttestsize1.pp` at `-O1`, `ttestsize2.pp` at `-O4`). Upstream main has the same rule; FPC 3.2.4
compiles these cases correctly. The smoke row `<target>:testsize` (`SMOKE_TESTSIZE`) runs the case on x86_64
and i386.
0146 keeps the function result where an exit statement returns it from. `maybe_change_load_node_reg`
(`hlcgobj.pas`) moves a variable to another register when it is loaded, and `tcgassignmentnode.maybechangetemp`
(`ncgld.pas`) moves one to another temp. For the function result they did so only while `fc_exit` was clear in the
flow control flags, since an exit taken earlier returns the result from where it was. But the body of an inlined
routine (a block with an exit label of its own, `tcgblocknode`) and a finally block (`tcgtryfinallynode`) start
with flags without the `fc_exit` of the exit statements before them. So given the result as a value parameter, an
inlined routine moved it to a new register, in the open or in a finally block, and an exit before it returned what
that register held: the caller's value in a callee-saved register on x86_64 and i386, a stack slot never written
on x86_64-darwin (`-O2` and above, or the register variable switch on its own). `tprocinfo.exitgenerated` now
records that an exit statement of the procedure, or of a routine inlined into it, was generated, and stays set;
those two moves test it for the function result and for an inlined function's result temp, instead of `fc_exit`;
`maybechangetemp` did not test an inlined function's result temp in memory at all, and now leaves it in place too
(`tests/test/tinlexit1.pp`, and `tinlexit2.pp`, the program of FPC issue #41558, which is this defect). Compiling
the compiler's own 251 units changes 4 to 8 of them, by 4 or 5 instructions in all. Upstream main and FPC 3.2.4
have the same code, and 3.2.4 compiles `tinlexit1.pp`'s first case (without `noinline`, which it rejects there)
the same wrong way; 3.2.4 carries this change as its patch 0003. The smoke row `<target>:inlexit` (`SMOKE_INLEXIT`)
runs the cases on x86_64 and i386.
0147 makes `has_node_of_type` and `checktreenodetypes` (`compiler/nutils.pas`) take their `tnodetypeset` by
reference (`constref`). With `{$PACKSET 1}` that set of 77 node types has 10 bytes, and FPC 3.2.2 for aarch64 passes
a set of 9 to 15 bytes by value or by const in one register, so caller and callee kept only its first 8 bytes. ppc1,
which the 3.2.2 bootstrap builds, then read the bits of the node types 64 and up (`tempcreaten`, `temprefn`,
`tempdeleten` and later) from whatever the stack held. The dead code removal of `tblocknode.simplify` asks whether a
statement after an `exit`, `raise`, `break`, `continue` or `goto` creates or deletes a temp; answered no, it removed a
temp's creation and kept its uses, and ppc1 stopped with Internal error 200108231 (`optexcregvar.pas(399,7)`) on some
runs of the aarch64-linux cycle. The 3.2.2 bootstrap for aarch64-darwin passes these sets the same way, and both
return a set of 9 to 15 bytes in one register too. No other parameter or function result of an aarch64 compiler is a
set of 9 to 15 bytes (the other sets of that size are constants), and the compilers that 3.3.1 builds pass all ten
bytes. Building 3.2.4 is not affected: its compiler is built without `{$PACKSET 1}`, so the set has 32 bytes and goes
by reference.
0148-0151 let wasm32-wasip1 programs link C libraries through wasm-ld (`-Xe`), which the build ships with wasi-sdk's
sysroot (DESIGN.md). 0149 starts the heap of a WASI program or library at `__heap_base`, the first address after the
static data and the stack, instead of at the initial stack pointer. The two are the same address only when the stack
follows the data, as FPC's internal linker puts it; wasm-ld puts the stack first, so the heap of a program it linked
started below the data and overwrote it (hello world stopped with runtime error 103). `StackBottom` is now
`StackLength` below the initial stack pointer. 0148 makes the internal linker define `__heap_base`, at the initial
stack pointer, as the only symbol of a section `.wasm_heap` after `.bss`; it holds no data, so `MarkEmptySections`
disables it and `AfterUnusedSectionRemoval` enables it again. 0150 makes the external linker pass the library search
path (`-Fl`) to wasm-ld as `-L` and a `$linklib` as `-l<name>` (a leading `lib` dropped), or as its path for a `.a`
or `.o` file: it passed only object files, so a program had to name every library with `-k`. 0151 adds the RTL unit
`wasilibc` (wasip1 only). Used first in a program that links C, it links libc and compiler-rt's builtins, defines
every global symbol of the member `dlmalloc.c.obj` of wasi-libc's `libc.a` (the malloc family and its `__libc_` entry
points) on the FPC heap, runs the C constructors in its initialization and wasi-libc's exit handlers (`atexit`, the
flush of C's stdio) in its finalization. dlmalloc starts at `__heap_base` too and grows linear memory as the FPC heap
does, so with both in one module each overwrote the other's blocks. Blocks are aligned to 16 bytes, or more for
`posix_memalign` and `aligned_alloc`, and `realloc` stays in place while the FPC block has room; as in musl, a
request above `PTRDIFF_MAX` fails, `calloc` fails when count times size overflows, and an allocation the heap cannot
satisfy returns nil with `errno` `ENOMEM` instead of stopping the program with runtime error 203 (not under heaptrc,
`-gh`, whose `GetMem` does not check for a failed allocation). Calling `__wasm_call_ctors` also keeps wasm-ld from
wrapping every export in a function that runs the constructors before the RTL starts. The smoke row
`wasm32-wasip1:clib` (`SMOKE_CLIB`) runs such a program under wasmtime.
0152-0154 support `wasm32-wasip1` builds with native WebAssembly exceptions (`-CTwasmexceptions`, the standardized
`exnref` proposal). 0152 parses `-CT` in the compiler's first option pass (`compiler/options.pas`), alongside `-Ca`,
`-Cb`, `-Cf` and `-Cp`, so `FPC_WASM_EXNREF_EXCEPTIONS` is defined before `fpc.cfg` is read (both via plain `fpc`
and via `fpc-3.3.1`'s `-n @etc/fpc.cfg`) and `fpc.cfg` selects `units/wasm32-wasip1/exnref` with no second switch.
0153 restores `__stack_pointer` from the procedure's frame pointer at every native WebAssembly catch landing pad
(`try..except`, `try..finally`, `on`, and nested-exception guards, for both `exnref` and legacy exceptions): throwing
a native WebAssembly exception skips intervening callees' epilogues, and upstream FPC restored `__stack_pointer` only
at procedure exit, leaking linear stack space on every caught exception in a loop and leaving implicit `try..finally`
blocks with `localsize = 0` without a saved stack pointer (`compiler/wasm32/cpupi.pas`, `hlcgcpu.pas`,
`nwasmflw.pas`). 0154 records `+exception-handling` (both native modes) and `+reference-types` (`exnref`) in
`TWasmObjOutput`'s `target_features` custom section (`compiler/ogwasm.pas`), matching clang/wasi-sdk so `wasm-ld`
propagates them into linked modules for tools such as `wasm-opt`. The smoke row `wasm32-wasip1:wasmexn`
(`SMOKE_WASMEXN`) exercises cross-procedure raise/catch, `try..finally`, `__stack_pointer` restoration and C library
calls through `wasilibc` under wasmtime.
0155 replaces wholesale state-machine flattening in `wasm32` procedures with labels and re-enables `br_table` for their
`case` statements (`compiler/wasm32/aasmcpu.pas`, `cpupi.pas`, `nwasmset.pas`). Previously `nwasmset.pas` fell back to
a linear `if`/`else` compare chain whenever `pi_has_label` was set, and `cpupi.pas` (`resolve_labels_complex`) stripped
every `block`, `loop`, and `if` in the procedure into a single state-machine loop whose blocks bounced even forward
branches and fall-throughs back through the dispatch `br_table`. 0155 flattens only structured nodes that actually
contain a `goto` target at the same `try`-nesting level (leaving all other structured subtrees intact), handles
`br_table` in `ConvertBranchTargetNumbersToLabels` and `resolve_labels_via_state_machine`, lowers forward branches and
fall-throughs directly without touching the state variable, specializes 0-backward-target blocks to a forward block
cascade and 1-backward-target blocks (with no prefix jump crossing the loop header) to a direct loop with no state
variable or dispatch `br_table`, and fixes `resolve_labels_pass2` to write the resolved label depth to operand 1 (not
operand 0, the exception tag) of `a_catch`/`a_catch_ref`. The smoke row `wasm32-wasip1:wasmgoto` (`SMOKE_WASMGOTO`)
exercises all four lowering paths plus `try..except`/`try..finally` with `goto` and `br_table` under wasmtime.
0156 guards `TAoptBaseCpu.RegModifiedByInstruction` in `compiler/aarch64/aoptcpub.pas` against `nil` and
non-instruction `tai` nodes (`p1.typ <> ait_instruction`), matching `compiler/arm/aoptcpub.pas` and
`compiler/avr/aoptcpub.pas`. On AArch64 at `-O2` and above, `TARMAsmOptimizer.OptPass2Bitwise` matches an `and` +
`cmp ..., #0` pair and calls `GetNextInstruction(hp1, hp2)`, which can return `tai_marker(mark_NoLineInfoStart)` at
the end of a `try` block or a procedure with managed locals; passing that node to `RegModifiedByInstruction` cast
`tai_marker` to `taicpu` and raised `EAccessViolation` (`tests/test/opt/taoptbit.pp`, issue #55). The smoke row
`<target>:aoptbit` (`SMOKE_AOPTBIT`) runs the case on `aarch64-linux`, `aarch64-darwin` and `aarch64-win64` at `-O2`.
0157 makes `TAoptBaseCpu.RegModifiedByInstruction` in `compiler/aarch64/aoptcpub.pas` report a write of NZCV
(`NR_DEFAULTFLAGS`) by `cmp`, `cmn`, `tst`, `ccmp`, `ccmn`, `fcmp`, `fcmpe`, `fccmp`, `fccmpe`, `bl`, `blr` and every
instruction with the `S` postfix; it looked only at explicit operands, which never name NZCV. `OptPass2Bitwise`
(`compiler/armgen/aoptarm.pas`) checks `RegModifiedBetween(NR_DEFAULTFLAGS)` before it turns `and reg; ...; cmp reg,
#0; b.cond` into `tst` or `ands` and drops the `cmp`: from `-O3`, where the `cmp` may be several instructions later,
the branch then tested the flags of another comparison in between (`tests/test/opt/ta64flags1.pp`). `OptPass2TST`'s
TstBcTst2TstBc has the same check. With the flags tracked, the branch of `OptPass2Bitwise` that drops the `cmp` as
dead when the next instruction writes the flags asks `OverwritesFlags`, which leaves out instructions that also read
them (conditional ones, a condition operand as `ccmp`/`csel` or ARM's `it` have, `adc`, `sbc`, `ngc`, an explicit
flags operand; on ARM `rsc`, `rrx`, `mrs` and `vmrs`), and removes the `and` too only when it sets no flags. Since
`tst` or `ands` moves the flag write up to the `and`, the rewrite also requires that nothing between the `and` and the
`cmp` reads the flags, and TstBcAnd2AndsBc moves an `ands` up only when nothing in between sets the flags. These last
checks have no test, as no Pascal program tried reaches them; they only narrow when an optimisation applies. The smoke
row `<target>:a64flags` (`SMOKE_A64FLAGS`) runs the case on `aarch64-linux`, `aarch64-darwin` and `aarch64-win64` at
`-O3`.
0158 makes `thlcgwasm.prepare_stack_for_ref` in `compiler/wasm32/hlcgcpu.pas` accept a threadvar reference
(`addr_got_tls`) that has a base or index register: it pushes the address through `a_loadaddr_ref_stack`, which adds
the base, the scaled index and a negative offset to the TLS address (`global.get sym@GOT@TLS`), and a positive offset
stays the memarg offset of the load or store. Indexing a threadvar array with a variable puts the scaled index in the
base register, so on `wasm32-wasip1threads` such an access stopped the compiler with internal error 2022071406 at
every optimisation level (`tests/test/tthrvararr1.pp`, issue #54). The smoke row `wasm32-wasip1threads:tlsarr`
(`SMOKE_TLSARR`) compiles and links the case; it is not run, since wasmtime 49 dropped wasi-threads.
0159 makes `recordloopfindrefs` in `compiler/optloop.pas`, which record field promotion (`optimize_record_writes`, the
`FORLOOP` switch, on from `-O3`) runs over a while loop for each local record, walk each node once. It walked an if,
loop or try..except node's children itself, to count the inner ones one loop level deeper, and then returned
`fen_false`, so `foreachnodestatic` walked them again: each nested `else if` doubled the work, and a while loop around
29 such branches never finished compiling (reported for 3.3.1+11 and +12, seen with +14). It now returns
`fen_norecurse_*`, so each use of a field counts once (`tests/test/opt/trecpromo1.pp`), and also walks a for loop's
body (`t2`), which only the second walk reached; `ConvertForLoops` turns for loops into while loops before the pass
runs, so no for node reaches it today. The smoke row `<target>:recpromo` (`SMOKE_RECPROMO`) builds the case at `-O3`
on x86_64 and aarch64 Linux and macOS.
0160-0161 change what `cthreads` costs a Darwin program at start-up, in `rtl/darwin/pthread.inc`, which only
`cthreads` includes. 0160: the thread manager's start opened `libSystem.dylib` again by name, which searches dyld's
library paths, only to look up `pthread_setname_np`; that function is now looked up with `dlsym(RTLD_DEFAULT)` when
it is first called, and `LoadPthreads` opens nothing. 0161: the pthread functions were imports from libSystem, which
re-exports them from `libsystem_pthread`, one of the last of the libraries dyld searches for each; the 29 that
`cthreads` calls are now variables that `LoadPthreads` sets with `dlsym` on `libsystem_pthread`'s handle (`dlopen`
with `RTLD_NOLOAD`), falling back to `RTLD_DEFAULT`; one missing everywhere is named on standard error and stops the
program with runtime error 232, since the thread manager's start would call it through nil. A main executable that
makes every `dlsym` return nil (`DYLD_DLSYM_RESULT=null`) can therefore no longer use `cthreads`. The three it never
calls, like the `sem_*` functions, stay `external` declarations, which import nothing while nothing calls them;
`sched_yield` stays an import. On aarch64-darwin (macOS 26) the two take about 446,000 and 1.65 million instructions
off the start of a program linked with chained fixups that uses `cthreads`.
The smoke row `<target>:threadmgr` (`SMOKE_THREADMGR`) checks that `libsystem_pthread` is still loaded under the
path 0161 opens (a wrong path inside `cthreads` only makes the start slower, since the `RTLD_DEFAULT` fallback still
finds every function, so the row cannot see it), runs a thread with threadvars that names itself and reads the name
back, holds a critical section the main thread must fail to enter and waits for RTL events, and checks a wait that
must last until its timeout, on aarch64 and x86_64 macOS.
0162 makes `tcgcallnode.freeparas` in `compiler/ncgcal.pas` skip the parameters that `pushparas` skipped. From
`-O2`, UNUSEDPARA leaves out the `$parentfp` of a nested routine that never uses it (`can_skip_para_push`), so no
register is allocated for it, but `freeparas` still released that parameter's register after the call. On AArch64
that register is `x0`, which after the call holds the first part of the function result, so the register allocator
could hand `x0` to a new value while the result was still in it. On aarch64-darwin, storing the test's 12-byte
record, returned in `x0`/`w1`, to a stack slot whose offset is neither 8-byte aligned nor within `stur`'s reach took
`x0` for the slot's address: `add x0, sp, #off; str x0, [x0]` stored the address instead of the result
(`tests/test/opt/tunusedpara1.pp`, issue #62). aarch64-linux stores such a record in 4-byte pieces through copies of
the result registers, which keep `x0` in use, so no case tried there fails; the patch still removes the extra
release there. Other targets return this record in memory or keep `$parentfp` in another register than the result.
The smoke row `<target>:unusedpara` (`SMOKE_UNUSEDPARA`) runs the case on `aarch64-linux`, `aarch64-darwin` and
`aarch64-win64` at `-O2`.
0163 is upstream c277e9a7e2 ("create delete nodes for const temps as well to keep them alive"), and 0164 its test.
From `-O2`, CONSTS (`do_consttovar` in `compiler/optcse.pas`) loads the address of each threadvar a routine uses (in
PIC code, of each global), and on AArch64, SPARC and RISC-V of each global that is not a register variable, once into
a temp before the routine's body, and gave that temp no delete node. Nothing then kept its register live after the
temp's last use, so inside a loop the register allocator gave that register to another value and the next iteration
loaded through it. A while or repeat loop keeps its register temps live only when it synchronises them
(`sync_regvars`), which it does only with REGVAR on and in a routine without a label (for loops are while loops by
then). 3.3.1+14 and +15 crash with runtime error 216 at `-O2` and `-O4` on aarch64 Linux and macOS and on x86_64 and
i386 Linux (`tests/test/opt/tconsttemp1.pp`, issue #57): one routine has a label and a loop over two threadvars with
an inlined call, the other is compiled with NOREGVAR and indexes a typed constant array and a global array in a for
loop; each crashes on its own. The delete nodes go at the end of the routine, so the temps stay live through its whole
body. The smoke row `<target>:consttemp` (`SMOKE_CONSTTEMP`) runs the case on x86_64, i386 and aarch64 Linux and on
aarch64 and x86_64 macOS at `-O2`.
0165 quotes a single quote and a backslash in a path for a POSIX shell, in `compiler/cfileutl.pas` and
`compiler/cscript.pas`. `maybequoted` and `maybequoted_for_script` wrote a single quote inside a single-quoted Unix
string as `\'` and a backslash as `\\`, but a shell takes everything between single quotes literally, so `\'` ended
the quoted text. A single quote is now written as `'\''` and a backslash as itself. With a unit output directory such
as `O'Brien/`, the assembler pipe (`-ap`, which runs through `/bin/sh` and which macOS uses by default) stopped with a
shell syntax error, and `ppas.sh` (`-s`) wrote its object files under `O\Brien`. `UnixRequoteWithDoubleQuotes`, which
turns such a command line into the Windows-style quoting `ExecuteProcess` takes when the compiler starts the assembler
or the linker itself, now reads it as a shell does: literal text inside single quotes, a backslash escaping the next
character outside them, words split at unquoted blanks, and each word with quoted or escaped parts quoted again as a
whole. The `echo Linking` and `DoExitLink` lines of `ppas.sh` quote the file name too (issue #63). The compiler
testsuite chooses each test's output directory, so the smoke row `<host>:quotedpath` (`SMOKE_QUOTEDPATH`, a list of
hosts) builds a unit and a program into a directory named `it's quoted` by default, with `-ap` and with `-s` and its
`ppas.sh`, and runs the program, on x86_64 and aarch64 Linux and macOS.
0166 corrects the message of `EILSEQ` (92) in the Darwin errno table, `rtl/darwin/errnostr.inc`, from
`llegal byte sequence` to `Illegal byte sequence`, as the Linux, BSD, BeOS and Haiku tables and macOS's own
`strerror` spell it. `StrError` and `SysErrorMessage` return the table's text, so every Darwin target showed the
misspelling; macOS answers `EILSEQ` when a file is created on APFS under a name that is not valid UTF-8, which is
where GocciaScript printed it (issue #64). The other messages of the table keep FPC's wording, which differs from
macOS's `strerror` (`I/O error`, `Bad file number`) as the Linux table's does.
`tests/test/units/sysutils/tsyserrmsg1.pp` checks both functions on Darwin targets, and the smoke row
`<target>:errnostr` (`SMOKE_ERRNOSTR`) runs the same check on aarch64 and x86_64 macOS.
0171 makes `ExpandFileName` on WASI normalize a path from its first component (`rtl/inc/fexpand.inc`,
`rtl/wasicommon/sysutils.pp`). WASI defines `FPC_FEXPAND_DRIVES`, because a host can name a preopened directory
`C:/dir`, but most paths there have no drive and `DriveSeparator` is empty. `FExpand` nevertheless began after two
characters, as for a drive, so `/sub/../b.js` became `/sub.js`, `/a/../b.js` became `/a/b.js` and `/./b.js` stayed as
it was. It also took a base path of three characters, such as `/js`, for the root of a drive and joined a name to it
without a separator (`/jsm.js`). With the new `FPC_FEXPAND_OPTIONAL_DRIVE`, a path begins at its first character
unless its base path has a drive. The base path may be relative, as the current directory is when the host names a
directory `.`; it stays as it is, and a name whose `..` leads out of it is not normalized, since dropping the `..`
would name another file. The Dos unit's `FExpand`, which defines no drives on WASI, is unchanged.
`tests/test/units/sysutils/texpfnwasi1.pp` and the smoke row `wasm32-wasip1:wasipath` (`SMOKE_WASIPATH`) check it
(GocciaScript issue 3281).
0180 finds files in a directory that the host names with a drive, as `C:/dir` or `C:\dir`, which Wasmtime on Windows
does for `--dir C:\dir` (issue #85). `Setup_PreopenedDirs` (`rtl/wasicommon/system.pp`) kept `:/di` of `C:/dir`, which
no path matches, and it gave the current directory its drive twice. It now keeps `/dir`, also for a name with
backslashes, and drops a separator at the end of any name, below which nothing was found either. It clears the entries
it adds when its lists grow, which hold strings. A path that is resolved on a drive may be written with backslashes;
without a drive, a backslash inside a path is not converted, as it can be part of a name. `FExpand` compared a path's
second character with the empty `DriveSeparator`, so `C:/dir/x/../b` had no drive and was joined to the base path.
With `FPC_FEXPAND_OPTIONAL_DRIVE` one test, `HasDrive`, now decides that for a path and for its base path: a letter,
`:` and a separator. It takes `c:name` for a name, as in 0171, while opening a file still reads it as `name` on drive
C. `tests/test/units/sysutils/texpfnwasi1.pp` checks the paths, and the smoke row `wasm32-wasip1:wasidrive`
(`SMOKE_WASIDRIVE`) checks them too and reads a file below three such directories.

## Custom attributes

0167 backports upstream commit 774c9f87dc ([FPC !1745](https://gitlab.com/freepascal.org/fpc/source/-/merge_requests/1745)).
Generic types now carry their declaration's attributes into each specialization, including when a consumer
loads the generic from a compiled unit. The first specialization still determines which fields have RTTI.

**Rebuild your project and dependencies in a clean unit output directory** when switching between PPU
long versions 34 and 35. Neither compiler can load units built with the other format. Patch 0167 introduces
version 35 to store the attribute constructor call. The first published build with this change is 3.3.1+18.
Local builds that include 0167 use version 35 even when `fpc -iW` reports `3.3.1+0`.

0168 fixes internal error `200706094` when an attribute constructor takes a `QWord` above `High(Int64)`.
The compiler now writes the argument's bits directly, as it does for typed constants. The constructor and
the raw argument table both receive the full value.

`tcustomattr51` and `tcustomattr52` cover specialization across units. `tcustomattr53` checks the signed boundary,
the largest decimal literal and `High(QWord)`. The `<target>:attr` smoke check combines both fixes on a generic record.

## 64-bit products of 32-bit operands

0169 makes `taddnode.docompare` in `compiler/nadd.pas` compare the result type of a multiplication too. Where the CPU
multiplies 32 by 32 bits to 64 (aarch64, arm, i386 and others), `try_make_mul32to64` takes the extensions off the
operands of `Int64(A) * B`, which then has the same operands as `LongInt(A * B)`, and the two nodes compared equal.
From `-O2`, CSE used one product for both, and from `-O3` strength reduction kept one temp for both. On aarch64
`Int64(A) * B + LongInt(A * B)` became twice the 64-bit product, or the assembler refused the instruction
(`add x0,w0,w0,sxtw`, `add w1,x23,#2`); on arm the compiler stopped with internal error 2005090901; on i386 it
stopped at an `adc` without a second operand. An array index on aarch64 is such a 64-bit product, so there
`Bytes[I * 6]` beside `I * 6 + 2` in a loop was enough. x86_64 keeps the extensions and was not affected (issue #77).

0170 makes strength reduction (`compiler/optloop.pas`) convert the start value of the loop counter to the type of the
product before it multiplies. For `Int64(I) * 100000` it multiplied in 32 bits on i386 and arm, so a loop that starts
at 100000 started its product at 1410065408 instead of 10000000000 at `-O3` (issue #78). Where the start value and the
factor are both constant, the compiler now computes the first product with wrapping arithmetic. It was folded like a
constant expression of the source, which refused a loop such as `for I := 2 to N` with
`I * QWord(10000000000000000000)` in its body with `Overflow in arithmetic operation` (issue #81).

`tests/test/opt/tmul32to64cse1.pp` covers both, and the smoke row `<target>:mul32to64` (`SMOKE_MUL32TO64`) runs the
same checks at `-O3` on aarch64 Linux, macOS and Windows, arm Linux, and i386 Linux and Windows.

## Strength reduction of for loops

From `-O3`, `dostrengthreductiontest` in `compiler/optloop.pas` replaces `I * M` and `A[I]` in a `for` loop by a value
that steps with the counter, and on x86_64 `A[X + I]` too (patch 0104).

0172 puts the start value of the loop in a temp before it computes the first product. The product had a copy of the
start expression, which the loop then evaluated a second time: `for I := Next to N` called `Next` twice and ran from
the second result (issue #79). The two array cases of the routine already used a temp.

0173 leaves an array index alone where range checks are on, a product where overflow checks are on, and `A[X + I]`
where either is, since the steps are not checked. Under `{$R+}` a loop over a static array whose element size is not a
power of two read past the end, and under `{$Q+}` a product wrapped without an error. The first product was checked: a
loop that never runs, or one with a `continue`, whose product starts one step early, could stop with runtime error 215
for a value it never uses. `A[X + I]` had only the range test. The nodes that the routine creates, and the loop
itself, now take the switches of what they replace, not those at the end of the routine (issue #80).

0174 makes `is_loop_invariant` accept only a local, or a value or const parameter, whose address is not taken and that
no other routine uses, the rule `A[X + I]` already had, and no array element. DFA records what a called routine writes
to its arguments, but not what else it writes, nor a write through a reference, and nothing looked for writes of
elements. So a loop went on with the old value of a global, a threadvar, a `var` parameter, a local that a nested
routine changes, or an array element. The loop's bound is evaluated after the first product, so a variable that the
bound or the start value writes, as in `for I := 1 to Grow(M)`, is refused too (issue #83).

`tests/test/opt/tstrength1.pp`, `tstrength2.pp` and `tstrength3.pp` cover 0172, 0173 and 0174. The smoke row
`<target>:strength` (`SMOKE_STRENGTH`) runs the same checks at `-O3` on all six hosts, i386 Linux and Windows, and arm
Linux.

## Constant propagation

0175 makes `propagate` in `compiler/optconstprop.pas` follow only a local, or a value or const parameter, whose address
is not taken and that no other routine uses; a temp counts the same when its address is not taken. From `-O3` it also
followed a program's or an implementation section's globals, threadvars, `var`, `out` and `constref` parameters, locals
that a nested routine uses, and temps whose address is taken. It stopped where the variable was written, but it saw
neither a write through another name (`X := 5; G := 9; V := X + 1`, where `X` refers to `G`) nor, in a `for` loop, what
a called routine writes other than through its arguments, so the code went on with the constant (issue #84). A constant
in a global is now read again in a program's main block too, even where nothing else writes it. 3.2.4 has the first
case; `versions/3.2.4/patches/README.md` lists it under Candidates.

0176 corrects which variables count as ones whose address is taken (`compiler/ncal.pas`). A variable passed by
reference does, unless the compiler has seen the called routine's body and that body does not take the address. An
override of the called virtual method may take it all the same. An abstract method and an external routine that another
unit declares have no body, but counted as seen. An assembler routine can store the address straight from its register.
All of these now count as keeping it.

`tests/test/opt/tconstprop3.pp` and `tconstprop4.pp` cover 0175 and 0176. The smoke row `<target>:constprop`
(`SMOKE_CONSTPROP`) runs the checks of the first, and one with a virtual method, at `-O3` on all six hosts, i386 Linux
and Windows, and arm Linux.

## Values that random programs found wrong

These came up while random programs were compared at `-O1` to `-O4` for the two sections above.

- 0181, `nonlocalvars` and `paraneedsinlinetemp` in `compiler/ncal.pas`: a value parameter of an inlined routine is
  replaced by its argument when nothing in the routine can change that. An element behind a pointer or in a dynamic
  array, a by-reference parameter, a variable that another routine uses and an outer inlined routine's temp whose
  address is taken were not known to change, so the parameter changed with them, at some levels from `-O1` on (issue
  #87). The other direction was wrong too: a routine that changes its parameter changed the outer inlined routine's
  variable that was passed. Both get a copy now if the inlined routine may write the parameter or anything but its own
  variables, so a getter gets none. 3.2.4 has both.
- 0182, `LeaLea2Lea` in `compiler/x86/aoptx86.pas`: `lea 5(%eax),%ecx` and a later `lea (%ecx,%edx),%eax` become one at
  the later place, so `%eax` is read later than before. Its use was not extended when it was in use at the second one
  because it had been released and taken again. A later optimization dropped the load that fills it (issue #88).
- 0183, `tnotnode.simplify` in `compiler/nmat.pas`: a folded `not` got the type of an integer register instead of its
  node's own, which can be smaller by then: internal error 200306031 on x86_64 (issue #89). 3.2.4 has this too.
- 0184, `MovMov2Mov 1` in `compiler/x86/aoptx86.pas`: of `mov x,%reg; mov %reg,x` the second one goes, and the first one
  if the register is not used later. That was asked for the first one, which loads the register, so it always went:
  `L := G; G := L` left `L` without a value. And if `x` is addressed through `%reg`, the second one writes to another
  address: `P := P^.Next; P^.Next := P` in a loop did not write (issue #90). 3.2.4 has the second of these.
- 0185, `loopstore_replace` in `compiler/optloop.pas`: a fix for 0085, which keeps an element that a loop reads and
  writes in a register and writes it back after every assignment. `Inc` and `Dec` of it changed the register only: after
  `R.F := I * S; Inc(R.F, S)` in a loop on x86_64, memory had the value of the assignment (issue #92).

Review of these found two more, at every level from `-O1` on and on every CPU:

- 0186, `funcret_can_be_reused` in `compiler/ncal.pas`: a function that returns its result in memory writes it straight
  into the assigned variable, unless the variable's address was taken. A variable that a nested routine uses can be that
  routine's by-reference parameter too, without its address being taken: in `L := Next(ARec)` the function wrote over
  its argument (issue #94).
- 0187, `checknodeinlining` in `compiler/psub.pas`: the variables of an inlined routine are initialized once, but
  finalized at every call. That is right for strings and dynamic arrays, where a finalized variable is an empty one. A
  record with an `Initialize` operator kept its value from one call to the next (issue #95). A routine with such a value
  parameter, local or result is called now. 3.2.4 has this too.

`tests/test/opt/tinlinepara1.pp`, `tlealea1.pp`, `tlealea2.pp` (i386 needs `-O4`), `tnotconst1.pp`, `tmovmov1.pp`,
`tloopstore2.pp`, `tfuncretalias1.pp` and `tests/test/tmoperator14.pp` cover them. The smoke row `<target>:optvalue`
(`SMOKE_OPTVALUE`) runs checks of all seven at `-O3` on all six hosts, i386 Linux and Windows, and arm Linux.

0202, `_optimize_loop_stores` in `compiler/optloop.pas`, is another fix for 0085. The element is loaded into its register
only if the loop's condition holds, because a loop that does not run may not read it. Where the condition reads that
element too, both the test that guards the load and the loop's own read the register, before anything was in it.
`while (FCount > 0) and (FItems[FCount - 1] = X) do Dec(FCount)` stopped too early, ran on or raised a range check error
(issue #115). The guard reads the element itself now, and the loop is behind the guard as well. The pass runs on x86_64
only. `tests/test/opt/tloopstore3.pp` and three checks in the `optvalue` row cover it.

0331, `spill_registers` in `compiler/rgobj.pas`: from `-O3` on, a variable that does not get a register may use the place
in memory of another such variable that it is copied from or to, if the two are never needed at the same time. Only these
two were compared, and not a third one that was in that place already. Two copies of a parameter could then share a
place, and one changed when the other was written (issue #206). The new variable is now compared with all that are in the
place. A parameter on the stack could also go back to its own place without any comparison. Wrong values were seen on
i386, and on x86_64 in 4 of 25,200 random functions with 15 to 30 variables. Upstream's `main` has the same code; 3.2.4
has only the first fault, and no wrong value was found with it. The fix changes nothing in the run-time library for
x86_64 Linux at `-O4`. `tests/test/opt/tspillshare1.pp` and two checks in the `optvalue` row cover it.

0333, the same procedure: from `-O2` on, the load of a parameter on the stack is removed if the parameter does not get a
register. A variable that is assigned this parameter later can share its register by then, and the variable's own first
instruction was removed as well, so it had the parameter's value from the start (issue #209). It was seen on x86_64 in one
of about 30,000 random functions. Upstream's `main` has the same code, 3.2.4 does not. `tests/test/opt/tspillload1.pp` (at
`-O2`) and a check in the `optvalue` row cover it.

0334, `set_para_regvar_initial_location` in `compiler/ncgutil.pas` (issue #213): from `-O2` on, a parameter on the stack
that gets no register stays in its place there. On AArch64 a register is always stored with 8 bytes. A parameter of less
than 8 bytes was let through nevertheless, because the size of its own register was compared with the place. On macOS and
iOS the next parameter starts directly after it and was overwritten by an assignment to the first one, in 12 of 240 random
functions with such parameters. These parameters get another place now. Upstream's `main` has the same code, 3.2.4 does
not. `tests/test/opt/tsmallpara1.pp` (at `-O2`) and two checks in the `optvalue` row cover it.

## Peephole rules and 64-bit operations that random programs found wrong

The same comparison of random programs, now also with the peephole optimizer switched off, on x86_64, i386, aarch64 and
arm. Most of the rules below are upstream's.

- 0188, x86 (issue #102): a rule lets an instruction read a register, or the registers of an address, later than before.
  The register has to stay in use up to there, or a later rule gives it another value or drops the load that fills it.
- 0189, x86 (issue #102): two additions were merged or swapped although an `adc` or `sbb` reads the carry of the first
  one, so the upper half of a 64-bit sum was wrong on i386. The rule for `(a + b) shr 1` had no check that the upper
  halves are not used later.
- 0190, x86 (issue #103): a zero or sign extension went, or the operations before it were done in the size of its source,
  although a shift to the right, a comparison or a 64-bit read needs the bits above. A `LongWord` came back negative.
  `movl %eax,%eax` went as well, which clears the upper half on x86_64. 3.2.4 has the case of a store that is read again.
- 0191, x86 (issues #102 and #103): five rules did not check a later instruction, for instance a second load of the same
  address with a store in between, `cmp %a,%a` taken for an instruction that sets `%a`, or a second `test` removed
  although another jump reads its flags.
- 0192, `optloadmodifystore` and x86_64 (issue #104): x86 counts a shift of 32 bits or less modulo 32, so a 64-bit shift
  by 32 that is done in 32 bits leaves the value as it is. The narrow shift is now only used if the count is a constant
  from 0 to 31. 3.2.4 has this too.
- 0193 (`compiler/armgen/aoptarm.pas` and `compiler/aarch64/aoptcpu.pas`) and 0194 (`compiler/arm/aoptcpu.pas`), issue
  #105: the same kinds of faults in the rules for AArch64 and ARM. Two stores also became one `stp` or `stm`
  although a store between them may write the same memory, and `P[0] := A; P[-1] := B` became an `stmda` that stored
  the two the other way round.
- 0195, `taddnode.simplify` in `compiler/nadd.pas` (issue #106): `Int64(A) * B` keeps 32-bit operands. With `B` known to
  be -1 it became the negation of the 32-bit `A`: a wrong value on aarch64, internal errors on i386 and arm.
- 0196, the same function (issues #107 and #111): `0 - A` became `-A`, which has no overflow check for an unsigned `A`.
  A sum, difference or product that constant propagation found stopped the compiler if it does not fit its type, also in
  a branch that never runs. It is left to run time, as patch 0017 does for an overflow of 64 bits. 3.2.4 has both. A call
  that is inlined with such constants stays an error, as upstream's `tests/test/tinlrange1.pp` wants.
- 0197, `try_second_bit_test` in `compiler/aarch64/ncpuadd.pas` (issue #108): `(A and constant) > 0` and `<= 0` become a
  `tst` at every level. It read the operator without looking at which side the 0 is on, so `0 > (A and 16)` was true for
  a set bit, and took `(A and -16) > 0` as true for every `A` below 0.
- 0198, `compiler/aarch64/cgcpu.pas` (issue #109): `not` of a `ShortInt` was done as for a byte, so `-1 - V` was 254 for
  code that reads the register as a `SmallInt`.
- 0199, the peephole rules of ARM, AArch64 and x86 (issue #110): six rules removed or moved an instruction by hand and
  lost count of the registers that are allocated behind it. A later rule then took such a register for unused.
- 0200, `compiler/ncnv.pas`, `nmat.pas` and `ninl.pas` (issue #111): a known value that does not fit the type it is
  assigned to stopped the compiler under `{$R+}`, and so did a division by a known 0, `-Low(Int64)` under `{$Q+}`,
  `Succ` of the last value of an enumeration and `Trunc(1e30)`. `Ln(0)` and `Sqrt(-1)` gave `-Inf` and `NaN` on x86
  without their exception. Each raises its error now when it runs. 3.2.4 stops at a known value too.
- 0220, x86 (issue #128): three rules merged what they must not. `shl $1,%a; add %a,%a`, and a `lea` with the shifted
  register as its base, became a `lea` that adds the value from before the shift, so `V := V shl 1; V := V + V`
  tripled `V`. A constant that was added between the shift and a scaled `lea` was not scaled. A `shr` behind a
  conditional jump was merged into one before the jump and always ran. `movslq %a,%b; xorl %b,%b` became `xorl %a,%b`,
  and nothing had set `%b`. The same check in the rule for `and` and `test` is a precaution without a test: the
  compiler removes `V and V` before, and no source was found that reaches it.
- 0231 and 0232, x86, backport upstream commits 17fe1b7673 and c3ee1623bf. At `-O3` and above, a rule for `movaps`,
  `movapd` and their AVX forms can reach past other instructions, but some rules did not check these. With AVX,
  `T := X; X := X + 1; if T < Y` compared the new `X`, and a value could be stored before the load in front of it.
- 0233, x86 (issue #148): `mov 43(%a),%dl; and $224,%dl; test %dl,%dl` became `test $224,43(%a)`, so `%a` is read later
  than before, but it still counted as free from in front of the `test`. When `%a` was loaded and then copied
  (`Y := P^.Next`), a later rule loaded the copy only, and the `test` read through whatever `%a` held. At `-O3` that
  happened in routines that use most registers. Six more rules that move a register or an address to a later
  instruction now keep it allocated too. They are a precaution without a test: no source was found that they broke.
- 0322, x86_64 (issue #199): from `-O2`, `if A then B := Small` with an `Int64` and a `LongWord` in memory became a
  32-bit `cmov`. The processor clears the upper half of its destination also when the condition is false, so `B` went
  from -1 to 4294967295. Now a 32-bit `mov` of a register or memory becomes a `cmov` only when the upper half of its
  register is known to be zero (`Upper32BitsZero` of 0190), and that of a constant becomes a 64-bit `cmov` otherwise.
  Upstream's merge request 2187 has the first rule. It leaves constants wrong, and also
  `if X < 6 then X := Big else X := Small` from `-O3`, so 0322 looks at what the `then` branch wrote as well. The
  optimizer cannot tell a 32-bit variable from a 64-bit one there, so most conditional assignments between 32-bit
  variables keep their jump: the run-time library for x86_64 Linux has 904 `cmov`s at `-O2` instead of 1007, and 865
  at `-O4` instead of 962. 3.2.4 and AArch64 did not have the fault.
- 0323, x86 (issue #201): a `cmov` in front of a jump becomes a `mov`, of a constant if one was loaded into its source
  register. The search for that constant went past an `add` or `or` that changed the register, as these write the flags
  like a comparison. At `-O2`, `Size := 7; Size := Size + Step; if A = B then Other := Size` could set `Other` to 7.
- 0324, x86 (issue #202): a register that holds a constant is followed past labels whose jumps were all counted. After
  a second `mov` of the constant went, the jumps before it were counted again, and a label with a jump from elsewhere
  counted as complete. At `-O3`, `X` was read as 4 behind `if A > 1 then X := 4; if A > 1 then X := 4`, whatever `A`
  was. 3.2.4 has neither rule, and upstream's `main` has both faults.
- 0330, x86 (issue #205): `mov $0,%reg; or x,%reg` became `mov x,%reg`, also when `x` is the register itself or an
  address that uses it. At `-O2`, `X := 0; X := X or X` left `X` with what the register held before. For the register
  itself the `or` goes now and the `mov` stays. With such an address both stay.
- 0332, x86 (issue #207): a constant that a `cmov` needs is put into a free register. When both branches of an `if`
  assign the same constant, the register was free in the first branch only, and the second one could write to it before
  it was read. A register for a constant of the second branch was not compared with the first one. Now both branches
  are looked at. 3.2.4 has neither rule, and upstream's `main` has both faults.
- 0335, x86 (issue #214): a `cmov` reads its memory operand even if its condition is false, so this is only allowed for
  an address that the comparison has just read. The `cmov`s of the second branch come after those of the first one, which
  could have changed a register of that address. `if P^ = 5 then begin X := A; P := nil end else begin X := P^; P := B
  end` stopped with a run-time error on x86_64. 3.2.4 makes no `cmov` that reads memory; upstream's `main` has the fault.

Tests in `tests/test`: `opt/tpeepext1.pp` (0190, at `-O1`), `opt/tpeeprand1.pp` (0188 to 0191), `opt/tpeeprand2.pp`
(0193 and 0194), `opt/tpeeprand3.pp` (0199), `opt/tint64width1.pp` (0192 and 0195), `opt/tshift32low1.pp` (0192, at
`-O2`), `opt/tint64width2.pp` (0190 and 0196), `opt/tstorepair1.pp` and `opt/tthumbtst1.pp` (0194),
`opt/tconstrange1.pp` and `opt/tconstrange2.pp` (0200), `opt/tpeepshift1.pp` and `opt/tpeepext2.pp` (0220),
`opt/tmovaps2.pp` to `opt/tmovaps4.pp` and `opt/tpeepcomis1.pp` (0231 and 0232, the last with `-CfAVX`),
`opt/tpeeptest1.pp` (0233), `opt/tcmovupper1.pp` and `opt/tcmovupper2.pp` (0322), `opt/tcmovconst1.pp` (0323, at
`-O2`), `opt/tjumpconst1.pp` (0324), `opt/tmovor1.pp` (0330, at `-O2`), `opt/tcmovconst2.pp` (0332), `opt/tcmovref1.pp`
(0335, at `-O2`), `tandcmp0.pp` (0197) and `tnotint1.pp` (0198). The smoke row `<target>:peephole`
(`SMOKE_PEEPHOLE`) runs checks of all of them but 0231, 0232, 0323 and 0330 at `-O3` on all six hosts, i386 Linux and
Windows, and arm Linux; the `-O1` case of 0190 is in the row `testsize`.

## Upstream's fixes of wrong code after the base

0234 to 0291 (issue #150) backport upstream commits that came after `fa51767875`. Most fix code that computed a wrong
value or crashed, some an access violation or an internal error of the compiler. The message of each patch names the
upstream commit and what was adjusted to fit the patches before it.

| Patch | What went wrong | Test in `tests/test` (`tests/tbs` for `tb…`) |
|---|---|---|
| 0234 | i386: `V := V shl 32` of a 64-bit register variable gave 0 | `tb0751.pp` |
| 0235 | x86: a conditional move overwrote a register that the next one reads | `cg/tcond3.pp` |
| 0236 | x86: a write of the stack or frame pointer was removed | `tb0772.pp` |
| 0237 | `not (A > B)` became `A <= B` for floating-point values, which differs for NaN | `cg/tnotfloat1.pp` |
| 0238 | x86: a jump read flags that another instruction had changed | `opt/tsetcccmov1.pp` |
| 0239 | `while I > 0 do ... Dec(I)` ran on when the body made `I` negative | `opt/twhiledec1.pp` |
| 0240 | x86_64: a parameter on the stack behind an aligned one was read from the wrong place | `cg/tparastackalign1.pp` |
| 0241 | x86_64: `BSF` and `BSR` of 0 read an index with upper bits set | none |
| 0242, 0243 | x86: a store, `Inc` or `Dec` behind a condition always ran | `opt/tcmpjemov1.pp`, `opt/tjccincdec1.pp`, `opt/tjccincdec2.pp` |
| 0244 | x86: a read of memory behind a condition always ran | none: upstream knows no source that reaches it |
| 0245 | a variable that is read through `unaligned`, `aligned` or `volatile` lost a write | `opt/treg5.pp` |
| 0246 | x86: two shifts right by more than the size together were merged | `opt/tshrmerge1.pp` |
| 0247 | a copied call, as in a condition, lost arguments on the stack to the calls that compute later ones; one with variable arguments lost where they are | `cg/tcallcopy1.pp`, `cg/tvarargscopy1.pp` |
| 0248 | x86: `in` read a set in a register with the wrong size | `tinsetfield1.pp` |
| 0249 | a loop used a 32-bit product where it needs 64 bits | `opt/tstrengthred1.pp` |
| 0250 | x86: two copies from a pointer were merged although the first one changes the source of the second | `opt/trefovl1.pp` |
| 0251 | in a routine with labels, or without register variables, a loop read a register that was in use for something else, most often a loop inside an inlined routine | `tinline12.pp`, `tinline13.pp` |
| 0252 | `if A > P^ then P^ := A` always stored | `opt/tminmaxstore1.pp` |
| 0253 | a simplified 32-bit calculation got a 64-bit result | `opt/tfoldsize1.pp` |
| 0254 | x86: a byte or word with its highest bit set was equal to a negative constant, `Byte(W) = 2` compared all of `W`, and `(P^ - 100) and $30F = 1` compared one byte | `opt/tmovzxcmp1.pp`, `opt/tmovzxcmp2.pp` |
| 0255 | a variable that only the condition of a `repeat` loop, the code behind it or an exception handler reads counted as unused | `tb0734.pp`, `opt/tdeadstr6.pp`, `opt/tdfaexc2.pp` |
| 0256 | a false hint at `-O3` that a record is not initialized, when a string in it is set to a function's result | `tb0737.pp`, `opt/tdfawarn1.pp` |
| 0257 | a global variable of which only a part is written first did not start as 0 at `-O3`; with `-Oodeadstore` an earlier write of the other parts was removed | `tb0775.pp`, `opt/tdeadstr5.pp` |
| 0258 | false warnings at `-O3`, which 0257 would add without this fix, that a record or array written part by part is not initialized | `opt/tdfawarn1.pp` |
| 0259 | i386: an assignment reused a temporary value of another size | `opt/tassigntemp1.pp` |
| 0260 | i386: a copied `Double` could change, as a signaling NaN became a quiet one | `tb0768.pp` |
| 0261 | `Copy` of a dynamic array called a function in its argument more than once | `tdynarrcopy1.pp` |
| 0262 | targets that pass some of the parameters on the stack, such as i386, Win64 and ARM: a parameter was overwritten by the call that computes a later one | `tdynarrinsert1.pp` |
| 0263 | an access violation in the compiler at the insertion of a constant, which 0262 would add without this fix | `tdynarrinsert2.pp` |
| 0264 | a string in an array inside a typed constant record was written over an earlier field | `tb0770.pp` |
| 0265 | an internal error at a floating-point constant passed by reference | `opt/tcse7.pp` |
| 0266 | AArch64: a `cdecl` routine with an array of a managed type as a value parameter crashed or changed the caller's array | `cg/tcdeclmanagedarr1.pp` |
| 0267 | range checks refused valid values of a subrange whose bounds are more than `High(LongInt)` apart (`High(Int64)` for 64-bit ones) | `trange6.pp` |
| 0268 | x86: a `Currency` value lost its fraction when it was kept during a call, as in `A * F(X)` | `tcurrency2.pp` |
| 0269 | processors that keep `Currency` as an integer, such as AArch64: `Ord` of a `Boolean`, converted to `Currency`, gave 0.0001 instead of 1 | `tb0767.pp` |
| 0270 | `-O4`: a product of a constant and a `Currency` value had the wrong scale | `tcurrency2.pp` |
| 0271 | an access violation in the compiler when it infers the type arguments of a generic routine | `timpfuncspez42.pp` |
| 0272, 0273 | with `-Oodeadstore`, an assignment in front of `AnsiString(P) := S` or `Volatile(X) := Y` was removed | `opt/tdeadstr5.pp`, `tb0706.pp` |
| 0274, 0275 | `{$Q+}` on 32-bit processors: some overflows of a 64-bit multiplication raised no error (0274: `QWord` on ARM; 0275: `Int64`) | `cg/toverflow2.pp` |
| 0276 | AArch64: a `Double` from a helper routine could be lost at `-O2` | `tb0773.pp` |
| 0277 | AArch64: comparisons with `Low(Int64)` and `Low(LongInt)` were wrong, as in `V > Low(Int64)` | `cg/tcmplowconst.pp` |
| 0278 | AArch64, `{$Q+}`: `QWord` plus or minus a constant of 2^63 or more raised its overflow error when it should not, and not when it should | `cg/tovfconstneg.pp` |
| 0279 | AArch64, `{$Q+}`: `Low(Int64) div -1` raised no overflow error | `cg/tdivovf64.pp` |
| 0280 | AArch64: `X mod -4` did not assemble at `-Os`; 64-bit processors: a 32-bit division by a constant read the upper half of a register | `cg/tmoddiv7.pp` |
| 0281 | AArch64: a `SmallInt` read from an unaligned address was not extended with its sign | none |
| 0282 to 0284 | ARM, AArch64: a register counted as free, unchanged or set anew when it was not | `tb0781.pp` (0284) |
| 0285 | AArch64: four byte stores were merged at an offset that the assembler refuses | `opt/tstrmergeofs1.pp` |
| 0286 | ARM: a conditional instruction that did not run lost the value of a variable on the stack | `opt/tcondspill1.pp` |
| 0287 | ARM: `vmov` of a `Double` into two registers counted as writing only one | `opt/tvmovpair1.pp` |
| 0288 | ARM, `-Cg`: constants were placed inside the jump table of a `case` statement | `cg/tcasetablepool1.pp` |
| 0289 | `-O2`: a recursive call at the end of a routine kept the first call's value of a parameter that an anonymous function uses | `opt/ttailcapture1.pp` |
| 0290 | a large set with an empty range in its constructor, `[E, L..H]`, was undefined | `opt/tsetrange1.pp` |
| 0291 | with `-Oodeadstore`, an inlined routine in a part of a condition that can be skipped always ran, and some programs stopped the compiler with internal error 200108231 | `opt/tdeadstr7.pp` |

0292 and 0293 are ours, for two more defects of `-Oodeadstore`, which no `-O` level turns on. 0292: `X := 5` was
removed in front of `if (N > 0) and Get(N, X)`, although `Get` may not run (`opt/tdfacond1.pp`). 0293: a `repeat` loop
that is never reached could crash the compiler (`opt/tdfaloop1.pp`). Upstream has both defects.

0294 and 0295 are ours too, for `Currency` on 32-bit processors where it is an integer, such as ARM, at every `-O`
level. 0294: a product with a power of two, such as `C * 2`, did not compile (`tcurrency5.pp`). 0295: a 32-bit integer
in a sum or difference with a `Currency` was multiplied by 10000 twice, so `1 + 2` gave 20001 (`tcurrency6.pp`).
Check 30 in the `optvalue` row covers both.

`opt/tdfaexc2.pp`, `opt/tdfawarn1.pp`, `opt/tmovzxcmp2.pp`, `opt/tsetrange1.pp` and `opt/ttailcapture1.pp` are ours too. The
first covers what an exception handler reads behind a `repeat` loop, whose life only this series keeps: 0255 changes how
that is computed for loops. Checks 23 to 29 in the `optvalue` row cover 0239, 0247, 0248, 0250, 0252, 0254 and 0261 at
`-O3`. The others are only in `tests/`, which a build does not run.

Upstream has more fixes since `fa51767875`. Not in this series are those for value parameters that AArch64 copies in the
caller, for strings and code pages, generics, type information and libraries. They come with a newer base. For
`Currency`, [the section on 0457](#currency-with-a-double-with-more-decimals-and-in-steps) lists what is taken and what
is left. 0398 checks `Inc` and `Dec` under `{$Q+}`, which upstream does in its own way since `5417faa266`: with a newer
base, compare the two.

## x86 rules that read an address as a register

0201 (issue #97) changes `compiler/x86/aoptx86.pas`. An instruction's operand, `TOper`, holds a register number (`reg`),
a pointer to a memory reference (`ref`) or a constant (`val`) in the same bytes. Several peephole rules read `reg`
without checking that the operand is a register (`typ = top_reg`).

For a memory operand such a rule read the low 32 bits of an address. When these were a register number, the rule took
the memory operand for that register: `$01040000` is `EAX` and `$01050000` is `RAX`, and `SuperRegistersEqual` takes any
`$01xx0000` for that register. So the same source gave other code from run to run, and the code was then wrong.

- `OptPass1Movx` (`MovzAnd2And1/2/3`) deleted the load in `movzx (mem), %reg; and $mask, %reg`.
- `OptPass1MOV` (`MovOp2Op`) replaced the memory reference of `movzx`, `movsx`, `movsxd`, `imul` and similar instructions.
- `OptPass1Add` and `OptPass1Sub` merged an addition to memory into the addition to a register in front of it, or
  changed the order of the two.
- `OptPass2SETcc`, and the rule in `OptPass2MOV` that turns `add; shr $1` into `add; rcr $1`, matched a memory operand.
- `OptPass1MOV` (`MovOpMov2Op`), `OptPass1Movx` and `ReplaceRegisterInInstruction` made the same read where it only
  decided whether a rule may run. Constants were misread there too, so on i386 some byte-size rules now also run for
  constants that they refused.

Rules that look at the jump behind an instruction followed `ref` without that check, so a jump to an address in a
register (`jmp *%rax`) would have sent the compiler to a wrong address. No source is known that reaches one of them.

Each of these rules now checks the kind of the operand first. The first list was checked with a compiler in which `reg`
is a property that reports every read of an operand of another kind. Before the patch it reports these rules. With it,
the RTL, the compiler and 4,000 programs of the testsuite, compiled at `-O1` and `-O4` for x86_64 and i386, give one
report, in a routine that prints an instruction.

`OptPass2MOV` had a related fault that did not depend on addresses. On i386 for a processor without `CMOV`
(`-CpPENTIUM` and below), the rule for the absolute value leaves the sign in `EDX`, but it looked for `EDX` in the wrong
fields of a memory operand. `Tab[Abs(I)]` then read through the sign. It also took an MMX or XMM register with `EDX`'s
number for `EDX`.

`tests/test/opt/absidx1.pp` covers that last fault. `toperreg1.pp` runs the code of `MovzAnd2And1/2/3`, `MovOp2Op` and
`OptPass2SETcc`, but cannot fail without the patch, because that needs the compiler's memory at such an address. The
host smoke row `x86_64-linux:repeatable` (`SMOKE_REPEATABLE`) does that: it runs the compiler under a `ptrace` helper
that places its memory there, and compares the object files with those of a normal run. Its unit covers
`MovzAnd2And1/2/3`, `OptPass1Add` and `OptPass1Sub`; 3.3.1+19, without the patch, fails it. The other rules have no test
that fails without the patch.

3.2.4 has one such rule, `add; shr $1`: its patch 0006.

## Units loaded outside of a uses clause

0203 (issue #120) changes `compiler/ctask.pas`. The compiler loads some units although no `uses` clause names them:
those given with `-Fa`, those that an option or a language mode adds, such as `heaptrc` for `-gh`, and those that a
package contains. The module that is being parsed uses such a unit at once, so `finishmodule` finishes it on the spot.
It could only finish a unit that loads from its PPU. One without a PPU, or with an outdated one, stopped the compiler
with internal error 2026032615. 3.2.4 compiles it.

`finishmodule` hands such a unit to the scheduler now, which compiles it and what it needs and then returns to the
module that waits. A unit that needs a module that is still being compiled gives the error for a circular unit
reference. Upstream has the same bug, open as of 25 December 2026:
[FPC #42101](https://gitlab.com/freepascal.org/fpc/source/-/work_items/42101).

`tests/webtbs/tw42101.pp`, `TestAutoUnits`, `TestDefaultUnit` and `TestDefaultUnitCycle` in `tests/tppu` and the smoke
row `<target>:autounit` (`SMOKE_AUTOUNIT`) on all six hosts cover it.

## Shared libraries in another program

0204 to 0213 (issue #117) make a library built here safe to load, call and unload in a host that is not a Pascal
program.

**Text relocations.** The loader writes addresses into a library's read-only data (method tables, type information).
Written by the internal assembler, that data was in `.rodata`, so the linker had to mark the library `DT_TEXTREL`: its
read-only pages, code included, become writable while it is loaded, and a system that forbids that refuses the library.
0204 and 0207 (Free Pascal `d220657ca2` and `b3851abdac`) put the data in `.data.rel.ro`, as with the GNU assembler.
0206 (`859bfb38c3`) asks the linker for `PT_GNU_RELRO`, which makes that range read-only once it is relocated, and 0205
(`0cc646c0dc`) does the same at the start of a static program that uses no C library.

On AArch64 Linux the code is position independent with or without `-Cg`, but the data went to `.data.rel.ro` only with
`-Cg`, and the RTL and the packages are built without it. 0212 no longer looks at `-Cg` there and adds AArch64 to the
systems of 0205 and 0206. A library for x86_64 or AArch64 Linux needs no option to be free of text relocations. One for
i386 or 32-bit ARM Linux still has them, since the RTL is built without `-Cg` for those.

**Finalization on macOS.** The compiler lists the library's end, `FPC_LIB_EXIT`, in the section `__mod_term_func`. macOS
does not run that list for AArch64, so `dlclose` never ran the `finalization` sections. 0208 (`32a4539458`) registers it
with `__cxa_atexit` when the library is loaded.

**Floating-point settings.** On a target whose thread variables are not in TLS sections, such as AArch64, a thread that
the RTL did not start is set up when it first uses a thread variable. That wrote the RTL's own floating-point control
register, so a function of a library changed the rounding mode and the handling of denormal numbers of the host's
thread. 0213 leaves the register alone in a library. 0209 (`2f43c97bbf`) makes the control word the one place for these
settings on AArch64, and lets a library take the host's as its default. A library's code therefore sees the
floating-point exceptions that the host enabled, as it already did on x86. A C program enables none, so dividing by zero
in the library gives infinity and raises no `EZeroDivide`. Call `SetExceptionMask` in the library to have them, where
the processor can raise them, and restore the old mask before returning to the host. All this holds for x86 and AArch64
on Linux, macOS and, with 0218, Windows. On other processors a host's thread keeps its settings too, and the RTL takes
its own default exception mask for that thread whatever the host enabled.

**Thread keys.** `cthreads` keeps thread variables behind one `pthread` key where they are not in TLS sections, and uses
another to clean up after threads that it did not start, the one that loads a library included. A process has few keys:
1024 on Linux, 512 on macOS. 0210 (`02fa54b931`) deletes the second when the library is unloaded, and 0211 the first,
together with the memory of the unloading thread's thread variables. 0211 also stops using a key that could not be
created: the number 0 left in its place can be another module's key. Without a key for its thread variables a library
cannot work, so loading it then ends the process with run-time error 226. While another thread that has used the library
is still running, the first key and that thread's variables stay when the library is unloaded. The heap's
lock stays from the time the library is loaded until it is unloaded, whichever threads end in between.

A library for 32-bit ARM Linux with thread variables crashes when it is loaded, with and without these patches. The C
library's and GNU ld's thread descriptors (`gnu2`) do this to a library that gcc builds with `-mtls-dialect=gnu2` too.

## Threads of the program that loads a library

0214 to 0218 (issue #118) let any thread of a host call a library, whoever started the thread. A library that uses
threads on Unix needs the unit `cthreads`, as before.

| Patch | Change |
| --- | --- |
| 0214 (`21cf224a58`) | a thread's standard files get their code page |
| 0215 (`8d624c74ce`) | `InitMultiThreading` prepares the RTL for threads that it does not start |
| 0216 (`e7e09dc756`) | the end of a thread writes out its standard files before it cleans up |
| 0217 (`1a3bda4150`) | Windows: run-time error 226 without recursion when a thread's variables find no memory |
| 0218 | what follows |

**From the start.** A library calls `InitMultiThreading` when it is loaded, since nothing tells it when a second thread
calls it. Strings and dynamic arrays that threads share count their references with atomic instructions from then on.
Before, two host threads could lose or double-free such a string on x86. A program still counts without atomic
instructions until it starts a thread. If other threads than the RTL's run Pascal code in a program, call
`InitMultiThreading` on the main thread before the first of them does.

**A thread's first call.** The RTL now sets up a thread it does not know when the thread first allocates memory or uses a
standard file. Where thread variables are in TLS sections, as on x86 Linux, nothing did: `WriteLn(StdErr)` called itself
until the stack was full, a conversion between code pages crashed, and every thread left memory behind.

**`AttachThread` and `DetachThread`**, in the unit `System`, do this on request. `AttachThread` does nothing for a thread
that is set up. `DetachThread` frees what the RTL keeps for the calling thread and gives up its thread variables. It does
not finalize them, so a string in a thread variable has to be cleared before. The thread can call the library again, and
is then attached again. Neither call is needed for a thread that ends, which is detached by itself on Unix and Windows.
`DetachThread` is for a thread that lives on, such as one of a thread pool, and for the host's threads before the library
is unloaded.

**Unloading** gives the library's heap back to the system, also what is still allocated in it. On Unix it does so only if
every other thread has detached or ended. Otherwise the heap and, on macOS and AArch64 Linux, a thread key stay. The
thread variables of a thread that has neither detached nor ended stay, except on x86_64 Linux (0320, below).
A host must not use memory that it got from the library after that. On Unix the same happens at the end of the process,
since a library cannot tell the two apart there: code of the host that runs after the library's end, such as the
destructor of a static object, must not read such memory either. Windows does tell them apart, and there the heap stays
until the process is gone.

The host smoke row `<host>:library` (`SMOKE_LIBRARY`, `scripts/smoke-library/`) checks both sections on x86_64 and
AArch64 Linux, macOS and Windows and on Win32: a C program loads, calls and unloads a library more than 50 times, on
threads with the default settings and with settings of their own. Threads that the C program starts then call it at
once, write to the standard error file, come and go, attach and detach, and unload it, also while a thread that detached
is still running. The process must not grow, neither by that nor by 100 threads that detach and live on.
`scripts/smoke-hostthread.pas` does the same from the system's own threads in a Pascal program, and checks that the
program is single-threaded before. Tests in `tests/test`: `library/tlib9a.pp` to `tlib9c.pp` (0207),
`library/tlibfini1a.pp` and `tlibfini1b.pp` (0208), `units/system/trelro1.pp` (0205) and `trelro2.pp` (0206); in
`tests/webtbs`: `tw36880a.pp` and `tw36880b.pp` (0210) and `tw38230.pp` (0209). For 0214 to 0218: `webtbs/tw34163.pp`,
`tbs/tb0735.pp`, `tb0755.pp` to `tb0757.pp`, `tb0759.pp` and `tb0764.pp` to `tb0766.pp`, and in `tests/test`
`library/tlib4a.pp` to `tlib8b.pp` and `units/system/tinitmt.pp`, `tinitmtforeign.pp` and `tattach1.pp`.
`scripts/smoke-relro.pas` checks that the method tables of a program stay read-only.

## Registers in a branch placed out of line

0219 (issue #127) fixes 0107 on x86_64 targets other than Windows, at `-O2` and above. 0107 moves a branch that ends in `raise`, or
in another call that does not return, to the end of the routine. The register allocator takes the live range of a
register from the first to the last use in the order of code generation, so each use in such a branch has to be
registered again. 0107 and 0122 missed three cases, and the code then crashed or computed a wrong result:

- **A loop in the branch.** Behind its last instruction, a loop marks the registers that its next pass needs (a sync).
  The mark was dropped, so the register was free after its last use in the loop's body
  (`tests/test/opt/tcoldraise3.pp`).
- **A variable that such a loop sets first.** Its live range began at the mark in front of the loop, at the end of the
  routine, and stayed there. Code before used the same register for other values (`tcoldraise4.pp`, at `-O2`).
- **A branch inside a loop of another one**, such as a `raise` in a loop whose own branch ends in `raise`. It was placed
  in front of the branch around it, where the loop's values had no register yet (`tcoldraise5.pp`).

An inner branch now follows the one around it, the marks count as uses, and a register that such a branch uses first
lives from its first use in the finished code. Four checks in the `optvalue` row cover the three cases. Of 400 random
programs with such branches in and around loops, 177 computed something else at `-O2`, `-O3` or `-O4` than at `-O1`
before. With 0219 one still did, from another defect (issue #128).

## Thread variables of an x86_64 Linux library

0221 (issue #119) makes position independent code on x86_64 Linux ask for its module's thread variables once per
routine. Before, each access called `__tls_get_addr` for its variable (the global dynamic TLS model). A variable that
the module defines itself lies at a fixed offset from the start of the module's TLS block. One call can return that
start, and it serves all such variables of the routine (the local dynamic model). 0320 (next section) then replaced the
call with two loads. The place in the routine is still the one that 0221 chose.

- **Where the call goes** (`compiler/x86_64/tlsbase.pas`): before the first statement with such a variable, in the
  innermost list of statements that has all of them, and never in a loop. Uses in a branch that ends in `raise` or
  another call that does not return do not count, so the usual path does not pay for them. A routine with `goto` calls
  at its start. One with non-local `goto`, and code built with `-O-` (and without `-Os`), calls for each access. The
  start of the block does not change while the routine runs, so a `try` block that brings registers back finds the
  right value.
- **Branches moved out of line** (0107, 0219): the register with the start of the block stays reserved to the end of
  such a branch if the branch uses it. A loop in the branch needs it in each pass, also after its last use.
- **Not changed:** a program built without `-Cg` (local exec model, no call), a library built with another TLS model,
  a variable of another module (an `external` one), and other systems and processors.
- **Relocations:** the internal assembler writes `R_X86_64_DTPOFF32` for a variable's offset; with `-Aas` the compiler
  writes `@dtpoff`. The system's linker links them. No Linux target of this compiler uses the internal linker.
- **Peephole optimizer:** it now keeps the base register of a reference to a thread variable alive when it moves the
  reference, and takes such a reference as one that may overlap with a pointer's.

GocciaScript's engine as a shared library, built with `-O4` by the compiler without and with 0221:

| | Without | With |
| --- | ---: | ---: |
| `call __tls_get_addr` instructions | 12,834 | 1,969 |
| Relocations for thread variables | 817 | 1 |
| Size of the code (bytes) | 7,514,320 | 7,385,968 |
| Number loop, instructions more than in the program | 30.0 % | 9.5 % |
| Object loop, instructions more than in the program | 70.8 % | 16.6 % |

The instructions were counted with `valgrind --tool=cachegrind`. The 218 object files of the program have the same code
with and without 0221.

AArch64 Linux keeps its code. This compiler uses no TLS sections there: each access to a thread variable calls the
RTL, in a program as in a library. Measured on an arm64 host, a loop over four thread variables took 27 ns per pass at
`-O2`, and 2 ns with their addresses taken once before the loop. So one call per routine would pay there too, but this
patch cannot give it: the RTL gives each variable its place when the program starts, so the compiler does not know the
distance between two of them.

The host smoke row `<host>:library` runs routines with 17 thread variables from eight threads of the C program, and
compares the results with those of the same routines over other variables. `tests/test/opt/ttlsbase1.pp` and
`ttlsbase2.pp` cover more cases.

## The memory of these variables

0320 (issue #189) removes that call. The address of a thread's block is in a thread variable of the system unit,
`FPC_TLSBLOCK`, which has a fixed offset from the thread pointer (the initial exec TLS model):

```
.Lagain:
  movq  FPC_TLSBLOCK@gottpoff(%rip), %rax
  movq  %fs:(%rax), %rax
  testq %rax, %rax
  je    .Lfirst
  ...                        # variables at offsets from %rax
  ret
.Lfirst:                     # behind the routine
  call  FPC_TLSBLOCK_FIRST   # a thread's first use; keeps every register
  jmp   .Lagain
```

The routine without other calls stays one: it saves no registers and needs no aligned stack.

**Who allocates the block.** One variable of that model makes the C library put all thread variables of the library
into a small reserve, about 1.7 KB in glibc 2.39, which all libraries loaded with `dlopen` share. So the variables
of Pascal code leave the library's thread-local storage:

- They have a section of their own, which the linker script puts behind all other thread variables. After the link, the
  compiler shortens the library's `PT_TLS` segment by that part and writes the size of the block into the library
  (`TakeThreadvarsOutOfTLS` in `compiler/systems/t_linux.pas`). With `-s`, the script `ppas.sh` does the same.
- `FPC_TLSBLOCK_FIRST` (`rtl/linux/x86_64/tlsblock.inc`) takes the block from the system with `mmap`, zeroed. It uses no
  lock and does not change `errno`, because a signal handler can be a thread's first use.
- The destructor of a `pthread` key frees it when the thread ends, after the destructors of others and the RTL's own
  clean-up have run. If one of them uses the library even later, the thread gets a new block, and a thread that starts
  later frees that one.
- When the program had 32 keys before the library was loaded, glibc allocates memory for the value of another key, which
  a signal handler must not do. The key then gets its value later, when the RTL starts to look after the thread. A
  thread that never needs that leaves its block to a thread that starts later. So does every thread when no key was left
  for the library.
- Unloading the library frees the blocks of all threads, also of those that still run. When the library is loaded again,
  every thread starts with zeroed variables. At the end of the process nothing is freed.
- Without memory for the block, the process ends with a message and exit code 226. glibc ends it too, with `abort`.

In a program built with `-Cg`, the block is the ordinary thread-local storage, and the linker turns the first load into
a constant.

**What to know:**

- **C code linked into the library** can have thread variables of its own. They stay in the C library's reserve,
  together with a Pascal variable that C code can name (declared `public` or `export`). When they do not fit, `dlopen`
  fails with "cannot allocate memory in static TLS block". A program that is linked with the library, instead of loading
  it with `dlopen`, has no such limit.
- **Exporting a thread variable** needs the directive `export` in its declaration. A name in the `exports` clause alone
  is not enough: another module would then look for the variable in the library's thread-local storage. So the compiler,
  or `ppas.sh`, leaves all of them there and gives a warning. A program linked with such a library works, but `dlopen`
  fails as above, since the RTL's own variables need about 7.5 KB. Before 0320 it did not fail.
- **A thread must not be ending while the library is unloaded.** The library waits for a thread that frees its block,
  but the thread returns through the library's code. That holds for every library with a key destructor.
- **With stack checking (`-Ct`)**, a thread's first call asks the C library for the thread's stack, which can allocate
  memory. So that call must not be in a signal handler that can interrupt `malloc`. 0320 does not change this.
- **Debuggers** show wrong values for thread variables of a library, since they look in the module's thread-local
  storage. They find the callers of a first use: the code behind the routine belongs to its frame information
  (`.debug_frame`), with the rules from before the routine's exit code.
- **musl:** a library built here needs glibc and does not load with musl, as before. Programs do not change.
- **`-X9`** (a linker older than binutils 2.19) cannot take the variables out, and `dlopen` then fails as above.

GocciaScript's library at `40b39d4e3`, built with `-O4` by the compiler without and with 0320:

| | Without | With |
| --- | ---: | ---: |
| `call __tls_get_addr` instructions | 1,870 | 3 |
| Thread-local storage that the C library allocates (bytes) | 84,048 | 12 |
| Size of the code (bytes) | 5,025,632 | 5,051,760 |
| Number loop, instructions more than in the program | 10.1 % | 2.4 % |
| Object loop, instructions more than in the program | 16.6 % | 4.8 % |

The calls left are in the clean-up of a thread that ends, and where the key gets its value later. The instruction counts
are the mean of five runs. With 0320 the runs were at most 0.4 points away from it, without it up to 2.8 points for the
object loop. The first use of a small library made a thread 8 µs to 9 µs longer, without 0320 1 µs to 2 µs. The 234
object files of the program are the same with and without 0320, and so are those of the RTL for 16 other systems and
processors.

The host smoke row `<host>:library` checks each point above on x86_64 Linux: threads that the program started before and
after it loaded the library, 200 loads under threads that keep running, destructors before and after the library's, two
libraries at once, `fork`, no memory, first uses in signal handlers, C thread variables, an exported thread variable,
and the size of the library's thread-local storage. A signal handler that uses the library interrupts an allocation
after each of its instructions, and the registers before and after the allocation are compared. The row does this again
in a program with 40 keys of its own, and starts 1,000 threads in one that has all keys. It also unloads the library in
a child process that was forked while threads of its parent were ending, and checks that a loop over thread variables
does not call `__tls_get_addr`, and the frame information of each first use.

## Stack checking in a library

0222 (issue #129) makes the report of a stack overflow work in a library. Before, a library built with `-Ct` (or
`{$S+}`) for Linux or macOS ended with run-time error 202 when it was loaded: the limits of the stack came from the
start-up code of a program, and a library has none. Threads of the host got a made-up limit. On Windows the system finds
an overflow, and `-Ct` adds no code. There, the second overflow of a thread ended the process.

- **The limits come from the system** in a library, for the thread that loads it, for each thread of the host when the
  RTL sets it up, and otherwise at a thread's first check: `pthread_getattr_np` on Linux, `pthread_get_stackaddr_np` and
  `pthread_get_stacksize_np` on macOS, and the thread's own block (TEB) on Windows. The library asks once per thread,
  because the answer can cost a file read and a memory allocation. A Linux library without the C library, and the other
  systems, know only the stacks of the threads that the library starts itself.
- **What is not reported:** an overflow of a stack that the system does not know, such as a coroutine's, and on a system
  that cannot tell, of a stack of the host's threads. On Linux this holds for the main thread too when its stack has no
  limit (`ulimit -s unlimited`) or the C library says how much is in use and not where the limit is, as musl does. Such
  a check never fails by itself.
- **On Windows, a library asks the system for room to handle an overflow** (`SetThreadStackGuarantee`), 32 KB on x86_64
  and 16 KB on other processors: for the thread that loads it, for a thread that starts later, and for any other thread
  of the host, which is older than the library, at its first use of a thread variable or its call of `AttachThread`. So
  such a thread calls `AttachThread` before it can overflow.
- **On a fiber of its own, a program that calls a library asks for the room itself:** it switches to the fiber and calls
  `SetThreadStackGuarantee`, for 32 KB on x86_64. The fiber keeps it. Without it, about 12 KB are left at the fiber's
  first overflow. Handling it takes 6 to 8 KB of that, but where Windows uses a processor's AMX, the saved registers
  alone take more than 11 KB, and the process ends without a message.
- **Small stacks:** except on Windows, a check reports the overflow while 16 KB are left, 32 KB on x86_64 or 64 KB
  on LoongArch64. On a thread of the host with less than four times that, it is a quarter of the stack. A routine with
  more local variables than what is left can still run over the end before its check, as in a program.
- **More than one overflow:** a library reports an overflow again after the thread has left the full part of its stack.
  On Windows, the RTL of a library puts the guard pages at the stack's end back when the exception is handled, as the C
  library's `_resetstkoflw` does. A program still reports only the first overflow of a thread.
- **Programs** keep their check. On macOS, a program took its main thread's stack for 8 MB, but the system's default is
  8,176 KB, so a program with `-Ct` crashed where it should have reported the overflow (issue #135). On x86_64 it took
  the stack for 256 KB, the compiler's default there, and reported an overflow when most of it was free. The default is
  8 MB there too now, and a program takes a smaller size from the system. On AArch64 Windows, `StackTop` returned the
  highest address, and returns the top of the stack now.

A dynamically linked Linux program has four more weak symbols: `pthread_self`, `pthread_getattr_np`,
`pthread_attr_getstack` and `pthread_attr_destroy`. The host smoke row
`<host>:library` builds the library with `-Ct` too. The C program then uses much of the stack of its main thread and of
threads with small and large stacks, overflows them more than once, as it does with a thread that the library starts,
and calls the library from a coroutine's stack on Linux and from a fiber's on Windows. The row `<target>:stackcheck`
(`SMOKE_STACKCHECK`) overflows the main thread's stack of a program on Linux and macOS.
`tests/test/library/tlibstack1a.pp` and `tlibstack1b.pp` cover a Pascal host, `tests/test/tstackcheck1.pp` a program.

## Memory barriers in the atomic functions

0223 (issue #131) makes the atomic functions full memory barriers on the CPUs where they were none. `Interlocked...`,
`Atomic...` and the reference counts of strings, dynamic arrays and interfaces used the CPU's atomic instructions
without anything that orders the loads and stores around them. On x86, MIPS and LoongArch they were barriers. So on
AArch64 a thread that took a pointer from `InterlockedExchange` could read what the memory behind it held before the
other thread filled it. AArch64 now uses `stlxr` and `dmb ish`, or the ordered LSE instructions with `-Cparmv8+lse`,
with a `dmb ish` before the compare-exchange, which orders nothing before it when it finds another value. ARMv6 and
later have a barrier on both sides of the `ldrex`/`strex` loop (`rtl/arm/fullbarr.inc`), PowerPC has `sync`, and RISC-V
`fence rw, rw`. The shipped 32-bit ARM units for Linux are built for older CPUs and call a kernel routine that has the
barriers. Only a compare-exchange that fails was no barrier there, because it loads the value that it returns after the
routine. It now calls the kernel's barrier routine too. The patch also gives those units, ARMv6K, ARMv6Z, ARMv6T2 and
Thumb-2 code the memory barrier procedures (`ReadBarrier`, `WriteBarrier`, `ReadWriteBarrier`), which did nothing there,
makes PowerPC's order stores before loads, and lets `InterlockedExchangeAdd` return the old value on RISC-V CPUs without
atomic instructions. On x86 nothing changes.

The smoke row `<target>:atomic` (`SMOKE_ATOMIC`) checks the functions' results on all six hosts and Win32. Two threads
then hand over about one million values, with each of the functions in turn, and set and read flags around them. On
Apple silicon with 3.3.1+19, in 20 runs, 72,000 to 203,000 of the values arrived before the data written ahead of them,
and 80,000 to 183,000 times neither thread saw the flag that the other had set before. With the patch neither happened
in 20 runs. x86 hosts pass this part with and without it. Apple silicon does not show the loss of only one of the two
barriers, such as the `dmb ish` before `casal` or the one after `stlxr`; those follow from the Arm architecture's rules
and were checked in the generated code. `tests/test/tatomicmt2.pp` is the same program. The functions for the other CPUs
return the same results under QEMU, which does not show the order.

## Calls on AArch64 and processor names

0224 to 0226 fix three faults in the AArch64 compiler, one of them on every CPU with processor features. They were found
while checking 0204 to 0213 on other systems.

0224 (issue #132) changes `g_proc_exit` in `compiler/aarch64/cgcpu.pas`. From `-O2` on, a leaf routine that needs no
frame gets no frame pointer. When such a routine saved registers and was compiled for Windows, it still set the stack
pointer to `x29` at its end, which is its caller's frame pointer. The caller's next calls then wrote over its own
variables, and Windows could not walk the stack for an exception. The code for other systems does not do this. Test:
`tests/test/taarch64leaf1.pp`.

0225 (issue #133) changes `compiler/aarch64/cpupara.pas`. A `safecall` function returns an `HRESULT`, and its result is
its last parameter, by reference. The compiler passed that address in `x8`, where AArch64 passes the address of a
structure that a function returns, so a COM caller in another language and a Pascal routine did not agree. This holds for
Linux, Windows, Android and FreeBSD on AArch64. Where `safecall` has no `HRESULT`, as on macOS, nothing changes. The
patch raises `CurrentPPULongVersion`, so every unit that an earlier 3.3.1 compiled is compiled again, on all CPUs, and a
unit without its source is refused instead of being linked to a caller that passes the result elsewhere. Test:
`tests/test/tsafecall5.pp`.

0226 (issue #134) changes `compiler/options.pas`. `-Cp` cut the name of a processor at the first `-`, so it refused
`ARMV8-A` to `ARMV8.9-A` and combinations such as `x86-64-v3-bmi2`. Each feature was added or taken away by the sign
after it instead of the one before it, and the last one was always added: `-Cparmv8+aes-lse` took AES away and added
LSE. The name is now the longest one in the compiler's list that ends before a `+`, a `-` or the end, so `-CpISAA+` is
the m68k processor `ISAA+` and no longer `ISAA`. The patch also tells the AArch64 assembler about LSE when the option
adds it. Tests: `tests/test/tcpname1.pp` to `tcpname4.pp`.

The smoke rows `<target>:a64calls` (`SMOKE_A64CALLS`), on aarch64 Linux and Windows, and `<target>:cpuname`
(`SMOKE_CPUNAME`), on macOS too, check the three. A smoke run on Linux builds the Windows programs without running them;
the Windows ARM64 host runs them.

## Long sonames

0227 (issue #130) records a shared library's whole file name as its soname on Linux and the BSDs. The compiler built the
linker option in a string of 80 characters, 8 of them for `-soname `, so a file name above 72 characters was cut without
a message, and a program linked with the library looked for a file that does not exist. The host smoke row
`<host>:soname` (`SMOKE_SONAME`) reads the soname of a library with a name of 83 characters back on x86_64 and AArch64
Linux.

## Windows programs that ended without a message

0228 and 0229 (issue #139) make Windows programs report a stack overflow that ended them without a message. A routine
with 4 KB or more of local variables first touches every page that it is going to use, because Windows guards only the
next ones. The compiler (`g_stackpointer_alloc` in `compiler/x86/cgx86.pas` and `compiler/aarch64/cgcpu.pas`) moved the
stack pointer before that. On x86_64 the unwind information did not say so, and Windows found no exception handler: no
such routine could report the overflow. On i386 with less than 24 KB and ARM64 with less than 20 KB, no room was left
for the exception, and on ARM64 with more, registers of the caller could come back wrong. 0228 lets the accesses come
first. On ARM64 the unwind data now has a `nop` code for each of their instructions, and codes of its own for the
epilogue, which has no such instructions (`compiler/aarch64/agcpugas.pas`).

0229 asks Windows to keep room for the exception's handlers on every thread that the RTL starts
(`SetThreadStackGuarantee` in `rtl/win/systhrd.inc`). The RTL did that only for a thread whose thread variables were not
set up yet, which is none in an ordinary program. As before, a program can handle one overflow on each thread. The smoke
row `<target>:bigframe` (`SMOKE_BIGFRAME`) overflows the stacks of 25 threads and of the main thread.

0230 (issue #140) lets an exception leave a routine declared `noreturn` on 64-bit Windows. Such a routine has a stack
frame but no epilogue. On ARM64 the header of its unwind data said that its last instructions are one, as many as the
prologue has unwind codes, and for an exception from a call among them Windows undid only part of the prologue. The
header now gives no epilogue. On x86_64 a call at the end of the routine was its last instruction, so that the call's
return address was behind the routine. A `nop` and the `ret` now follow it. In both cases Windows did not find the
handler, and the program ended. A program's main routine is `noreturn` too, so an exception in a unit's finalization
ended the program without the message for an unhandled exception. Both changes start in `g_proc_exit` (`cgcpu.pas` of
the two processors). The smoke row `<target>:noreturn` (`SMOKE_NORETURN`) lets exceptions leave such routines and a
unit's finalization on all six hosts and Win32.

## Registers of a Windows caller

The Windows calling convention for x86_64 says that a routine keeps all 128 bits of `xmm6` to `xmm15`. 0296 (issue
#153) is the part of upstream's c842e6b6b5 that makes this true. A routine with a frame pointer that saves such
registers puts them behind the integer registers at the next multiple of 16. That distance was computed with `mod`,
which keeps the sign of the negative offset, so it could be 24 where 8 were due and 16 are reserved. The last register
then shared its upper half with a local variable. Pascal code keeps only a `Double` or a `Single` in these registers
and does not notice, but a C program that calls a library does. The smoke row `x86_64-win64:keepxmm` (`SMOKE_KEEPXMM`)
calls five routines with a value in every one of these registers.

## The address of a C function's result

A caller passes the address of the memory for a result that does not fit into registers. Several ABIs have the
function return that address, and a caller built with Microsoft's compiler reads the result through it. 0297 (issue
#155) loads it at the end of each routine with one of these conventions, also in one that never uses its result:

| processor | register | conventions |
|---|---|---|
| x86_64 | `rax` | `cdecl`, `cppdecl`, `mwpascal`, `stdcall`, `vectorcall`, `sysv_abi_default`, `sysv_abi_cdecl`, `ms_abi_default`, `ms_abi_cdecl` |
| i386 | `eax` | `cdecl`, `cppdecl`, `mwpascal`, `stdcall` |
| mips, mipsel | `$2` | `cdecl`, `cppdecl` |
| sparc (32-bit) | `%i0`, the caller's `%o0` | `cdecl`, `cppdecl` |
| m68k (Linux), 0299 (issue #157) | `a0` and `d0` | `cdecl`, `cppdecl` |

- `safecall` returns its error code in that register, so it stays as it is, and so do Pascal's own conventions
  (`register` and `pascal` on x86, `stdcall` on mips and sparc), which do not promise the address.
- An assembler block in a routine needs nothing. A pure assembler routine gets the load where the address is on the
  stack, when it has a stack frame and uses its result by name: on i386, on sparc, and on m68k for a result that is not
  a record. On x86_64 and mips its parameters, and on m68k the address of a record, stay in registers that it may have
  changed, so it has to return the address itself.
- aarch64 needs nothing: the address comes in `x8`, and the ABI does not ask for it back. The ABIs of arm, powerpc,
  riscv, loongarch64 and wasm32 do not ask for it either.
- On m68k gcc returns the address in `a0` and LLVM in `d0`, so both hold it, as for every pointer.
- sparc64 and i8086 are as they were. gcc does not return the address on sparc64; i8086 has not been checked.

On 64-bit Windows the callbacks of the `Rtti` unit return the address too.

The smoke row `<target>:retaddr` (`SMOKE_RETADDR`) calls 13 to 15 routines of each convention
(`scripts/smoke-retaddr/`), compiled without optimization and with `-O1` to `-O4`, and compares the address. The C
program of the row `<host>:library` does so with a function of a shared library.

## The Rtti unit's calls and callbacks

`Invoke`, `CreateImplementation`, `TVirtualInterface` and `CreateCallbackProc` decide in `invoke.inc` which parameters
are passed by address and which results are returned in memory. 0298 (issue #156) makes them agree with the compiler
on 64-bit Windows and on i386 for these types:

| type | before | now |
|---|---|---|
| static arrays of 1, 2, 4 or 8 bytes, sets of 8 bytes (64-bit Windows) | a value in a register | by address, result in memory |
| static arrays of 1, 2 or 4 bytes as result (Win32) | in a register | in memory |
| `const` records of 1, 2, 4 or 8 bytes (64-bit Windows callbacks) | a value in a register | by address |
| records with a reference counted field and the size of a register, as result (64-bit Windows and Win32) | in a register | in memory |
| records and static arrays (i386 callbacks) | up to 4 bytes by address, larger ones as a value | the other way round |
| empty records (i386) | take a stack slot | are not passed |
| `object` types | a pointer | by address, result in memory |
| `Variant` | an error (i386), result in a register (64-bit Windows) | by address, result in memory |
| `Char` and `WideChar` | an error | as an ordinal |
| `Boolean64` and `QWordBool` (i386) | one stack slot, result of 32 bits | two stack slots, result of 64 bits |
| sets of more than 8 bytes and empty records, as result of `Invoke` | no memory for it | memory for it |

The unit also lost count of the references of strings, interfaces and dynamic arrays:

- The variables that a callback writes to, its result and its `var` and `out` parameters, never released the value that
  they had before. They do now, on every processor and in the thunks of `TVirtualInterface` on wasm32 too.
- `SetValue` of an indexed property called its write method like a function. When the property's type is returned in
  memory, a hidden parameter came before the index on 64-bit Windows, and the program crashed.

A result type given to `CreateCallbackProc` or `CreateCallbackMethod` also takes its place among the parameters now:
on 64-bit Windows the first one or the one after `Self`, on i386 the last one. `Invoke` no longer writes behind a
record that is smaller than the register it is returned in.

The smoke row `<target>:rtticall` (`SMOKE_RTTICALL`) passes and returns values of 65 types through `Invoke` and
`CreateImplementation`, and a record and numbers through `CreateCallbackProc`. It counts the references of strings
afterwards and uses indexed properties and a `TVirtualInterface`.

0301 (issue #162) does the same for `Invoke` on wasm32. Only a record with one scalar field is a value there. Other
records, static arrays and sets of 8 bytes are passed by address; those of 1, 2, 4 or 8 bytes were passed as values.
Objects were passed by their first four bytes, and variants and characters raised an error. The address of a result in
memory comes after `Self`, not first. The row `rtticall` runs on `wasm32-wasip1` without the callbacks, which wasm32
cannot make at run time.

0302 (issue #163) mends what the unit did wrong for other reasons, on every processor:

- `SetValue` passes the value of a property by address if its write method takes it as `const` and the compiler does
  so. The type information says it: bit 7 of `PropProcs` (`PropProcsSetterConst` of `TypInfo`) for the value, and
  `pfReadConst`, `pfWriteConst` and `pfWriteRef` for an index parameter. A 64-bit Windows program crashed there with a
  record of 1, 2, 4 or 8 bytes. A unit compiled before has the bit clear and works as it did. With `{$VARPROPSETTER ON}`
  a write method can take the value itself as `constref`, which the type information cannot say: `SetValue` passes it as
  a `const` one.
- `ffi.manager` of the `libffi` package passes a `const` record by address where the compiler does so for the target.
  It did so for each record with a string or the like that is larger than a pointer, and for no other. 0307 below has
  the processors and the smoke rows of that unit.
- An indexed property calls the virtual methods of the instance's class. It finds its write method also when the read
  access is of another kind.
- A `Currency` keeps all its digits. Properties went through an `Extended`, which is a `Double` on 64-bit Windows, and
  `Invoke` on i386 and in `ffi.manager` divided the result by 10000 and rounded it.
- A callback gets an open array with its length and the type of its elements. Its elements are the caller's, so
  `SetArrayElement` changes a `var` array.
- An untyped parameter reaches a callback as the address of the variable. The callback writes through it, or stores
  what the variable gets in the `TValue` itself. When it did neither, the address was written into the variable.
- A result or `var` parameter that a callback gives as a value of another type is converted. `aResult := 77` makes a
  `TValue` of one byte, and a `LongInt` result kept three bytes of garbage. Short strings are cut to the length of the
  variable, and `True` gets the number that the variable's type has for it. A value that cannot be converted is copied
  when it has the same size, and raises `EInvalidCast` otherwise.

The smoke row `<target>:rttiprop` (`SMOKE_RTTIPROP`) does all this on 64-bit Windows, i386 and wasm32. On wasm32 the
callbacks are those of `TVirtualInterface`.

## Records of one value on wasm32

wasm32 passes and returns a record with one scalar field as that value. 0300 (issue #161) makes the compiler's parts
agree which records those are. `defToWasmBasic`, which gives a function its type, looks through arrays of one element,
and `contains_float_field`, which chooses between `f64` and `i64`, did not. A function with a record of an
`array[0..0] of Double` made a module that does not load. A one-element array of a record with two fields counted as
one value too, which is not what clang does; it is passed by address now. A function that never sets its result gives a
zero back, and for a record of one float that zero had the wrong type. Code for wasm32 with such records has to be
compiled again: a unit from before passes them in the other way. The smoke row `wasm32-wasip1:onefield`
(`SMOKE_ONEFIELD`) passes and returns 30 types.

0306 (issue #169): a record of 8 bytes whose only field is a short string, a set, an object or a method pointer counted
as one value too, although a function's type has no such value. The function had an `i32` in its type and an `i64` in
its code, and the module did not load. Such a record is passed by address now, also by `Invoke`. A record of 1, 2 or 4
such bytes is still passed as a value. As with 0300, code for wasm32 with such records has to be compiled again.

## Expressions in an except block

0303 (issue #164): the parser gives the `except` part of a `try` statement a block type of its own, `bt_except`. A
routine specialized through its type, as in `TValue.specialize From<Byte>(1)`, and an anonymous function were allowed
in `bt_body` only, so there they gave "Illegal expression". An anonymous function in an `on E: Exception do` part can
use what it can use elsewhere in the routine, but not `E` itself, which is in a temporary of the routine: the compiler
reports that it cannot be captured, also in a routine inside the anonymous function (`tests/test/texceptanon1.pp`). The
smoke row `<target>:exceptexpr` (`SMOKE_EXCEPTEXPR`) uses these expressions with and without `on`, and a specialized
routine in Delphi mode.

## Anonymous functions in a with statement

0304 (issue #166): the parser keeps the expression of a `with` statement as one node and copies it for each use of a
member. In an anonymous function inside the statement, and in a routine of that function, the copy still loaded a local
variable of the outer routine, so the program used a wrong address (often runtime error 216) or the compiler stopped
with internal error 200108231 or 2021121201. The copy's types are now checked again there, which captures the variable.

This holds for a `with` on a variable of the routine that contains the statement, one of its parameters, a global
variable, `Self` in a method, a class typecast of one of these, and an element of such an array with a constant index. A
function reference cannot capture some of them, such as `var` parameters and `Result`. For any other expression, such as
`with List.First do` or `with Rec.Inner do`, the value or its address is in a temporary of the outer routine: the
compiler reports that `with` cannot be captured (`tests/test/twithanon1.pp`). The same holds for a variable that an
anonymous function around the statement captures. Put a class instance into a variable first; write the full name for a
record, such as `Rec.Inner.X`, because a variable would be a copy. Class variables, typed constants and static class
methods need no instance and work with every expression. The compiler reports three uses that it accepted before
although `with` has such an expression: a static class method that is declared `overload`, a property of which only the
other accessor needs the instance, and `SizeOf` and the like of a field. Put the instance into a variable there, too.

The smoke row `<target>:withanon` (`SMOKE_WITHANON`) uses fields, properties and methods this way.

## Named routines inside an anonymous function

0308 (issue #170): the compiler makes an anonymous function that is converted to a function reference a method of the
object that holds the captured variables, but it captured only what the anonymous function uses itself. A named routine
inside it still went through the frame pointers to the outer routine, which the method does not have, so it read and
wrote memory at a wrong address. The variables that it uses are captured now, and it loads them from the `Self` of the
method. What the anonymous function itself cannot capture, such as a `var` parameter, gives the same error in a named
routine inside it (`tests/test/tanoninner1.pp`); it compiled before.

The same holds for code that the compiler keeps for inlining.

A named routine that is converted to a function reference has a copy that is such a method, and the routine under its
own name calls the copy. The routines inside it move to the copy, and the captured variables of the routine that it is
in are found from there. A call by name that the parser reads before the conversion gave the copy neither its frame
pointer nor its new parameters: a wrong value, a crash or internal error 200412152. That is now corrected when the
outermost routine, the main program or the `initialization` or `finalization` section is complete. A routine with an
open array parameter did not convert at all.

The compiler reports some code that it accepted before. The first two hold for an anonymous function that becomes a
procedure variable or a method pointer, too, which cannot be done once it captures something:

- a routine that is converted inside its own code, as in recursion: its code cannot move while it is read
  (`tests/test/tanoninner2.pp`). The compiler did not come to an end;
- a call of a routine beside the anonymous function from a named routine inside it, and a pointer to such a routine
  (`tests/test/tanoninner4.pp` and `tanoninner3.pp`). The anonymous function itself could not make the call before
  either. The same holds for a routine that the anonymous function itself converts to a function reference, such as in
  `Use(@F, F())` (`tests/test/tanoninner7.pp`). When the routine beside it used no variables of the outer routine, this
  worked; move it out of the outer routine. When it did, the program used a wrong address;
- a `goto` out of the anonymous function in every case, where some jumped to a wrong place, also with the mode switch
  `nonlocalgoto` and out of two routines (`tests/test/tanoninner5.pp` and `tanoninner6.pp`).

The smoke row `<target>:inneranon` (`SMOKE_INNERANON`) does this at `-O2` with local variables, parameters and `Self`,
one and two levels deep, in a routine and in the main program, with routines called by name before and after, inline
routines and open arrays, and after the outer routine has returned.

## Records of a one-element array on AArch64

0305 (issue #168): from `-O2` the compiler can keep the value of such a record in a floating-point register although it
arrives in an integer register. It moved the value with `ins d0[0],x0`, which the assembler refuses, so the build
stopped; it uses `fmov` now. The smoke row `<target>:onefield` (`SMOKE_ONEFIELD`) runs on AArch64 at `-O2`.

## Calls and callbacks with libffi

0307 (issue #165): on x86_64 Linux and macOS, on AArch64 and on most other processors the `Rtti` unit calls and makes
routines only with a manager from another unit, such as `ffi.manager` of the package `libffi`. That unit decided on its
own what is passed by address and what is returned in memory, and was wrong for static arrays, objects, sets, short
strings, Variants and many records. It now decides as `push_addr_param` and `ret_in_param` of each processor's
`cpupara.pas` do, which are different for each processor; the comments in `ffi.manager.pp` name them. A change to those
functions needs the same change there.

`libffi` knows only C types. So the unit describes a record or array by the registers that it needs, and not by its
fields. On AArch64 the caller gives a routine the address of a copy of a large record, Variant or open array, which
`libffi` does not make; the unit makes it. The types of a call and of a callback are freed now. On i386 the unit serves
the conventions `cdecl` and `stdcall` only. `register` stays with the `Rtti` unit, and `pascal` with no manager, since
`libffi` puts the arguments of both at wrong places on the stack. A value of up to 16 bytes with a `bitpacked` field
raises `EInvocationError` on x86_64 Linux and macOS: the type information does not say where its fields are. Nor does it
say that a record of `Single`s or `Double`s is aligned to 16 bytes, as with `{$codealign recordmin=16}`: the compiler
passes such a record in one register of 16 bytes there, and the unit in two of 8, so its second half is wrong.

`ffi.pp` uses the ABI O32 on 32-bit MIPS, as the compiler does, where N32 was the default. Its record `ffi_cif` has the
fields that `libffi` adds on MIPS, RISC-V and AArch64 Windows; without them `ffi_prep_cif` wrote behind the record.

The smoke rows `<target>:fficall`, `<target>:fficdecl` and `<target>:ffiprop` (`SMOKE_FFICALL`, `SMOKE_FFICDECL`,
`SMOKE_FFIPROP`) run the programs of `rtticall` and `rttiprop` with `ffi.manager` on macOS, whose SDK has `libffi`;
`fficdecl` is `fficall` with the convention `cdecl`, which returns static arrays another way on AArch64. A build has no
`libffi` for its other targets. On i386 the rules for small records on Windows, FreeBSD, OpenBSD and macOS are taken
from the compiler's source and were not run. By hand, the three programs ran without a wrong value with `libffi` 3.4.6
on x86_64, i386 and AArch64 Linux and on 64-bit Windows. On i386 only `fficdecl` tests `ffi.manager`: the `Rtti` unit
makes the calls of the other two itself. 0311, 0312, 0315, 0318 and 0319 corrected what was left on 32-bit ARM, MIPS,
PowerPC and SPARC64 (issue #172).

## Records with floating-point values on RISC-V and LoongArch

0309 (issue #171): the C ABIs of 64-bit RISC-V and LoongArch pass a record of one floating-point number like the number,
and a record of two values, one of them a floating-point number and the other one a floating-point number or an integer,
in a register for each value. When too few registers are free, the record goes to integer registers and the stack as its
bytes. The compiler did this differently:

- at a record of one `Double` or `Single` it stopped with internal error 2002090904 (RISC-V) or 2022111939 (LoongArch)
  when all eight floating-point registers were used;
- on RISC-V every record of two values went to integer registers;
- on LoongArch a record of two values had a register for each when both were direct fields, but not when they were in a
  nested record or an array. An address counted as an integer, which it is not for the ABI. With too few registers, one
  half went to a register and the other to the stack;
- on both, a plain number went to the stack when an integer register was free.

On RISC-V, a `Single` that has padding behind it is now loaded so that the upper half of its register is set, as the ABI
says. On 32-bit RISC-V, a `Single` and a record of one `Double` go to integer registers when no floating-point register
is free, with the ABIs ILP32F and ILP32D. That was not tested: Linux programs for it use the ABI ILP32 here, which has
no floating-point registers for arguments.

`ffi.manager` describes a record of one number to `libffi` as the number, because `libffi` 3.4.6 uses a floating-point
register for such a record even when none is left, and a record of two values as these values. The type information does
not name a variant part, so the unit passes a record with one as a record without. On LoongArch, `libffi` writes 8 bytes
for each integer of a structure, so the unit takes such a result in a buffer of its own.

Both sides of a call have to agree: compile units again that pass such values. The Pascal convention changes with
`cdecl`, since the compiler uses one set of rules for both. The smoke row `<target>:fpargs` (`SMOKE_FPARGS`) calls
functions through types that have the same registers in another form, so it checks the ABI without a C compiler.

## Records with variants from another unit

0310 (issue #173): `trecorddef.isunion` says that a record has a variant part, so that some of its fields share their
memory. The parser sets it, but a unit did not store it: for a unit or program that uses the type, the fields lay one
after the other. Two things went wrong without a message:

- from `-O3`, on every processor, the compiler keeps the fields of a local record in registers of their own during a
  `while` or `repeat` loop (`_optimize_record_writes` in `compiler/optloop.pas`). It leaves out records with variants,
  but not one whose type is from another unit. Such a loop wrote one field and read the old value of the other one;
- on PowerPC64, RISC-V and LoongArch such a record can count as a record of one or two numbers, which has registers of
  its own. The program then passed it in another register than the routine in the unit expected.

The unit now has this for each record, and where the variant part starts, and `CurrentPPULongVersion` is 37. Units from
before are compiled again where their source is found, and are refused otherwise.

The smoke row `<target>:variantrec` (`SMOKE_VARIANTREC`) uses such records in loops at `-O3`, and as parameters and
results. `smoke.sh` compiles the program a second time, when it uses the stored unit.

## Arguments and results of C functions on other processors

0311 (issue #174): on five processors some values were not where the C compilers put them, in calls and in callbacks.

| processor | before | the C ABI |
|---|---|---|
| PowerPC, PowerPC64 (big-endian), SPARC64 | a number smaller than its place on the stack was at the start of it | at the end |
| PowerPC64 (big-endian) | a record smaller than 8 bytes on the stack was at the start of its place | at the end |
| PowerPC | `Int64` and `Double` on the stack were at any multiple of 4, and a `Double` there used up integer registers | at a multiple of 8, and it uses none |
| MIPS | every record of 8 bytes was at a multiple of 8 | only one with a field that needs it |
| m68k Linux, `cdecl` results | a record of 8 bytes or of one `Double` was in memory, and one of a `Single` in `d0` | in `d0` and `d1`, or in `fp0` |

A record of 8 bytes with a part of 3, 5, 6 or 7 bytes, such as a record of three bytes, stays in memory on m68k, as gcc
uses registers only when each record and array inside has 1, 2, 4 or 8 bytes.

On m68k, `a_loadfpu_ref_cgpara` pushed a `Double` by decrementing the register that its address is based on. For a
variable directly below the frame pointer that was the frame pointer itself, so the routine went on with a wrong one and
crashed. It uses a register of its own now. This had nothing to do with C functions.

A generated test with 578 calls between Pascal and gcc in both directions, with integers, floating-point numbers and
small records, had 214 wrong on PowerPC64 and 76 on MIPS, and crashed on PowerPC and m68k. It has none wrong now, at
`-O-` to `-O3`. The smoke row `<target>:cargs` (`SMOKE_CARGS`) needs no C compiler: it calls functions through types that
have the same places in another form.

## Type information on 32-bit ARM and MIPS

0312 (issue #172): on these processors the compiler aligns the data that follows a type's name to 8 bytes, as it can
hold an `Int64` or a `Double`, and lists of addresses to 4. The units read two of them with the other alignment, so the
result depended on the length of the names:

- `TTypeData.RecInitData` of the `TypInfo` unit, which has the managed fields of a record. `IsManaged` was `False` for
  some records with a string or a dynamic array;
- the parameter types of a method type in the `Rtti` unit. `GetParameters`, `Invoke` and `CreateImplementation` used
  whatever was behind them.

`ffi.manager` had the first fault, too, for the fields of a record. On MIPS it passes the address of a result in front
of `Self` now, as the compiler does, and on m68k Linux it returns small records of `cdecl` functions as 0311 does. The
smoke row `<target>:rttialign` (`SMOKE_RTTIALIGN`) reads both kinds of type information for names of several lengths.

## SPARC64 programs with a shared library

0313 (issue #175): `_dynamic_start` in `rtl/linux/sparc64/si_prc.inc` is where a program starts that uses a shared
library but not the C library. It was empty, so the processor ran on into the code behind it and the program hung. It
stores the exit routine that the dynamic linker passes in `%g1` and goes to the normal start, as on other processors. A
build has no dynamic linker for its cross targets, so the smoke row `<target>:dynstart` (`SMOKE_DYNSTART`) reads the code
of the routine and looks for that store. A program that uses `libffi` was run by hand.

## Elements and parts of fields in small records

0314 (issues #176 and #191): from `-O2` the compiler keeps a small local variable in a register. An element of an array
can be used there when its index is constant and it has the size of the register, so `tvecnode.pass_typecheck` in
`compiler/nmem.pas` let such an array stay in a register. The check did not ask whether the array is a field of a
record. That field is only a part of the record's register, and `compiler/ncgmem.pas` copies it to memory first. A
value written to the element went to that copy and was lost, without a message:

- in a record with an array of one integer, pointer or class reference of the register's size, also nested or beside
  other fields. `Double` was affected on 64-bit processors and `Single` on 32-bit ones;
- an `array[0..0] of LongInt` on MIPS, m68k and PowerPC stopped the compiler with internal error 200310095, since the
  code took the upper register of a pair that is not there.

The same happened to a part of any other field that belongs into no integer register: of an object, a short string or a
record of three bytes. On PowerPC and big-endian PowerPC64 the record could have other fields, too, also in 3.2.4 (its
patch 0032); on the others only an object as the one field was affected. `tcgsubscriptnode` in `compiler/ncgmem.pas`
makes the copy.

Such a record stays in memory now, as in 3.2.4 for arrays. An array that is a variable of its own can still be in a
register, unless it is bitpacked.

From `-O3`, `_optimize_record_writes` in `compiler/optloop.pas` keeps the fields of a local record in registers of their
own during a `while` or `repeat` loop. It did so with small arrays, objects, short strings and records of three bytes as
well, and what the loop wrote to a part of them was lost. It leaves out these fields now. The same went for a field that
the loop uses through a typecast to such a type, as in `LongRec(R.I).Bytes[0] := 1`: the type check does not run again
for the new registers. `make_not_regable` now marks a field that has to stay in memory. A character of such a string,
`TShort(R.I)[1]`, stopped the compiler with an access violation.

The smoke row `<target>:elemreg` (`SMOKE_ELEMREG`) writes and reads arrays of eight types at `-O3`, alone, in records
and in loops, and parts of the other fields in variables, parameters, results and loops.

## The C ABI of SPARC64

0315 (issue #177): the SPARC V9 ABI gives each argument one or more places of 8 bytes, and the place decides the
register. The first six places have an integer register, and the first sixteen a floating-point register for a `Double`
or two for a `Single` each. The compiler counted both kinds of registers separately, so these values were elsewhere:

- a `Double` or `Single` after the sixth argument was on the stack, not in `%d12` to `%d30`;
- a record with floating-point fields was in integer registers. Now each such field is in the floating-point register of
  its place. The ABI does not do this for fields in arrays, in a variant part and in packed records;
- a record whose size is no multiple of 8 was at the end of its place, not at the start. This includes one that starts
  with a floating-point number and ends in the middle of a place, as with `{$packrecords 2}`;
- the address of a result larger than 32 bytes was at a fixed place on the stack, not the first argument;
- a `Double` as a variable argument was in a floating-point register, not in an integer register;
- a record aligned to 16 bytes could start at any place. It starts at one with an even number now.

A `Single` can now be in the second half of the register of a `Double`. `trgcpu.add_edge` in
`compiler/sparcgen/rgcpu.pas` tells the register allocator that the two exclude each other. The Pascal convention
changes with `cdecl`, since the compiler uses one set of rules for both. Compile units again that pass such values.

One case stays different from gcc: a record of one number that `align` makes larger, as an argument after the sixth
place. gcc reads it from memory. clang and the text of the ABI use the floating-point register, and so does Free Pascal.

A generated test with 786 calls between Pascal and gcc in both directions did not get to its end before. It has no wrong
value now, at `-O-` to `-O3`. The smoke row `cargs` has one case or more for each point of the list.

## Floating-point fields of packed records on SPARC64 and MIPS

0316 (issue #178): a field of a packed record can be at any address, and these processors stop the program at a
floating-point load or store that is not aligned. `a_loadfpu_ref_reg` and `a_loadfpu_reg_ref` go through an aligned copy
in that case, as the loads and stores of integers do. The change is in code that 32-bit SPARC uses as well, for
addresses that are no multiple of 4; no row checks that processor. The smoke row `cargs` writes and reads such a record.

## Byte and word stores on MIPS

0317 (issue #182): `TCpuAsmOptimizer.PeepHoleOptPass1Cpu` in `compiler/mips/aoptcpu.pas` removes an `andi` that cuts a
value to 8 or 16 bits when the next instruction stores only these bits. A missing pair of parentheses left out, for
bytes, the test that the store writes the register of the `andi`. From `-O2`, the store of another variable then wrote
the value that was to be cut. The smoke row `<target>:zeroext` (`SMOKE_ZEROEXT`) stores two such values one after the
other. It fails without the patch on MIPS; SPARC64 and PowerPC64 pass it either way and are there as big-endian
controls.

## Packed and nested records in C functions

0318 (issue #183): in C a packed record has the alignment of its packing. On ARM and MIPS the compiler started one whose
first field needs a multiple of 8 at an even register, in `cdecl` and `cppdecl` routines too. `is_aligned_to_8` in
`compiler/paramgr.pas` decides it for these conventions now, from the fields and the packing of each record inside; the
others are as before. On big-endian PowerPC64 and on m68k, a record of an empty record and one `Double` or `Single` is
passed or returned like the number, since the C compilers ignore the empty record. RISC-V and LoongArch had that
already.

A record that is aligned to 16 bytes (`end align 16`) starts at a multiple of 16 in the parameter area of PowerPC64, and
on the stack of RISC-V and LoongArch. For a routine with `varargs`, the last two started every value of more than 8
bytes in a register with an even number. The ABIs say this only for an alignment of 16, so C read a record of two
`Int64` from the wrong registers. `get_def_param_align` in `compiler/paramgr.pas` gives the alignment. For such a record
on their stack, RISC-V and LoongArch routines keep the stack pointer at a multiple of 16, as their ABIs ask for.

A record of one `Double` or `Single` that `align 16` makes larger is still passed like the number on RISC-V and
LoongArch. On big-endian PowerPC64 it is in integer registers, and so is such a result on m68k. `end align N` makes the
size of the record a multiple of N, as in C, for each packing: `packed record A: Byte; B: LongInt; end align 4` grows
from 5 to 8 bytes.

A generated test with 818 calls between Pascal and gcc in both directions had 18 wrong on ARM, 20 on MIPS, 37 on
PowerPC64 and 6 on m68k. One with 498 calls and other records had 36 wrong on PowerPC64, and 6 each on RISC-V and
LoongArch, which are only the records aligned to 16. Both have none wrong now. A third one with 642 calls and records
that `align` makes larger had 8 wrong on RISC-V and 8 on LoongArch, 138 on PowerPC64, and crashed on m68k and SPARC64.
It has none wrong now, but for 29 on SPARC64 that are the [case named above](#the-c-abi-of-sparc64). The smoke row
`cargs` has these cases.

## Records on the stack of ARM macOS

0321 (issue #197): on ARM macOS and iOS, numbers on the stack take only their own size, so a `Byte` can be right behind
another. The compiler did the same with records. clang gives a record of up to 16 bytes one or two places of 8 bytes,
which start at a multiple of 8. Only a record of one to four floating-point numbers of one type is placed like the
numbers. So a C function got wrong values for a record behind a `Byte`, and for a parameter behind a record whose size
is no multiple of 8. A Pascal routine that C calls got them wrong the same way. The compiler does as clang now, in
`compiler/aarch64/cpupara.pas`. The Pascal convention changes with `cdecl`, since the compiler uses one set of rules for
both. Compile units again that pass such records.

Records with a size and an alignment that are multiples of 8, such as `NSRange`, were right and do not change. Neither
do `CGPoint`, `CGRect`, records of more than 16 bytes and values in registers.

The `libffi` of macOS places records as the compiler did. `ffi.manager` now describes such a record to it as one or two
numbers of 8 bytes, so the `Rtti` unit's calls and callbacks have the layout of clang too. Code that calls `ffi_call`
itself still gets the layout of `libffi`.

In random tests with 28 types of records, 246 to 282 of 600 calls between Pascal and clang were wrong. None is wrong
now, directly or through `Rtti`. The smoke row `<host>:crecord` calls C functions with 25 types.

## Frame information on x86

0325 (issue #194): `.debug_frame` tells a debugger where the caller's stack frame and registers are, at each instruction
of a routine. On x86_64 and i386, a routine without a frame pointer pushes the registers that it has to keep and
allocates its local variables after that. The compiler wrote the places as if the local variables came first, and it
changed the rules of a routine's exit one instruction too early, or not at all. A routine that stores these registers
in its frame, as those with a frame pointer on x86_64 and most on i386 Linux do, did not say where. On Windows, a
`finally` block, which has the frame pointer of its routine, had the rules of a routine with a frame pointer of its own,
and on 32-bit Windows a routine with more than 20 KB of local variables did not say where it keeps `edi` while it
allocates them. So a debugger showed wrong registers for the callers, and at some instructions a wrong caller.

The code of programs does not change. The object files of the RTL for x86_64 and i386 on Linux and Windows, and the
assembler code of the RTL for x86_64 and i386 macOS, are the same with and without 0325, except for the frame
information.

A checker followed the stack pointer through a program with `SysUtils` and `Math` and compared it with the frame
information, for the caller's stack frame and for each register that a routine pushes or stores in its frame:

| system | wrong before | with 0325 | with 0325 and 0326 |
|---|---:|---:|---:|
| x86_64 Linux | 1,941 of 4,471 | 2 | 1 |
| i386 Linux | 2,920 of 4,518 | 29 | 15 |
| x86_64 Windows | 337 of 526 | 1 | 0 |
| i386 Windows | 394 of 540 | 7 | 3 |

These are left:

- a routine in assembler that moves the stack pointer itself, such as the system calls on i386;
- on 32-bit Windows, a `finally` block while it pushes the parameters of a call, which its rules do not count;
- on 32-bit Windows, a routine without a frame pointer while it allocates more than 20 KB of local variables in a loop.

On x86_64 Windows a routine also keeps `xmm6` to `xmm15`. `.debug_frame` does not say where; the tables of Windows do.

0326 (issue #200): the optimizer can remove a stack frame, and its rules stayed. With `-O4`, a call at the end of a
routine becomes a jump, and the instruction that aligned the stack for the call goes. An instruction that sets a frame
pointer goes when nothing uses that pointer. Now the rules go with the instructions, and the code of programs does not
change. With `-O4` and 0325 alone, 971 of the 4,471 routines on x86_64 Linux were wrong, and 4,795 of the 32,125 of
GocciaScript's script loader. With 0326 it is the one in assembler, and none. The optimizer of 3.2.4 does not remove
these instructions.

The smoke row `<host>:frameinfo` does the same check with a smaller program for x86_64 and i386 Linux.

## What 0307 and 0312 left

0319 (issue #172): the type information of `type TMoney = type Currency` has its kind of floating-point type at the
place of a record of its own, as for the other types, so `FloatType` is right on processors that need aligned data. The
methods and properties of a record without field information are found there, too. `ExtendedFieldCount` of the
`TypInfo` unit read 4 bytes, but the compiler stores the number of fields in 2, so on x86_64, i386 and m68k a record
without fields had the number of its methods in the upper half (issue #187).

In `ffi.manager`, on MIPS a dynamic array is passed by address, and a floating-point number behind an empty record in
integer registers, as the compiler and gcc do. On SPARC64 it passes an empty record by address, and a number in an array
as an integer, as 0315 does.

On ARM and MIPS the unit passes a packed record to a `cdecl` routine at a multiple of 4, as 0318 does. The type
information does not say that a record is packed. The unit sees it only where a record that could need a multiple of 8
has a size that is none, or a field that is not aligned. It looks at each record inside on its own, so an `Int64` beside
a packed record keeps its alignment. These cases can still be passed at the wrong place:

- a packed record without these signs, such as one of a single `Double`, to a `cdecl` routine on ARM and MIPS;
- a record with `align 16`, on every processor where its place depends on that. The type information does not have it;
- on SPARC64, a record with floating-point fields in front of its variant part, which the unit takes for one of
  integers.

## Calls that leave the stack as it was on m68k

0327 (issue #204): the caller of a C function removes the arguments from the stack. On i386 the called function removes
the address of a result in memory itself, so `tcgcallnode.pass_generate_code` in `compiler/ncgcal.pas` counted 4 bytes
less. On m68k no called function does that, neither one of gcc nor one of Free Pascal, and on Linux the address of a
record is in a register. Each `cdecl` call with a result in memory left 4 bytes of its arguments on the stack, and a
loop of a few million crashed. Now the caller removes all of them. The smoke row `cargs` compares the stack pointer
before and after such calls.

## Calls of the Rtti unit on SPARC64

0328 (issue #172): `ffi.manager` describes a call to `libffi`, and on SPARC64 these values arrived wrong or the program
crashed:

- packed records with floating-point numbers. The compiler passes them in integer registers. `libffi` also rounds the
  size of such a record up, so a result was written behind its end. The unit sees that a record is packed only where a
  field is not aligned, or the size is not a multiple of the largest alignment of its fields;
- small sets, which are at the start of their register, like a record;
- Variants, which are in three registers;
- records with floating-point numbers in a call whose result nobody asks for, as of a property's setter. `libffi` does
  not load the registers then, so the unit asks for the result;
- records of 9 to 16 bytes in a callback, as one of the last arguments in registers. `libffi` reads the wrong registers
  there, so the unit takes each half as an argument of its own.

The programs of the smoke rows `fficall`, `fficdecl` and `ffiprop` now run without a wrong value on SPARC64, MIPS,
PowerPC, 32-bit ARM, AArch64, 64-bit RISC-V and LoongArch Linux at `-O2`, and on the first three also at `-O-`, `-O1`
and `-O3`, with `libffi` 3.4.6 under QEMU. A generated program passes 18 types of records behind 0 to 17 numbers, in
calls and callbacks. Of its 8,100 checks 6 fail on SPARC64, all of the first case below. A build has no `libffi` for
these targets, so there is no smoke row for them. These limits are left:

- on SPARC64, a callback gets a `Single` behind a `LongInt` in the same 8 bytes wrong if they are the last ones in
  registers;
- on SPARC64, a packed record without these signs, such as one of a single `Double`, still arrives wrong;
- on m68k, `libffi` has no calls with Free Pascal's own convention `register`. `cdecl` works;
- on MIPS, PowerPC and SPARC64 the `Rtti` unit has no `TVirtualInterface`, as upstream.

## Numbers at an odd address on MIPS and SPARC64

0329 (issue #212): these processors stop a program at a load or store that is not aligned, so the compiler takes a field
at an odd address, as in a packed record, apart into bytes.

- On MIPS, `TCg64MPSel.a_load64_reg_ref` in `compiler/mips/cgcpu.pas` shifted the two registers of a 64-bit number to
  store it. From `-O2` on they can be the registers of a variable, which then had a wrong value after the store. Now the
  compiler shifts copies.
- On SPARC64, a signed 32-bit number was put together with an upper half of 0, and the step to 64 bits takes the
  register as it is. A negative number read as an `Int64` was 2^32 too large. Now
  `TCGSparc64.a_load_ref_reg_unaligned` in `compiler/sparc64/cgcpu.pas` extends the sign.
- On both and on 32-bit SPARC, `a_load_reg_ref` stores with the size of the field. It passed the size of the value on
  too. By the source, storing a 32-bit value in a 16-bit field would then have written 4 bytes on MIPS, storing a
  16-bit value in a 32-bit field only 2, and for a value of one byte the routine would have called itself without end.
  No program is known that did any of this.

A generated program stores and reads each pair of the eight integer types up to 64 bits, 1,536 checks: before, 320 were
wrong on MIPS from `-O2` on and 12 on SPARC64, now none at `-O-` to `-O3` and `-Os`. The smoke row `copysize` has one
number of each kind.

## Generics in expressions, in mode Delphi

0336 (issue #215): `Name<Type>` was read as a generic only where the name was the whole left operand of a comparison's
`<`, and nothing but calls and members came after the arguments. `N + TMath.Same<LongInt>(1)`, `-TBox<Word>.Size` and
`TMath.Same<LongInt>(1) + N` gave an internal error, a syntax error, or no code at all without a message. Now `factor`
in `compiler/pexpr.pas` reads the type arguments directly behind the name, and then what follows them.

The `<` can also be a comparison, as in `TMath.Over < 41`, when something that is not generic has the same name. Then
the compiler reads the right operand of the `<`. If that is a type and a `>` or a comma follows, it goes on with the
generic. Otherwise it gives the operand to the comparison.

As before, a constant from a unit that comes later in `uses` hides a generic with the same name. If something that is
not generic has the name too, `TMath.Over<Word>(1)` works, but `TBox<Word>=` and `TBox<Word>>` without a space are read
as a comparison with `>=` or a shift.

Another type with the name of a generic, as `TItem = TOther` with a `TItem<T>` in a used unit, made the compiler search
the generic under the name `TOther` in expressions. It also forgot names that only a generic has when a class with a
generic member went out of scope, so `TItem<Word>` could stop working later in the same program. Both are fixed, in
`pexpr.pas` and `pgenutil.pas`.

A generic method that a `with` statement finds, as in `with M do N := Inst<LongInt>(2)`, ran with the `Self` of the
method around it instead of `M`, or with none, and there was no message. Now it gets `M`, also when an anonymous
function inside the statement calls the method. In modes other than Delphi, `TMath.Same<LongInt>(1)` without
`specialize` is now an error everywhere. It gave no code in some places.

0337 (issue #216): the name of a generic routine without its type arguments, used as a value, stopped the compiler with
`EListError` and no line number. `tloadnode.pass_typecheck` in `compiler/nld.pas` took the first routine of a symbol
that has none. Now it reports the error that 3.2.4 has.

Of 73 expressions with generics, 15 compiled and ran right before, now 72. The last one is `@TMath.Same<LongInt>`, the
address of a generic routine, which the compiler does not support in any mode. The smoke row `genexpr` has 92 checks of
this kind.

## A library's start files on Linux

0338 (issue #219): the compiler linked a library with GCC's `crtbeginS.o` and `crtendS.o` only when it was compiled with
`-Cg`. A library sets that by itself on x86_64 Linux, but not on several others, such as AArch64, i386 and ARM. There
it took `crtbegin.o` and `crtend.o`, which are for programs. A handler that such a library gave to C's `atexit` then ran
at the end of the program, when the library was gone, and the program crashed. With the `crtbegin.o` of GCC 7.5, the
library also had text relocations. `compiler/systems/t_linux.pas` now takes the files for libraries whenever it links a
library. The generated code and programs stay the same. The smoke row `<host>:libexit` (`SMOKE_LIBEXIT`) checks it.

## Thread variables of ARM libraries and `-Cg` programs

0339 (issue #220): two mistakes on 32-bit ARM Linux. A library that has thread variables crashed when it was loaded. The
compiler gave each access a TLS descriptor for the variable, and GNU ld (2.42) loses the offset of such a descriptor
when its symbol is global but not exported, as a library's thread variables are. It does the same with C code of
`-mtls-dialect=gnu2`. `compiler/arm/narmld.pas` now asks for the descriptor of a local symbol, `FPC$TLSBASE`, which each
unit with such an access defines in its own thread variables, and adds the distance to the variable, a constant that the
linker knows. That is four instructions more for each access in libraries, in code of `-Cg`, and in the run-time library
and the packages, which are built for programs and libraries alike and have 597 such accesses. The older way,
`__tls_get_addr`, would not do: a program without the C library has no such routine.

The second mistake: with `-Cg`, `compiler/arm/cgcpu.pas` took the constant with the place of a thread variable for the
offset of a GOT entry, so a program ended with runtime error 216. 3.2.4 has neither: it keeps no thread variables in TLS
sections on ARM. The smoke rows `arm-linux:tlslib` and `<target>:tlspic` check the two.

A library of Thumb code (`-CIthumb`) needs patches 0367 and 0368 as well.

## Int64 variables beside a 32 KB boundary on MIPS

0340 (issue #221): the compiler reads and writes an `Int64` in two halves, or in bytes at an odd address. It took the
high part of the address of the first byte for all of them and added the low part of the address of each. An address
that has 32 KB or more in its low 16 bits belongs to the next high part, so a variable across such a place had its
second part read and written 64 KB lower. Only a variable that is not at a multiple of 8 can lie there, such as one in
a packed record or one that `{$CODEALIGN VARMAX=4}` moved, and only the linker decides which one does.
`compiler/mips/cgcpu.pas` now takes the address of a global `Int64` into a register first, one instruction more. It
does so for all of them, because the alignment that the compiler knows is that of the type, not of the place. Only a
symbol of position-independent code (`-Cg`) that is not local stays as it was: its address comes whole from the GOT. The
smoke row `edge64` lets the linker put four variables beside such places. 3.2.4 has the fix as its patch 0045.

## Records of floating-point numbers and arguments behind the registers

0341 to 0343 are from a comparison with gcc of functions with records of many shapes. Each side was compiled by one of
the two compilers and called the other.

0341 (issue #228): the C ABI of AArch64, and that of ARM with hard float, puts a record of one to four `Single` or
`Double` in floating-point registers. `compiler/armgen/armpara.pas` added up the numbers of all fields, also of a
variant part, whose fields share memory. A vector that can be used as `X, Y` or as an array then looked too large and
was in integer registers, so C read other numbers. It also compared the types themselves, so a record of a `Double` and
a `TDateTime` was in integer registers too. The number now comes from the end of the last field, and the size of the
numbers counts. `packages/libffi/src/ffi.manager.pp` follows the same rule. It also gave up on a record whose variants
have more than 64 numbers in all, so a call with one failed on x86_64; it now lists the numbers of one kind at one place
only once. 3.2.4 has it as its patch 0046, where `ffi.manager` passes all records in integer registers with ARM's hard
float, as that compiler does. The smoke row `cargs` checks the compiler on AArch64, and `fficall` checks `ffi.manager`
on AArch64 and x86_64 macOS.

0342 (issue #229): with `-CaEABIHF` on ARM Linux, `compiler/arm/cpupara.pas` did not start a `Double` on the stack at a
multiple of 8, and it split a record between registers and the stack also when a floating-point argument was already on
the stack. It could spread a record of `Single` over registers that do not follow each other. Without the optimizer, a
`Double` variable for the stack ended in internal error 2009112902. The compiler now takes the first free registers that
follow each other. 3.2.4's patch 0047 corrects the places on the stack. It still has records of floating-point numbers
in integer registers with this ABI, which is a missing feature of 3.2. The run-time library that the toolchain ships for
ARM is soft-float, so no smoke row checks this patch; the program of `cargs`, built with `-CaEABIHF`, does.

0343 (issue #230): on x86_64 Linux and macOS, a record of up to 8 bytes with `align 16` has only padding in its second
half, which has no register. The compiler stopped with internal error 2010060302 for a function that returns one, and it
could stop with 200410104 for a parameter. `compiler/x86_64/cpupara.pas` now ends the result before the padding, and
`compiler/symdef.pas` does not let the optimizer keep such a record in two registers. 3.2.4 has the same as its patch
0048, though it has no `align`.

Two such records still differ from gcc. On 64-bit RISC-V, a record of one `Double` with `align 32` is in memory here and
in a floating-point register with gcc. On SPARC64, a record of a `Double` with `align 16` behind the sixth argument is
in other registers.

## Types in the header of a generic routine

0344 (issue #231): the types in the header of a generic routine can belong to its local symbol table. One is
`specialize TGet<T>` in `generic function Make<T>: specialize TGet<T>`, with `TGet` a `reference to function`.
`free_localsymtables` in `compiler/pmodules.pas` freed that table when the unit was finished, and a program compiled in
the same run then read the freed type. What the memory held by then decided whether the compiler crashed, reported a
false error or worked. The table of a generic routine now stays, as that of an inline routine does. The smoke row
`genheader` compiles such a program into 60 directories with names of different lengths, which moves the memory. 3.2.4
has no function references.

## Interfaces with type information on WebAssembly

0345 (issues #223 and #232): WebAssembly has no code that is written at run time, so `compiler/symcreat.pas` writes
Pascal source for each interface with type information. That is a hidden class, which `TVirtualInterface` uses, and a
routine for each method, which `Rtti` calls. It asked an interface without a parent for its parent, which ended in
internal error 200306067. Only a CORBA interface can have none, and Free Pascal's own test `tthunkcl4` has one. It wrote
the source also for a generic itself, which is not a type, and named a specialization `IBox<system.LongInt>`, which the
scanner cannot read there. The source now has the name of its symbol. A name with 46, 60 or 62 characters became
garbage, because the length byte was taken for a character. Two types whose names differ only in punctuation could give
one identifier, and `IValue<-1>` gave none that is valid. An identifier now has the unique id of the type and only
letters, digits and underscores. A method with a parameter or result of a type in a
class or record failed too, because the source had `^TOuter.TInner`, which Pascal does not have. The smoke row `intfinfo`
checks all of these. 3.2.4 does not write such source.

## Doubles made from singles on x86

0346 (issue #238): from `-O2`, `OptPass1_V_Cvtss2sd` in `compiler/x86/aoptx86.pas` removes a conversion of a single to a
double and back, `cvtss2sd a,b` and `cvtsd2ss b,a`. With AVX it also makes a copy of the two when the second single goes
to another register. It did not check whether the double in `b` is used later. Such a use read the number that was in
the register before. The pair now stays when the double is still used. With `-CfAVX`, short and ordinary code is hit,
such as `Exact := A; Back := Exact;` with a use of `Exact` after it. Without it, whether a program is hit depends on the
registers its variables get. So the smoke row `<target>:keepvalue` (`SMOKE_KEEPVALUE`) has a routine that was found with
random programs, and `<target>:keepavx` (`SMOKE_KEEPAVX`) has two short ones. The run-time library and the packages have
no such pair, neither for x86_64 nor for i386, which has these instructions only with `-CfSSE2` or later. 3.2.4 does not
have the optimization.

## Waits for an RTL event on Linux

0347 (issue #208) is upstream's `3fac7902b8`, which is newer than the base. `RTLEventWaitFor` with a timeout computed
the end of its wait from the wall clock, so the wait was longer when the machine's time was set back, and shorter when
it was set forward. On Linux the event now uses the monotonic clock, as the events of `BasicEventCreate` already do. A
wait also ends on an error of `pthread_cond_timedwait` other than a timeout. Before, it was repeated without end. The
smoke row `<target>:rtlevent` (`SMOKE_RTLEVENT`) reads from the kernel which clock a waiting thread sleeps on, because a
test must not change the machine's time. macOS is not affected (the issue has the measurement). 3.2.4
computes the end of the wait from the wall clock, too, and is left as it is for now.

## Numbers in SSE registers on i386

0348 (issue #242): the compiler adds calls of its own, such as the one of `Move` that copies a larger record, and the
lookup of a thread variable on Windows and in position independent code. `tcg.allocallcpuregisters` tells the register
allocator which registers such a call overwrites. For i386 it left out the SSE registers, together with the FPU
registers, which the allocator does not manage there. With `-CfSSE2` or later, and for `Single` with `-CfSSE` too, a
number in one of them was lost: a variable from `-O2` on, and an intermediate result of an expression at any level. An
`asm` block without a register list had the same fault. x86_64 names the registers and is not affected, on Linux, macOS
and Windows. The run-time library and the packages for i386 are the same with and without the patch, because they keep
numbers in the FPU registers. The usual path of the thread variable lookup in the run-time library uses no SSE register.
So the smoke row `<target>:ssethread` (`SMOKE_SSETHREAD`) puts a function in front of it that overwrites them.
`<target>:ssemove` (`SMOKE_SSEMOVE`) copies a record. 3.2.4 has the fix as its patch 0052.

## A shift to the left and `and` on x86_64

0349 (issue #243): the peephole optimizer removes an `and` that clears only bits which a `shl` before it has cleared
already. It computed these bits as `-(Int64(1 shl N))`. For a shift by 31, `1 shl 31` is a negative `LongInt`, so the
mask lost its upper half. From `-O1` on, `(Q shl 31) and $80000000` with a 64-bit `Q` then kept the upper bits. An `and`
that stays gets a smaller constant, without the bits that are already 0. After a shift by 31, 32 or 63 this could be a
number that a 64-bit `and` cannot take, and the program did not compile, as with `(N shl 32) and not 7`. Now the mask is
computed in 64 bits, and the constant changes only when the new one fits. An `and` that clears nothing now also goes
away after a 64-bit shift by 33 to 62 and after a 32-bit one by 31. 32-bit shifts gave right numbers before. In the
run-time library and the packages, only the `gtk2` units `glib2` and `gtk2` change, where such a 32-bit `and` goes away.
The smoke row is `<target>:shland` (`SMOKE_SHLAND`). 3.2.4 does not have this optimization.

## `and` with a constant, two bit tests in a row and BMI instructions on x86

0350 (issue #244) corrects two rules of the peephole optimizer (`OptPass1AND`) for x86_64. One joins two `and` with
constants. A 32-bit `and` also clears the upper half of the register, but the rule took its constant as sign-extended
when a 64-bit `and` followed. From `-O2` on, `QWord(LongWord(Q) and $FFFFFFF8) and QWord(-16)` then kept the upper half
of `Q`. The rule had no regard for the size of a 16-bit or 8-bit `and` either, but no program is known where that went
wrong. The other rule turns `and` and `cmp` with the same power of two into `and` and `test`. It counted the bits of the
lower half of the constant only, so it took the 64-bit constant -2147483648, which has bits 31 to 63 set, for a power of
two. From `-O1` on, one of these bits was then enough for "equal". A test of 44,000 expressions with two operations and
constants around the limits of the sizes had 51 wrong results at `-O2` and one at `-O1` without the patch, and none with
it. The smoke row is `<target>:andconst` (`SMOKE_ANDCONST`). 3.2.4 has the first rule, too. No program is known that it
compiles wrongly, so it is left as it is.

0351 (issue #245) corrects `OptPass1Test`, which joins `test $x,v; jne @a; test $y,v; jne @b`. It joined them for two
different labels as well when one of the constants is -1, the test for "not 0". With -1 in the second test, the joined
one took the second jump where the first was right. From `-O1` on, for a `Byte` `B` of 8, `if (B and 8) = 0 then begin
if B = 0 then X else Y end else Z` did `Y` and not `Z`. With -1 in the first test, the second jump can never be taken,
but the rule removed the first one. That was seen from `-O2` on. The rule joins for different labels no more, and
removes the second jump in the last case. A test of 2,952 functions with two conditions had 58 wrong at `-O1` and 40
from `-O2` on without the patch, and none with it, on x86_64 and i386. The smoke rows are `<target>:bitjump`
(`SMOKE_BITJUMP`) at `-O1` for -1 in the second test, and `<target>:bitfirst` (`SMOKE_BITFIRST`) at `-O2` for -1 in the
first one, also with a jump past an assembler block. 3.2.4 does not have this rule.

0352 (issue #246) corrects the rule `MovOp2Op`. It puts the memory operand of a `mov` into the next instruction and
removes the `mov`, although that instruction could read the register in another operand too. `andn`, `shlx` and `shrx`
of BMI can do so, so a program needs an option such as `-CpCOREAVX2`, from `-O2` on. `L and not L` was then a number
that depended on what the register held before. The smoke row is `<target>:andself` (`SMOKE_ANDSELF`), which runs no
check on a processor without AVX2 and BMI. 3.2.4 does not have this rule.

0353 (issue #244) corrects a third rule of `OptPass1AND`. It removes an `and` before a `shl` that shifts out the bits
that the `and` clears. It took the constant 0 for such a mask. An `and` gets this constant from another rule when a
`shl` before it has cleared all of its bits, so `((Q shl 23) and 15) shl 8` was `Q shl 31` and not 0 from `-O1` on. On
i386 only 32-bit numbers had this fault, as in `((N shl 17) and 3) shl 10`. All 35,000 chains of three shifts, `and`,
`or` and `xor` with constants around the limits of the sizes are right at `-O1` to `-O3` with patches 0349 to 0353, on
x86_64 and i386. The smoke row `andconst` checks it. 3.2.4 has this rule, but not the one that makes the constant 0.

Patches 0350 to 0353 change no code in the run-time library and the packages, on x86_64 Linux, Windows and macOS and on
i386 Windows and Linux.

## `not` of a small number on WebAssembly

0354 (issue #247) corrects `not` of an 8-bit or 16-bit number on WebAssembly. There is no such instruction, so
`thlcgwasm.a_op_stack` uses `xor` with -1. It asked `maybe_adjust_op_result` afterwards whether the result must be cut
to its size, but named `xor` as the operation and not `not`, so it was never cut. `250 < Byte(not B)` was true for a `B`
of 25 at every optimization level. A variable in memory did not show it, but from `-O2` on, small variables are
WebAssembly locals, and those did. The operation that was asked for decides now. 110 short routines with all operations
of the four small types have the same results at `-O2` and `-O4` as at `-O-`. In the run-time library and the packages,
20 routines of twelve units get the instructions that cut the result. In all but one, the code after `not` cut it before
too, for example by storing it. `TPDFScanner.ParseHexString` compares it, and missed an error for one byte. The smoke
row is `<target>:notsmall` (`SMOKE_NOTSMALL`). 3.2.4 has no WebAssembly target.

## Numbers and sets that are known only after the type check

0355 (issue #252): `X in S` was `True` when `S` became the empty set after the type check, at every optimization level.
That happens when a routine with a set parameter is inlined and gets `[]`. `tinnode.simplify` in `compiler/nset.pas` has
a case for it with the comment "is always false", but created the constant 1. The smoke row is `<target>:emptyset`
(`SMOKE_EMPTYSET`). 3.2.4 does not have this case.

0356 (issue #251): the compiler replaces `A and 0`, `A * 0`, `A mod 1`, `0 shl A`, a comparison that a type decides
and, from `-O3` on, `A - A` by a constant while it parses. It then folded the operation around the constant like a
constant expression of the source. Such a value may be of any size, so `((A and 0) - QWord(3)) div 5` was -3 `div` 5,
and `(A - A) - QWord(18446744071562067968)` was an error. Now `mark_calculated_const` in `compiler/nutils.pas` looks at
each node that is replaced by a constant. If the node reads a variable, calls a routine or has a marked constant in it,
the new constant gets the mark `tnf_calculated`. An operation with a marked constant is folded in its own type, as for
a value that constant propagation finds. `SizeOf`, `High` and similar of a variable stay constant expressions of the
source. The mark is not stored in a PPU, whose format stays the same. The smoke row is `<target>:calcconst`
(`SMOKE_CALCCONST`).

## Wrong numbers with optimization on SPARC, MIPS, PowerPC, RISC-V and m68k

0357 to 0362 (issue #239) come from a comparison of programs that a generator had written, at `-O2` and `-O4` and
without optimization:

- 0357, m68k: at `-O4`, `Trunc` of a number that the optimizer knows gave code that did not assemble. The function has a
  32-bit result there, but the known value kept 64 bits.
- 0358, MIPS: `W - W` was not 0. The peephole optimizer replaced only one of two equal operands. The same rule lost the
  value of a pointer that is stored at its own address.
- 0359, 32-bit PowerPC: two right shifts after each other, as in `(B shr 3) shr 4`, stopped the compiler with internal
  error 2019050941.
- 0360, PowerPC64: a `Double` stored as a `Single` was cut instead of rounded, also without optimization, because `stfs`
  does not round. A negated `LongWord` kept bits above its 32. A product with `High(QWord)`, or another constant of
  which all bits are set, negated a register without a value.
- 0361, RISC-V: a routine wrote its temporary values over the floating-point registers that it had saved for its caller.
  Such a routine now leaves room for all of them, 96 bytes, also when it saves fewer. Two rules of the peephole
  optimizer no longer lose the value of a pointer that is stored at its own address, as in 0358. No program that this
  made wrong is known.
- 0362, SPARC64: the product of two `LongInt` values, the remainder of two `LongWord` values and `LongWord(S)` of a
  negative `ShortInt` or `SmallInt` kept bits above their 32. On SPARC and SPARC64, the optimizer moved a `Single` into
  a register that is half of a `Double` still in use, and `mod` without overflow checks tested an overflow flag that an
  earlier instruction had set.

0363 (issue #254) is for PowerPC and PowerPC64: an operation with two constants stopped the compiler with an access
violation. Such an operation is left when a routine with constant parameters is inlined and the result overflows: patch
0196 then leaves the calculation to run time. `load_left_right` in `compiler/ppcgen/ngppcadd.pas` now loads the first
constant into a register.

The smoke row `<target>:crossvalue` (`SMOKE_CROSSVALUE`) has a short routine for each. No row runs the part of 0361 for
32-bit RISC-V: it is for `-CfFD`, and the RTL does not compile for that yet (internal error 2017070902).
3.2.4 has 0358, 0360 and 0362 as its patches 0049 to 0051, and does not have the other faults.

## Waits with a timeout for semaphores and mutexes on Unix

0364 to 0366 (issue #248) correct `WaitFor` with a timeout of `TSemaphore` and `TMutex` in the unit `syncobjs`:

- 0364 is upstream's `db72483f48`, with the carry of the nanoseconds from `de57c783dd`. On Linux, a semaphore's timeout
  gave `wrError` instead of `wrTimeout`. For both, many waits ended at once with `wrError`, depending on the timeout:
  the C library refuses 1,000,000,000 or more nanoseconds, and without the carry a wait of 900 milliseconds reached that
  in nine of ten cases. `TMutex.WaitFor(0)` gave `wrError` for a locked mutex. On macOS, `TMutex.WaitFor` did not wait.
- 0365 is upstream's `22a700c587`. On Linux, the end of the wait is on the monotonic clock if the C library can do that
  (glibc 2.30 or later). So setting the time of the machine does not change it.
- 0366 is ours. A signal handler that runs during a wait for a semaphore does not end the wait. A timeout of 2^31
  milliseconds or more was negative. It is right now, also in the event of `cthreads` on 32-bit systems.

These commits are newer than the base. The smoke row is `<target>:semwait` (`SMOKE_SEMWAIT`). It does not change the
machine's time. No row runs the 32-bit part of 0366, since the program needs the C library and no build host is 32-bit,
nor the way for a C library without `sem_clockwait`, such as musl and a glibc before 2.30.
3.2.4 has neither class. It has the fault of the event on 32-bit systems, and is left as it is for now.

## Thumb code on 32-bit ARM Linux

0367 and 0368 (issue #258) make `-CIthumb` usable for programs and libraries:

- 0367: the compiler's own ELF assembler has no encodings for much of Thumb code. A program stopped with internal error
  2005091102, or got wrong calls. `compiler/options.pas` now takes the external assembler for Thumb code, and says so if
  `-Aelf` asked for the own one. The distance to the descriptor of a thread variable gets the bit that tells the linker
  that Thumb code reads it. In assembler source, the symbol for it is now a thread variable and not a function. Before,
  the assembler refused a library, or code with `-Cg`, that has thread variables. This hit ARM code with `-Aas` too.
- 0368: with `-Cg`, a routine added the program counter to `r12` with an instruction that Thumb code does not have, and
  with 8 instead of 4 for the distance of the program counter. Two rules of the peephole optimizer made invalid
  instructions of the new ones. A `case` with a jump table stopped the compiler with internal error 2013082101 or
  2013082102. Thumb-2 code now has the table, and older Thumb code compares instead. Thumb-2 code had the absolute
  address of an ordinary variable, and now takes it from the GOT.

The smoke row `arm-linux:tlslib` builds its program and library as Thumb code too (`SMOKE_THUMB`), for `ARMV5TE` and
`ARMV7A`, with and without `-Cg`. With `-Cg`, it looks for absolute addresses in the code.

## Thumb code before Thumb-2

0369 to 0388 (issue #259) correct Thumb code (`-CIthumb`) for processors that do not have Thumb-2. The compiler takes
`-CIthumb` for `ARMV4T`, `ARMV5T`, `ARMV5TE`, `ARMV5TEJ`, `ARMV6Z` and `ARMV6M` (Cortex-M0) there. Where a fault also
reaches other code, the list says so. 3.2.4 has several of these faults and keeps them.

- 0369: an address of a register, a second register and an offset lost the offset, so a program read or wrote the wrong
  element of an array. In `compiler/arm/cgcpu.pas`, the sum with the offset went into a register that nothing used.
- 0370: `not` of an 8-bit or 16-bit number was not cut to its size, as on WebAssembly before 0354.
- 0371: a rotation to the left went to the right. The code computed the other distance and then did not use it.
- 0372: with `$Q+`, a multiplication of 32-bit numbers did not report an overflow, because the `mul` of these processors
  gives only the lower half. The compiler now calls a routine of the RTL for it, as for other processors without such an
  instruction.
- 0373: a call through a pointer on ARMv4T, which has no `blx`, set a return address without the bit for Thumb code. The
  program crashed on the way back.
- 0374: a byte that is read again after it was stored became an `and` with a constant, which these processors do not
  have before ARMv6. The assembler stopped, also in the `system` unit.
- 0375: a `ShortInt` that becomes a `Word` used `sxtb16`. The processors of the M profile, ARMv7-M included, do not have
  it, nor does ARMv6 in Thumb code. The assembler stopped.
- 0376: on ARMv4T only `bx` changes between ARM and Thumb code, but routines returned by loading the program counter
  from the stack, and ARM code called through a pointer with `mov pc`. This also hit Thumb code on newer processors,
  since the units of this toolchain for `arm-linux` are ARM code for ARMv4T: a comparison routine that `TFPList.Sort`
  called crashed. ARM code for ARMv4T now has `bx lr` after the `ldm` at the end of a routine, one instruction more. The
  assembler routines of the RTL do the same. Code for ARMv4 and from ARMv5T on is as before. The peephole optimizer now
  knows that the flags are lost behind such a `bx`, as it did for the `mov pc`.
- 0377: the second name of an exported routine, and an interface that calls a method, are a jump to the routine. With
  `-Cg`, Thumb code has the place of the routine from the GOT there, not its absolute address.
- 0378: the RTL routine that 0372 uses missed an overflow when the first factor was shifted out before the last bit of
  the second: `65536 * 65536` gave 0. This is code for all processors, and the same routines for 8 and 16 bits had the
  fault. It is used where a processor has no fitting instruction, such as the 68000 and AVR.
- 0379: `arm-gba` and `arm-nds` were built for ARMv4, which has no `bx`, so their units could not return to Thumb code.
  Both consoles have an ARM7TDMI, an ARMv4T, which is now the default. `-Cp` still chooses another one.
- 0380: on Linux, a signal in Thumb code, such as a read through `nil`, ended the program with exit status 217 instead
  of an exception: the RTL looked at a name that nothing defines. Its handler now also leaves Thumb state, or an IT
  block, before it goes on. This corrects Thumb-2 code too.
- 0381: the product of two `LongWord` values that is used as an `Int64` was compared as if it had no sign, so
  `63 * 63 < -1` was true. It is in the part of the compiler for all processors that call a routine for this product.
  Of the processors that were tested, only those with Thumb code before Thumb-2 were wrong.
- 0382: `A := A and A` behind a copy into `A` lost the copy. The peephole optimizer took each instruction with two
  operands for one that does not read the first one.
- 0383: `not` of a `Boolean64` used an `orr` with three registers. The assembler stopped.
- 0384: a routine with parameters on the stack gets the size of its stack frame before its code is there, and the
  estimate was too small for records of 5 to 7 bytes, among others. The routine wrote over its return address. The
  estimate now counts what it left out, exception frames included, and if it is still too small, the compiler stops with
  an internal error. Other routines get the size that they use, which is smaller than before.
- 0385: `A := -A` of an `Int64` set `A` to 0 before it read it.
- 0386: the carry of a 64-bit addition or subtraction was lost. The assembler writes a move between two of the registers
  R0 to R7 as an addition of 0, which changes the flags, and the peephole optimizer or a large constant put one between
  both halves.
- 0387: a parameter in a stack frame that needs a register for its address was written to the wrong place, because the
  register allocator took the target of a load for a register that the instruction reads.
- 0388: with `$Q+`, `C + $FFFFFFFF` with a `LongWord` was calculated as `C - 1`, whose carry says something else. A sum
  that fits was reported as an overflow, and one that does not fit was not. This also hit Thumb-2 code for ARMv7, with
  more constants. ARM code was right.

The smoke row `arm-linux:thumb1` (`SMOKE_THUMB1`) builds ten programs for 0369 to 0376, 0378 and 0380 to 0388, a library
for 0377, and four older smoke programs that found some of these faults, for `ARMV4T`, `ARMV5TE`, `ARMV6Z` and `ARMV6M`,
and runs them under QEMU as such a processor, with `-O-`, `-O2` and `-O3`. It also runs the programs as ARM code for
`ARMV4T` and as Thumb-2 code for `ARMV7A` and `ARMV7R`. No row runs a program of 0379: linking for
these consoles needs devkitARM.

A run-time library for Linux that is itself Thumb code for these processors compiles, but programs do not link with it:
`rtl/arm/thumb.inc` has neither the access to thread variables nor the atomic operations that Linux needs. The units of
this toolchain are ARM code, which Thumb code can call.

## `Currency` from an inlined function

0389 and 0390 (issue #261) correct calculations with a `Currency` that an inlined function returns, at every level. They
are for targets where `Currency` is a 64-bit integer: all processors but i386, i8086 and x86_64, and x86_64 for 64-bit
Windows. Of these, AArch64 and 64-bit Windows were right.

- 0389: `Price * 16`, with `Price` an `inline` function that returns 12.3456, gave 1975296.0000 instead of 197.5296, or
  the compiler stopped with internal error 200709171. It also stopped at a quotient, such as `Price / 2`, and at a
  conversion to a floating-point number, such as `Abs(Price)` or an assignment to a `Double`. The compiler takes such a
  value as an `Int64`, and wrote that type into the call. An inlined call has the type of its function, which did not
  fit then, or its result was scaled a second time. The value is now converted.
- 0390: `-Price` stopped the compiler with an internal error if `Price` was a constant after inlining. The constant is
  now negated.

The `crossvalue` row covers both. 3.2.4 does not have the faults.

## `div`, `mod` and `Abs`

0391 to 0393 (issues #262 and #269) correct them.

- 0391, for all processors, a sign that got lost: a type such as `1..High(Int64)` has no negative numbers, so the
  compiler takes it for an unsigned one, although it is a part of a signed type. With an operand that can be negative
  and one of such a type, `div` and `mod` could calculate without a sign. `-20 div 7` was 2635249153387078799 on
  PowerPC64, and on i386 some of these divisions raised `EDivByZero`. On x86_64, only some expressions were wrong: with
  an `A` of 20 of such a type and a `B` of -7, `(A div B) = -2` was `False`. Both operands now get the whole signed
  type.
- 0391, for all processors, the mode switch `isomod`, which the modes `iso` and `extendedpascal` set: `mod` evaluated
  each operand two or three times. `Next mod 10` called `Next` twice, and gave a mixture of both results. The compiler
  builds this `mod` from comparisons and a further `mod`, each with a copy of the operands. An operand that is not a
  constant or a local variable is now stored first. `Low(Int64) mod 7` gave 8, because the left operand was negated; it
  is now the usual remainder, plus the divisor if that is negative. With a left operand of a type such as
  `Low(Int64)..-1`, which does not hold the result, `-21 mod 7` gave 7. In every mode, `Next mod 1` and `Next mod -1`
  did not call `Next`.
- 0392, for Thumb-2 code on ARMv7-R, ARMv7-M and ARMv7E-M, whose Thumb code has a divide instruction: `mod` evaluated
  each operand two or more times in every mode, unless the divisor is a power of 2. A division by 0 gave 0, which is
  what the instruction does; it now raises `EDivByZero`. With `$Q+`, the check read an overflow flag that the
  instruction does not set, so `div` and `mod` could report an overflow for a result that fits, and `Low(LongInt) div
  -1` was not reported. With `-Os`, `-7 mod 8` was 1. In other ARM code, `Next mod 2` with `-Os` called `Next` twice.
- 0393, for ARM and Thumb-2 code: `Abs` of a `LongInt` with `$Q+` could report an overflow for a number that is not
  negative, because its first instruction kept the overflow flag of an earlier comparison.

The smoke row `<target>:isomod` (`SMOKE_ISOMOD`) covers 0391. The row `arm-linux:thumb1` covers 0392 and 0393 with
`thumbdiv.pas`, and also builds its programs as Thumb-2 code for `ARMV7R`. 3.2.4 has the faults of 0391 and 0392 and
keeps them.

## The frame pointer and generics of other units

0394 (issue #263): on ARM, the frame pointer is `R7` in Thumb code before Thumb-2 and `R11` in other code for Linux. The
compiler chose it when it started with a routine. While it parses a specialized generic of another unit, the processor
is that of the generic's unit. The routine that used the generic set up `R7` and used `R11`. The generic had `R7` as its
frame pointer, and the compiler also put variables in `R7`. A program built with `-CpARMV7A -CIthumb` crashed when it
used `TBitConverter.From` of the `Types` unit, because the units of `arm-linux` are for an older processor. The compiler
now chooses again when it generates the code. The row `arm-linux:thumb1` covers it with `thumbgeneric.pas`. 3.2.4 has
the fault and keeps it.

## Divisions and shifts of large numbers

0395 (issues #265 and #270): on a 64-bit processor, the sum of two `LongInt` values has 64 bits. If the result of `(A +
B) div C` goes to a number of 32 bits or less, the compiler tried to calculate it in 32 bits, on all of them but
PowerPC64. That is right for a sum or a product alone, whose lower bits do not depend on the upper ones, but not for a
division. `(2000000000 + 2000000000) div 4` was -73741824, and `(100000 * 100000) mod 7` was 3 instead of 4. A function
as the XX happened in an inlined function with `Int64` parameters that got 32-bit numbers, and on AVR and Z80 in 8 bits
in one with `Word` parameters that got `Byte` numbers. Now both operands of the division must be numbers of the smaller
size themselves. On every processor, a shift to the left in an expression such as `(A shl N) and $ffff` was calculated
in 32 bits as well, so `(1 shl 40) and $ffff` was 256 on most of them. It now keeps its 64 bits unless its count is a
constant below 32.

0396 and 0397 (issue #267): SPARC and m68k have their own routine in assembler that shifts an `Int64` to the right and
keeps its sign. The compiler also uses it for a division by a power of 2. On SPARC it shifted the upper half before it
took the bits for the lower half from it, so `4294967296 div 2` was 0. On m68k it left its parameter on the stack, so a
call with such a shift as an argument could get wrong values for its other arguments.

The row `<target>:arith` (`SMOKE_ARITH`) covers all three. 3.2.4 carries the fixes as 0053 to 0055. There, only
divisions of unsigned numbers were wrong, and the division in expressions such as `(A + B div C) and 255`; the shift to
the left was right.

## Overflow checks

With `$Q+`, a calculation has to raise `EIntOverflow` when the exact result does not fit the type it is made in, and
only then. 0398 to 0405 (issues #75 and #266) correct what the builds' processors did differently:

- 0398, for all processors: `Inc` and `Dec` of an `Int64` or `QWord`, and of a `LongInt` or `LongWord` on a processor of
  32 bits or less, reported nothing. On i8086 and AVR, that was also so with smaller numbers, such as a `Word`. With a
  `QWord`, a step of a signed type that is not negative, such as `SizeOf(...)`, counts as a `QWord` too.
- 0399, for all processors: `Abs` checked the flag of a subtraction, which some processors do not set. Only the lowest
  number has no absolute value, and it is now the only one reported.
- 0400, wasm32: an unsigned `0 + 0` was reported (issue #75). Some `LongInt` products that fit were reported, those with
  a negative number among them, while most that do not fit were missed. `Low(LongInt) div -1` ended the module with a
  trap.
- 0401, SPARC64: 64-bit additions and subtractions checked the flags of the lower 32 bits, and products, also of
  `Currency`, nothing. A product now goes through the helper that WebAssembly uses.
- 0402, MIPS: an addition or subtraction of `Int64` numbers was reported when it fits only with the carry of the lower
  half.
- 0403, PowerPC: an addition or subtraction of `QWord` numbers missed an overflow that comes from the carry.
- 0404, PowerPC and PowerPC64: a division by a constant was reported when an earlier operation had set the overflow
  flag. On PowerPC64, also without checks, a `QWord` divided by a constant of the form 2^64 - 2^N, such as 2^64 - 2, was
  divided by a power of 2 instead.
- 0405: `Low(...) div -1` is reported on RISC-V and LoongArch, for a `LongInt` on ARM and m68k processors without a
  divide instruction, and for an `Int64` on 32-bit processors. `Low(...) mod -1` is 0 and no longer reported. The test
  for a divisor of 0 was left out for a number that is not 0 before it is cut off to a smaller type, such as `Word(B or
  $10000)`.

What `$Q+` still does not report, or reports differently:

- Some calculations are made in a wider type than that of the numbers, also for `Inc` and `Dec`: `LongInt + LongInt` on
  a 64-bit processor, and on a 32-bit one smaller types, a difference of two `LongWord` numbers, `Dec` of a `LongWord`
  and `Inc` of a `LongInt` by a `LongWord`. They fit there. That the result does not fit the variable is reported with
  `$R+`.
- `Inc` and `Dec` of a `QWord` with a step that can be negative, or of an `Int64` with a `QWord` step, are not checked.
  `$R+` reports only some of them. Nor is `Sqr` of an integer, a routine of the RTL, which is built without checks.
- A `QWord` and a signed number, or a constant such as 5000000000, are calculated as two `Int64` numbers. So `Q +
  5000000000` is reported when it passes 2^63, although it fits, but not when it passes 2^64: `High(QWord) + 5000000000`
  is 4999999999.
- Numbers of a type such as `1..High(Int64)`, whose range has no negative numbers, count as unsigned. A sum or a product
  of two of them, or an `Inc`, that fits a `QWord` is not always reported: 2 times `High(Int64)` is -2.
- On x86, `Low(...) div -1` and `Low(...) mod -1` can raise `EDivByZero`, because the processor reports both errors in
  the same way. On wasm32, a division by 0 ends the module, with and without checks.

The row `<target>:arith` covers the patches with numbers from the ends of `LongInt`, `LongWord`, `Int64`, `QWord` and
`Currency`, with overflow checks alone and with range checks too. It leaves out what QEMU cannot show: on MIPS a 32-bit
product that does not fit and on MIPS and m68k a 32-bit division by -1, whose traps end the program, and on SPARC a
32-bit division of negative numbers, whose quotient QEMU gets wrong. 3.2.4 has several of these faults and others, and
keeps them.

## Ranges without negative numbers

A signed type whose range starts at 0 or higher, such as `1..High(Int64)`, counts as unsigned in the compiler (issue
#269). 0391 corrects its divisions, and 0406 the rest:

- A comparison with an `Int64` that can be negative was made without the sign on most processors, so -7 was not less
  than 1. Such an operand now gets the whole signed type. So do the operands of a subtraction, whose result can be
  negative: with 1 and 7, `A - B < A` was false.
- That type was only a mark on the node of the operand, in 0391 as well. When an optimization put another node in its
  place, the mark was lost, and the comparison, `div` or `mod` was wrong again. Inlining did so at every level, common
  subexpressions and the shared address of a global variable from `-O2` on, and constant propagation and loop unrolling
  with `-O3` or `-O4`. The operand now has a conversion node of its own, which makes no code. A bit-packed number is
  loaded with its own type first, so its highest bit is no sign.
- `div` and `mod` of two such numbers gave a `QWord`. A negative `LongInt` that it was compared with became a `QWord`
  too, so 14 was not more than -7. The result is now an `Int64`.
- On 32-bit PowerPC, the negated number lost its sign when it became an `Int64`.

The row `<target>:arith` compares, subtracts and negates such numbers, and the row `<target>:isomod` divides them. 3.2.4
has the same faults and keeps them.

## Constants on PowerPC64

0407 (issue #271): a constant from -4294967295 to -2147516417 whose lower 16 bits are `$8000` or more was loaded without
its upper half of ones, so -3511627779 became 783339517. The function that loads the lower half reported that the upper
half was right when it was 0. The row `<target>:arith` loads such constants. 3.2.4 has the same fault and keeps it.

## ToArray of a collection without an enumerator

0408 (issue #268) is upstream's `0d1f9e2ccd`, which is newer than the base. `ToArray` of a collection in
`Generics.Collections` frees its enumerator in a `finally` block, also when `GetEnumerator` had raised an exception and
there was none. The program then crashed with an access violation, and the exception was lost. The enumerator of a
dictionary's keys or values is an object, so refused memory was enough. The smoke row `<target>:toarray`
(`SMOKE_TOARRAY`) raises an exception in `GetEnumerator` and refuses each allocation of `ToArray` for four collections.
3.2.4 has the fix as its patch 0056.

## Programs with the C library on ARM Linux

0409 (issue #283): on aarch64-linux and arm-linux, a program that links the C library ended with the system call
`exit_group`. The C library could not write its buffers, so what C code printed to a file or a pipe was lost. `atexit`
functions and the end functions of shared libraries did not run. In `cprt0.as`, `_haltproc` (on arm `_haltproc_eabi`)
now calls `exit`, as the one for profiling on arm-linux does.

A program now ends there as on x86_64: an `atexit` function can change the exit code, and with glibc 2.38 or newer
`Halt` waits while another thread reads from a C stream, such as in `getchar`.

The smoke row `<target>:cexit` (`SMOKE_CEXIT`) prints from an `atexit` function, for arm-linux under QEMU. 3.2.4 has the
fix as its patch 0057. SPARC Linux has the same fault and keeps it (issue #285).

## Backtraces on another stack

0410 (issue #287): a raise, `CaptureBacktrace` and `dump_stack` follow the frame pointers of their callers, and did so up
to `StackTop`. On a stack that the program made itself, such as a coroutine's, the frame of the first routine can point
to anything, for example to the first byte above that stack. A raise then crashed the program, or an access violation
replaced the exception.

On the thread's own stack, the walk goes to its end without asking, and no longer reads past the last word there. On
another one, it asks the system whether the next page can be read, before it reads a frame there:

| System | The question | Refused, for example by a seccomp filter |
|---|---|---|
| Linux, FreeBSD, NetBSD, DragonFly | the system call `rt_sigprocmask` or `sigprocmask` with an operation that does not exist and the page as the mask. `EFAULT`: it can't be read, also when it is there without read access. `EINVAL`: it can | any other answer ends the walk |
| macOS | the same through the C library's `sigprocmask` | the same |
| Windows | none: the limits of a fiber's stack are known | |
| Linux on MIPS, OpenBSD, Solaris, Haiku, BeOS, AIX, an RTL built with `FPC_USE_LIBC` for the others except macOS | none, the old limit stays | |

The question changes no signal mask and leaves `errno` as it was. A filter that ends the process for this call instead of
answering it ends it here too. Glibc makes the same call when a thread starts, and the RTL after a signal.

A thread that C code started in a program has a stack that the RTL did not know. On Linux and macOS, such a thread now
asks for its limits once, as in a library. In these cases, the walk also asks for each page on the thread's own stack:

- on FreeBSD, NetBSD and DragonFly, in a thread that C code started, also in each thread of a host that calls a library,
  since nobody tells the limits;
- on the lower half of the stack of a thread that the program started, since the RTL knows that stack's end only
  roughly, and in the threads that a library started itself;
- on PowerPC, everywhere: a routine's return address is in the frame of its caller, and `StackTop` can be above the end
  of the stack.

Where a filter refuses the question, backtraces end early in these cases. A C thread that calls `InitThread` itself
before anything else of the RTL is taken for one that the program started, with the length that it passes.

On SPARC64, `StackTop` was the value of the stack pointer, which is 2047 below the address that it stands for. It is now
that address, so a check for the last word does not cost callers.

On a processor that can't read a misaligned address, such as SPARC, a misaligned frame ends the walk on another stack. On
Windows, the walk read the word at the end of the stack on i386, and on x86_64 after a routine without unwind data.

Backtraces on a stack above `StackTop`, such as a coroutine's in a thread, were empty. They now have their callers.

The smoke row `<target>:stackwalk` (`SMOKE_STACKWALK`) walks from a signal handler with a stack of its own, whose first
frame points to that stack's end or its last word. The row `<host>:library` does the same on a coroutine, on Windows a
fiber, and on a thread's own stack. On x86_64 Windows, it also starts from a routine without unwind data at a stack's
end. No row runs on a BSD or on SPARC. 3.2.4 has the fix as its patch 0058, but asks for each page in a library, in
threads that C code started and on the lower half of the main thread's stack. Its `stackwalk` row does not cover the
last word of a thread's own stack, threads that C code started or its two changes for Windows.

## `div` and `mod` of `Currency`, and by 1 and -1

0412 (issue #272) is for targets where `Currency` is a 64-bit integer, scaled by 10000: all processors but i386, i8086
and x86_64, and x86_64 for 64-bit Windows. There, `7.5 div 2` was 0.0003 without `$Q+`, and `7.5 mod 2` counted as 15000
in a sum or a comparison. ARM and MIPS did not compile either, and WebAssembly stopped with an internal error. The base
of 3.3.1 had lost the scale: its type check asks for a mark that no `div` or `mod` ever got. Now both operands are
scaled and divided as `Int64` numbers. The results are those of 3.2.4, 3 and 1.5, also for a whole number on one side.

They differ from 3.2.4 only when the divisor is the constant 1 or -1. There, 3.2.4 returns the left operand, so
`7.5 div 1` is 7.5 and `7.5 mod 1` is 0. When a variable holds the 1, it gives 7 and 0.5. Now it is 7 and 0.5 for both,
so `C mod 1` gives the cents. Delphi has no result to match, since it documents both operators for integers only. On
i386 and x86_64, `div` and `mod` of a `Currency` are still an error.

Four other places handled the scale wrongly:

- `LongInt(C)` of a `Currency`, and a conversion to other types with less than 64 bits, took the lower bits of the
  scaled number before the division by 10000. AArch64 also divided twice, so 7.5 gave 0. The division now has 64 bits.
  3.2.4 has the fault too: `LongInt(C)` is wrong there from 214748.3648 on, and `Word(C)` is 0 for 7.5. Since 0457,
  the compiler refuses `LongInt(C)`.
- The same conversion of a number that the compiler knows, such as `Currency(7.5) div 2`, kept the scale.
- The product of two known numbers lost the scale of both, so `Currency(7) * 3` was 0. As the value of a typed constant,
  `const A: Currency = K * 2` with a constant `K` of `Currency(7.5)`, it did not compile. Neither did `Low(Currency)`.
- `Low(Currency)` and `High(Currency)` were not marked as scaled. As an operand of `div` or `mod`, they would be scaled
  twice, and `WriteLn(High(Currency))` printed -1.

0413 (issue #291): the compiler calculates `LongInt(A * B)` in 32 bits when the operands fit and the conversion has no
checks. It did so also when the calculation itself has `$Q+`, as in an `inline` function of a unit with checks. The
overflow check then reported results that fit, or AArch64 stopped with internal error 2014112304. RISC-V stopped with
2025102003, but only for a calculation in the same routine, `LongInt((A + B) {$Q-})` in code with `$Q+`. With `$R+` in
the `inline` function, an operand was checked against the range of a `LongInt`. A calculation with a check now keeps its
size. On m68k, the `Int64` product of two `LongInt` numbers with `$Q+` was still calculated in 32 bits, with the same
false report and a wrong upper half. It now has 64 bits.

0414 (issue #273) corrects divisions that the compiler replaces with something simpler:

- `A div -1` is a negation of `A`. That was made in the type of `A`, so on a 32-bit processor 4000000000 as a `LongWord`
  gave 294967296.
- With `$Q+`, `Low(Int64) div -1` was not reported if an optimization gave the compiler both numbers. An `inline`
  function that divides its parameter by the constant -1, or negates it, did not compile with `Low(Int64)`. Now the
  program raises the error when it gets there. In source code, `Low(Int64) div -1` of two constants is still not
  reported. Without 0413, `LongInt(A div B)` of `Low(LongInt)` and -1 would be reported too.
- `A mod 1` is 0. With an `A` of a type without 0, such as `1..127`, it did not compile.
- The quotient of an `A` of `-5000000000..-1` had this range as its type. So the compiler took `A div -2 > 0` for false.
  Divisions by 1 and by powers of two also passed on the range of `A`: with `1..High(QWord)`, `A div 2 > 0` was true for
  1. Now each quotient and remainder has the whole type, here `Int64` and `QWord`.

0414 also corrects the test of 0279, which still expected `Low(Int64) mod -1` to be an overflow (see 0405).

0415 (issue #296): `Next mod 1` is 0, but `Next` has to be called. So 0391 replaces it with a block that calls `Next`
and gives the constant. A division by a variable that is known to be 0 is such a block since 0200. The code generators
of the operators expect no constant operand. `-(Next mod 1)` of a function that returns an `Int64` stopped the compiler
with an internal error on i386, ARM, MIPS and PowerPC64, and `(Next mod 1) + 1` with `$Q+` on AArch64. Now the block
loads the number into a register. The same happened when an `inline` function gave the 1, and there the block also
missed a step of the compiler, its first pass. So `(A div Zero) + 1` with an `inline` function `Zero` stopped every
processor's compiler with internal error 200305264. Such a block now gets its first pass, and the program raises
`EDivByZero`.

0416 (issue #298) corrects products of a `Currency` and a whole number converted to `Currency`, where `Currency` is a
64-bit integer. The product of two scaled numbers has the scale twice, so the compiler takes it off the number that it
only just converted. It did not look whether the other number has the scale, so `Currency(N) * 3` was 0.0021 for 7. It
did not mark the product as scaled either, so in `Currency(N) * C + 1` or `N * Currency(1) * C` it was scaled again.
With `$Q+` and optimization, `Currency(N) * N` was 10^8 times too large: the compiler kept the number that it had not
scaled yet in a temporary variable, and a `Currency` variable counts as scaled.

0417 leaves a calculation of `Currency` constants to run time when a number does not fit into the 64-bit integer. 0412
and 0414 made the compiler stop there, also without `$Q+`. A constant that was only converted to `Currency` lost its
overflow, as in b25. Now such an expression does what it does with variables: it wraps, or `$Q+` reports it. 0434
below refuses it again when it is written with constants.

0418 (issue #299): with `$Q+`, `C * 1`, `C * 0`, `C + 0` and `C - 0` of a `Currency` stopped the compiler on AArch64
with internal error 2014112304. The code generator makes a move of such an operation, which cannot overflow, and the
check then found no flags to test. Now there is no check after a move. An `Int64` was not affected, since the compiler
removes these operations of whole numbers before. With 0416, `Currency(0) * N` became such an operation. 3.2.4 has the
fault too, and the same fix (0060).

The row `<target>:arith` covers the seven patches, and the row `<target>:isomod` a `Currency` with the mode switch
`isomod`. The row `<target>:quotuse` converts, adds, multiplies, compares and divides quotients and remainders, each
with constants, with numbers that an `inline` function knows and with unknown ones. `scripts/quotient-uses.py` writes
its source, and a much larger set of programs to run before a tag. `scripts/constant-forms.py` compares expressions
with constants to the same ones with variables. See
[DESIGN.md](../../../DESIGN.md#calculations-to-check-before-a-tag).

3.2.4 has the fault of `LongInt(C)`. Of 0413's, it has the fault for a calculation in the same routine: a false overflow
report, or internal error 2014112304 on AArch64. Of 0414's, it has those with the sign of a `LongWord`, a type without 0
and the range of a quotient, and it misses the overflow of an inlined `A div -1`. It does not have the fault of 0416,
but on ARM, `N * Currency(1) * C` is 0. It keeps them.

## A number of 32 bits in a register of 64 bits

A 64-bit processor keeps a `LongInt` in a 64-bit register, with its sign in the upper half, and a `LongWord` with zeros
there. A comparison, an `Int64` and an index use the whole register. Three operations left something else:

- 0419 (issue #292): on RISC-V 64 and LoongArch64, `Low(LongInt) div -1` left 2147483648, because `div` and `div.d`
  divide 64 bits. Now `divw` and `div.w` do it. No other quotient of two `LongInt` numbers needs more than 32 bits.
  With `$Q+`, the division still has 64 bits.
- 0420 (issue #293): on PowerPC64 and SPARC64, a negative `LongInt` shifted right by a variable count of 0 had an empty
  upper half, since `srw` and `srl` clear it. `-5 shr 0` became 4294967291. Now the sign is put back after the shift. A
  constant count makes no additional instruction. 3.2.4 has the fault too, and the same fix (0061).
- 0421 (issue #305): on LoongArch64, a `LongWord` from 2147483648 on shifted right by 0 had ones in the upper half,
  since `srl.w` extends bit 31. Comparisons of it were wrong. Now the upper half is cleared after a `LongWord` is
  shifted right by a variable count. A constant count makes no additional instruction.

The row `<target>:arith` covers all three. A comparison of 2,059 generated functions, with most operations for each
integer type, found no other such number on RISC-V 64 and LoongArch64. SPARC64 has one left, `Low(LongInt) div -1`
(issue #294).

## The overflow bit of an earlier calculation on PowerPC64

With `$Q+`, PowerPC64 checks the overflow bit after an operation that sets it. The bit stays until the next such
operation. `fneg`, which negates a `Double`, does not set it, but had the check as well (issue #306). `-D` and the
negation of a `Currency` quotient raised `EIntOverflow` after an overflow that the program had caught. 0426 removes that
check. Of 102 operations run after a caught overflow, five had the fault. 3.2.4 has it too, and the same fix (0063).

## A library's start and end on RISC-V and LoongArch Linux

0422 (issue #288): on RISC-V, a library that a C program or a Pascal program loaded was never initialized with glibc.
Its routines ran, but its units' variables were empty, and `Assign` for a text file crashed.

The linker got `-init` and `-fini`, which make the entries `DT_INIT` and `DT_FINI`. On these two processors, C libraries
treat them differently from entries in `.init_array` and `.fini_array`, which all of them call once:

| | `DT_INIT` | `DT_FINI` as the library is unloaded | `DT_FINI` as the process ends |
|---|---|---|---|
| glibc 2.35 and 2.36 (source) | no | yes | no |
| glibc 2.39 (tested) | no | yes | yes |
| musl 1.2.5 (tested) | yes | yes | yes |

LoongArch's library start already had an entry in `.init_array`, so with musl it ran twice. Now both processors have one
entry in `.init_array` and one in `.fini_array`, and the linker gets neither option. With both C libraries, under QEMU,
the initialization and the finalization each run once, as the library is unloaded and as the process ends.

Other processors keep `-init` and `-fini`, since glibc calls both there. The start of a 32-bit RISC-V library is the
same file, but no test ran it. The rows `riscv64-linux:libinit` and `loongarch64-linux:libinit` cover the fix.

## Two constants subtracted with fast math

0423 (issue #302): with fast math, which `-O4` switches on, `X - Y - 1.5` gave a wrong number when an `inline` function
made `X` and `Y` known: 6.5 instead of -1.5 for 2.5 and 2.5. When it knows `Y`, the compiler turns this into
`(-Y - 1.5) + X`. It swapped the operands first and made the subtraction an addition afterwards. For a known `X`, the
swap already gave the finished number, and the change then hit that. Now it comes before the swap.
As a parameter, such a difference could also crash the compiler. 3.2.4 does not have the fault. The row `<target>:arith`
covers it.

## Numbers converted to `Currency`, and products of them

0424 (issue #303): the conversion of a `Single` to `Currency` multiplies by 10000. It did so as a `Single`, which holds
24 bits, so 79997.5 became 79997.4976. A constant such as 79997.5 is a `Single` too, so on x86 Linux and macOS
`C + 79997.5` was wrong for a `Currency` `C`. Now the multiplication has the processor's largest floating-point type.
A `Double` is multiplied as before, which is the same as in 3.2.4.
3.2.4 has the fault too, and the same fix (0062).

0425 (issue #304) is for i386, i8086 and x86_64, except 64-bit Windows, where the x87 calculates with `Currency` numbers
times 10000. The product of two of them has this factor twice. 3.3.1 took it from one operand before the multiplication,
and the x87 rounded that quotient. A product exactly between two amounts could then go the wrong way: `1.3 * C` gave
-2.8217 for -2.1705, not -2.8216. Now the product is divided, as in 3.2.4. A whole number that the product is multiplied
by comes before the division, so `A * B * 25` is rounded once. A quotient of two `Currency` numbers gets the factor back
before it is multiplied further, so `0.0005 / 2 * 3` is 0.0008, not 0.0007.

With 3.2.4, amounts that lie exactly in the middle are not rounded alike on all processors: the x87 takes the even
digit, and a product was cut off where `Currency` is an `Int64`. There, the quotient `A / B` also became an amount
before the calculation went on. 0457 changed both: all processors take the even digit.

The row `<target>:arith` covers both patches.

## A `Currency` from a division by a 0 in the source

0427 (part of issue #308): where `Currency` is an `Int64`, `C := 2 / 0` silently stored `Low(Currency)`. The compiler
calculates `2 / 0` as a `Double`, which is infinity, and turned that constant into an integer. The patches 0412 to 0417
made it know both numbers of more divisions, such as `(0 * C1) / C2` with constants, so these ended in the same way. Now
such a division stays in the program. It does what it does with variables: it raises `EZeroDivide` or `EInvalidOp` where
the processor reports these errors, and gives the processor's number for infinity or NaN elsewhere.

A `Currency` typed constant or initialized variable with such a value is a compile error on all processors. On i386,
i8086 and x86_64, except 64-bit Windows, an assignment is not changed: the compiler refuses infinity, and stores
`Low(Currency)` for `0 / 0`. 0434 below makes that an error too. The row `<target>:arith` covers the division.

## The overflow check of an operation that is left out

0436 (issue #316): on nearly every processor, the code generator leaves out an addition of 0 and a multiplication by 0
or 1. With `$Q+`, it still made the overflow check, which then read the flags of an earlier instruction. A negation
compares its result with the lowest number, so after it the check reported an overflow for every result from 0 up:
`(-C) + 0`, `1 * (-C)` and `(-C) * 0` of a `Currency` raised `EIntOverflow` on 64-bit Windows, and the sums also on
SPARC64. With 0412, `(-N) * Currency(0)` with a whole number `N` became such an operation. Now none of these operations
has a check, since they cannot overflow. The negation keeps its own.

Whole numbers were not affected, since the compiler removes these operations before. AArch64 has had no such check since
0418. Where the check looks at the numbers and not at flags, it was right.

Of 4,752 calculations with a written 0 or 1 on 64-bit Windows, 150 raised this exception, and on SPARC64 60. 3.2.4 has
the fault on 64-bit Windows, and the same fix (0066). The row `<target>:arith` covers it.

## A handle whose state cannot be read

0437 (issue #323): `Do_IsDevice` asks the system what a handle is and did not look at whether the system answered. For a
handle that is not valid, the type of the file was what an earlier call had left on the stack. If that looked like a
terminal, a pipe or a socket, `dump_stack` stopped after its first lines, as it does for a device. Now such a handle is
not a device. The same code was there for Linux, the BSDs and macOS, Solaris, AIX, Haiku, BeOS, the Game Boy Advance and
the Nintendo DS.

The smoke rows `<target>:stackwalk` and `<host>:library` count the lines for such a handle. They failed at random,
depending on the address of the stack. Now they put the type of a device there first and repeat the call at 16 pages of
the stack, so without the fix they fail on every run. 3.2.4 asks in another way and checks the answer.

## `-X - 1` with overflow checks

0428 (issue #300): the compiler replaces `-X - 1` with `not X`, which is the same number. For the lowest number of the
type, `-X` overflows and `not X` does not, so with `{$Q+}` nothing reported the overflow. Now a negation with the check
is not replaced. 3.2.4 reports it. The row `<target>:arith` covers it.

## `Sqr` and `Abs` of a number calculated from a variable

0429 (issue #301): `Sqr(A mod 1)` stopped the compiler with an access violation. `A mod 1` is always 0, so the compiler
calculates the square itself. It marks such a number as calculated from a variable and then needs the type of the
result, which the call did not have yet. The number now has the type of the parameter, which is the same. 3.2.4 does not
have the fault. The row `<target>:arith` covers it.

## A known quotient converted to `LongInt`

0430 (issue #294): `Low(LongInt) div -1` is 2147483648, an `Int64`, and as a `LongInt` it is -2147483648. When the
compiler knew both numbers only after an optimization or from an `inline` function, it loaded 2147483648 into the
64-bit register of the `LongInt`. SPARC64 then calculated with that number. Now a constant is cut when it is converted
to a smaller type in its register.

`LongInt(A div B)` with unknown numbers was 2147483647 on SPARC64, since its instruction `sdiv` gives the highest number
for a quotient that does not fit. Without overflow checks, `sdivx` now divides there, and the result keeps its lower 32
bits, as on the other 64-bit processors except x86_64, which raises an exception.

The row `<target>:crossvalue` covers both. 3.2.4 has neither fault.

## Calculations with numbers of a range

0431 (issue #297): a type such as `-3000000000..100` needs 64 bits. A sum of such numbers had this range as its type,
although it can lie outside. The compiler then knew the answer to a comparison: for 100, `A * 2 > 150` was always
false. This concerned `+`, `-`, `*`, `and`, `or`, `xor`, `shl`, `shr`, `not`, the negation, `Abs` and the arithmetic
shifts, at every optimization level. With `{$Q+}{$R+}`, such a result in an `inline` function could be refused as out
of range. Now the result has the whole type, `Int64` or `QWord`, as a quotient has since 0414.

With smaller ranges, only `not` was wrong. The compiler converts the operands of the other operators to an integer type
first. In a range without negative numbers, such as `0..100`, `not A < 0` was always false. `not` of a known number had
the wrong sign. For such ranges, the warning "Comparison might be always false" can go, also where it was right.

The row `<target>:arith` covers it, and `scripts/range-operators.py` calculates with many numbers before a tag. 3.2.4
has the fault and is not changed.

0432 (issue #312): a number of a range without negative numbers, such as `0..5000000000`, counts as one without a
sign. With `{$Q+}`, x86_64, AArch64 and LoongArch64 therefore checked a sum or product of two of them for an overflow
of 64 bits without a sign. The result is an `Int64`, so `4000000000 * 4000000000` came out negative without an error.
RISC-V 64 stopped with internal error 2025102002. Now both operands become `Int64` numbers first, as in a subtraction.
3.2.4 misses the overflow too and is not changed.

## Constants above `High(Int64)`

0433 (issue #307): the compiler calculates with constants exactly, up to 2^64 - 1. With `{$Q+}`, `-Low(Int64)` became
`Low(Int64)` and `High(Int64) + 1` a negative number when they were stored in an `Int64`, without an error. With
variables, both raise `EIntOverflow`. Now the compiler refuses them with "Overflow in arithmetic operation". An operand
whose number does not matter, as in `0 * -N` and `-N mod 1`, keeps its overflow check.

What stays:

- **Explicit conversions:** `Int64(QWord($8000000000000000) + 1)` and `Int64($FFFFFFFFFFFFFFFF)` keep their bits, also
  as the value of a constant or a typed constant.
- **Steps in between:** `-Low(Int64) - 1` is `High(Int64)`, since the calculation is exact and its result fits.
- **Without `{$Q+}`:** nothing changes.
- **Inlined calls:** `-N` with a known `Low(Int64)` raises `EIntOverflow` when the program runs. A sum or product is
  refused, as before.

`1 * Low(Int64)` was refused although its result fits, with and without `{$Q+}`. It compiles now.

The row `<target>:arith` covers what compiles. `tests/test/tconstovf1.pp` to `tconstovf3.pp` have to be refused.
3.2.4 is not changed.

## `Currency` constants that do not fit, and the digits of known amounts

0434 (the rest of issue #308) has three parts.

**Constants:** a `Currency` constant that is too large, such as 922337203685478, became `Low(Currency)` without a
message or stopped the compiler with an internal error. Infinity and NaN could become `Low(Currency)` too. Now they
are all a compile error: "Range check error while evaluating constants". Only a division by a 0 in the source is left
to run time where `Currency` is an `Int64`, as 0427 does it. The compiler marks such a constant, since an infinity
does not tell where it comes from: `C := Infinity` raised `EZeroDivide` on 64-bit Windows with 0427.

**Calculations where `Currency` is a 64-bit integer:** `C := A + A` with `const A = Currency(900000000000000)`, `A * 3`,
`-Low(Currency)`, and whole numbers such as `C := 1000000000000000` compiled and stored another amount, without a
message unless the program had `{$Q+}`. 0417 had added the sums: it was for numbers that only inlining finds, but it
also took constants in the source. Now such a constant is refused on every processor, with and without `{$Q+}`. What
inlining or constant propagation finds is still left to run time, since that code may never run. Each step is a
`Currency`, so each has to fit: `-(-Low(Currency))` is refused although `Low(Currency)` fits. `C > High(Int64)` is
refused too. The number became a `Currency` before the comparison and was another one, so `5 > High(Int64)` was true.
A source number such as 922337203685477.5809 is a `Double` there, which cannot tell it from `High(Currency)`, and
compiles. For this, the compiler calculates a product of two `Currency` constants at once. So such a product can be
the value of a typed constant there, too.

**The lowest amount in the source:** -922337203685477.5808 was one step too high, -922337203685477.5807, with a compiler
that runs on ARM64. The compiler reads it as the minus of 922337203685477.5808, which is no `Currency`, and converted
that `Double` to an integer. ARM64 makes `High(Int64)` of it, and x86 `Low(Int64)`, whose minus is right. Now the
compiler stores `Low(Int64)` itself. -922337203685477.5807 was right and stays, since its digits are read as a
`Currency`.

**Digits:** on i386, i8086 and x86_64, except 64-bit Windows, a calculation with `Currency` numbers has more digits than
a `Currency`. The compiler rounded each intermediate result that it knew to four decimals. So `A / B * N` in an `inline`
function could differ from the same calculation with variables, 0.2850 instead of 0.2842. A divisor such as `Low(Int64)`
was refused, because it does not fit into a `Currency`. Now a known number keeps its digits until it is stored. At
`-O4`, the optimizer puts the two constants of `(C + A) + B` together. Their sum may be too large for a `Currency`,
which was an error too, although the whole calculation can fit. It keeps its digits like what inlining finds.

The row `<target>:arith`, `tests/test/tconstcurr4.pp` and `tconstcurr9.pp` cover the digits, and `tconstcurr10.pp` the
lowest amount. `tconstcurr1.pp` to `tconstcurr3.pp` and `tconstcurr5.pp` to `tconstcurr8.pp` have to be refused. 3.2.4 is
not changed.

## Exceptions without memory

0435 (issue #309): a raise allocates a record of its exception and the backtrace. Without memory for the record, the
heap manager's error raised a second exception inside the raise, which ended the program with exit code 217 and no
message. So a program that ran out of memory reported it or ended that way, depending on how full its heap was. On
Windows, the exception could be lost too.

Each thread now has four records set aside, one on 16-bit, `embedded` and `freertos` targets. While a raise asks for
memory, the heap manager returns nil. The raise then takes one of these records and has no backtrace. Without memory
for the backtrace alone, that one ends early. The exception keeps its class.

What remains:

- **More at once:** when a thread has as many exceptions without memory in flight as records, the next one ends the
  program with exit code 217.
- **Other memory managers:** one that raises an exception of its own, where the RTL's returns nil, puts that exception
  in the first one's place. The first one is then not freed. The heap managers of `embedded` and `freertos` are such.
- **The cost:** on x86_64, a raise and its handler take about 5 % more instructions.

The record is linked last. Before, an exception inside a raise left an unfinished one on the stack of exceptions.

The smoke row `<target>:raisenomem` (`SMOKE_RAISENOMEM`) refuses each request of a raise, once and from then on, with a
memory manager that returns nil and with one that raises. On Linux, the system refuses memory too, except under QEMU.
3.2.4 has the fix as its patch 0065.

## The minus of a 64-bit number that the compiler knows

0438 (issue #319): `-(N div 4)` of an `Int64` stopped the compiler on i386 with internal error 200204021 when constant
propagation found the value of `N`. That is part of `-O3`. The quotient becomes a number only after the minus had its
chance to be calculated, and i386 has no instructions that negate a number on the way to a register. Now the number is
loaded first. 3.2.4 has the fault and gets the same fix (0068). The row `<target>:arith` covers it.

## The negation of a floating-point number on 32-bit PowerPC

0439 (issue #320): with `{$Q+}`, `-D` of a `Double` raised `EIntOverflow` after an integer division by 0 that the
program had caught. The negation does not set the processor's overflow bit, and the check after it read what the
division had left there. This is 0426's fault, which was corrected for PowerPC64 only. 3.2.4 has it and gets the same
fix (0069). The row `<target>:arith` covers it.

## `Abs` of a `Currency`

0440 (issue #318) is for targets where `Currency` is a 64-bit integer, scaled by 10000: all processors but i386, i8086
and x86_64, and x86_64 for 64-bit Windows. There, the compiler calculates `Abs` of a `Currency` as a `Double`, which
has 53 bits. From 900719925474.0993 on, the last digits of an amount could be lost. So `C := Abs(A)` could be another
amount, and `Abs(A) = A` could be false for an `A` above 0. Next to the lowest and the highest amount, the result
could overflow.

The result of `Abs` stays a floating-point number. Where such a calculation becomes a `Currency` again, it is now
calculated as one from the start:

- It is stored in a `Currency`, or compared with a `Currency` or with a whole number that fits into one.
- It is rounded with `Trunc` or `Round`.
- `Abs(A)` or `-Abs(A)` is written with a number of decimals, by `Write`, `WriteStr` or `Str`.

`Abs` of the lowest amount, which has no positive number, is that amount again without `{$Q+}`. With `{$Q+}` it raises
`EIntOverflow`. Both are so with a `Currency` variable too. As a constant in the source, `C := Abs(Low(Currency))` is
refused, as 0434 refuses every constant that does not fit.

What stays a calculation with floating-point numbers:

- Its result goes into a floating-point variable, or is written without a number of decimals.
- It has a floating-point number with a fraction in it, such as `Abs(A) * 1.5`.
- It is compared with an `Int64` or `QWord` variable, or with a whole number above 922,337,203,685,477. This is a known
  limit: for an `A` of -922337203685476.9999, `Abs(A) = N` is true with an `N` of 922337203685477. With the calculation
  as a `Currency`, the conversion of a larger `N` would overflow.
- It is an untyped constant such as `const X = Abs(Currency(-1))`. Its type is a floating-point one, but it keeps the
  exact amount beside the number (0450).
- The lowest amount is a number in the source, in a larger calculation: `Abs(Low(Currency)) / 2` is the positive number,
  and `Abs(Low(Currency)) + N` with an `N` of 0 is `High(Currency)`, or raises `EInvalidOp` on 64-bit Windows.

3.2.4 has the fault too. It keeps its results, since the fix changes what programs compute.
The row `<target>:arith` covers the new results. `scripts/constant-forms.py` compares `Abs` of `Currency` numbers in all
operations.

## A `Currency` divided by a `Single`

0441 (issue #325) is for the same targets as 0440. A `Currency` divided by a `Single`, or a `Single` by a `Currency`,
was calculated with the 24 bits of a `Single`. A constant such as `1.5` or `2.0` is a `Single` too: 123456.78 / 1.5
was 82304.5234. The compiler uses the largest floating-point type for a division with a `Currency`, but it only looked
for one that is a floating-point number itself. Now it does so for every `Currency`. The quotient has that type too.
3.2.4 has the fault. It keeps its results, since the fix changes what programs compute.

The row `<target>:arith` covers it. `scripts/currency-constants.py` compares calculations with `Currency` constants to
exact ones. See [DESIGN.md](../../../DESIGN.md#calculations-to-check-before-a-tag).

## The type of a calculation with a 64-bit constant

0442 (issue #321): the compiler gave a calculated constant the smallest type for its value, also when one of its
constants was an `Int64` or a `QWord`. For `const K = Int64(10000)`, `K + 1` was 16 bits wide and `(K + 1) * L` with a
`LongInt` `L` was calculated in 32 bits on a 32-bit processor. `UInt64(1) shl 52` was an `Int64` when it met a `QWord`.

The Free Pascal Reference guide, "Ordinal types", takes the type of a result from the types of the operands: with an
operand that is larger than the native size, it is the smallest type that holds both operand types. The smallest type by
value is for a number that is written. Now a constant calculation with an `Int64` or `QWord` operand has the type that
the same calculation has with variables. The type of `1 + 2` is what it was. A range of `Int64` numbers, such as
`1..High(Int64)`, counts as an `Int64` where it does with variables. `scripts/constant-types.py` compares the types.

Three groups of programs can have another result without a message:

- **`SizeOf` and `Length` of a constant on 64-bit processors** are `Int64`, so `SizeOf(T) + 1` is one too. In an
  `array of const` it is a `vtInt64`, not a `vtInteger`, and an overloaded routine for `Int64` is called.
  `Integer(SizeOf(T) + 1)` gives the type that it had.
- **Numbers that need 64 bits**, such as `5000000000 - 4999999999`: the result was 8 bits wide and is an `Int64`. Here
  too, `Integer(...)` gives an `Integer`, if the result fits.
- **A `QWord` with a calculated `Int64` constant**, `Q + (SizeOf(T) - 1)` or `Q * (K - 1)`, is an `Int64` and was a
  `QWord`. `Q + SizeOf(T)` and `Q + K` always were. From 2^63 on, a later `div`, `mod` or comparison has another result,
  and with `{$R+}` storing it in a `QWord` raises `ERangeError`. `Q + QWord(SizeOf(T) - 1)` stays a `QWord`.

`TTimeSpan` of the RTL was wrong by this fault on 32-bit processors: an hour and a half was 61.3669 minutes. The row
`<target>:arith` covers the types, `tests/test/packages/rtl-objpas/ttimespan1.pp` the time span. 3.2.4 has the fault and
keeps its results, since the fix changes what programs compute.

## A `QWord` constant and a negative one

0443 (issue #329): `QWord(3) + LongInt(-1)` was refused with "Overflow in arithmetic operation", although it is 2. The
conversion of -1 to `QWord` gives 2^64 - 1, and the compiler then added the two as numbers without a sign. Without
`$Q+` and `$R+`, a sum, a difference or a product now has the value and the type that variables give, if the result fits
that type. `(-Low(Int64)) + Low(Int64)` is the `Int64` 0. With `$Q+`, variables raise `EIntOverflow`, and with `$R+`
`ERangeError`, so the constants stay refused.

Some calculations that compiled before get another type, the one of variables. Without `$Q+` and `$R+`, a `QWord` from
2^63 on and a negative number of a smaller type give a difference that is a `QWord`, and `QWord(0) * LongInt(-1)` is one
too. They were an `Int64`, so `QWord($8000000000000000) - LongInt(-1)` was -9223372036854775807 and is
9223372036854775809. `QWord($8000000000000000) * Int64(-1)` was a `QWord` and is the lowest `Int64`. With `$Q+` alone,
the type changes only where variables raise no exception, as in `High(QWord) - LongInt(-1)`. With `$R+`, nothing changes.

`div`, `mod` and comparisons of two constants still use the exact numbers, and variables do not:

- `div` and `mod` of a `QWord` and a number with a sign are calculated as `Int64` with variables, and so are comparisons
  with an `Int64`. From 2^63 on, a `QWord` is then a negative number.
- Comparisons of a `QWord` with a smaller type are calculated as `QWord` with variables. So `QWord(3) > LongInt(-1)` is
  true with constants and false with variables.

3.2.4 and 3.3.1-b25 and b26 do the same, but with 3.2.4 such a `QWord` constant `div -1` is a wrong number (issue #240).
3.2.4 also refuses `QWord(3) + LongInt(-1)`, and keeps doing so.

The row `<target>:arith` and `tests/test/tconstqword1.pp` to `tconstqword4.pp` cover it.

## Constants with the digits of the target

0444 (issue #334): for 64-bit Windows, a compiler that runs on x86_64 Linux calculated constants in 80 bits and rounded
each result to a `Double`. A sum, a product, a quotient or a square root could then be the `Double` beside the one that
variables give. A compiler that runs on Windows gave the right one. Of chosen numbers, all 160 differed; of random
ones, about 1 in 4,000. Of 1,200 quotients of `Currency` constants, 186 had other last digits. Now each step is a
`Double` where the target has no larger type.

A compiler that itself runs on i386 or m68k calculates with `Double` variables in 80 bits too, so there the unit
`softfpu` calculates each step. Of 48,000 random calculations for ARM, 9 from a compiler on i386 differed from those of
a compiler on x86_64 Linux, and now none does. We release no compiler for these hosts.

`Currency(922337203685477.5807) / 2` is 461168601842738.7904 and was .8125. The new value can be further from the exact
one: `Currency(700000000000000.0007) / 3` is 233333333333333.3504 and was .3438, and exactly it is .3336.

On i386, it was the other way round on every system. A known `Double` that became a `Currency` was multiplied by 10000
as a `Double`, and a variable is in 80 bits. `C := D` with `const D = Double(67540214030792.87)` gave .8704, and with a
variable .8672. Now both give .8672.

What still differs from variables:

- **i386 and m68k, steps in a register.** Constants are rounded to the type of each step. Variables keep 80 bits in a
  register until they are stored. So on i386, `1e308 * 10 / 10` is 1e308 with `Double` variables and too large with
  constants.
- **`Sqrt` on 32-bit PowerPC.** Without an instruction for it, the run-time library approximates it, and the last bit of
  the result can be wrong. The root of a constant is the nearest `Double`.
- **Fast math, which `-O4` turns on.** `A / 3` can then be calculated as `A` times 1/3. Constants are divided.
- **`Sin`, `Cos`, `Exp`, `Ln` and `ArcTan` of a constant.** The compiler calculates them with the functions of the
  system that it runs on, so the last digit can depend on that system. From x86_64 Linux, 12 to 77 of 300 results
  differed for 64-bit Windows, ARM64 Linux and WebAssembly. None did with a compiler on 64-bit Windows for Windows, or
  on macOS ARM64 for macOS. Call the function with a variable to get the value of the target.

3.2.4 has both faults. It keeps its results, since the fix changes what programs compute.

`tests/test/tconstreal1.pp` covers it, and the row `<target>:arith` the part without i386. For 64-bit Windows, only a
compiler that runs on x86_64 Linux shows the fault.

## The nearest number for `Val` and for numbers in the source

0445 (issue #338): `Val` and numbers in the source could be the floating-point number beside the nearest one.
`5.319372648326541e+255` became the `Double` `7506AC5B262CA1FE` instead of `7506AC5B262CA1FF`. Now `Val`, `Read` and a
number in the source give the nearest `Single`, `Double` or `Extended`, and exactly in the middle the one with an even
last bit.

There were two causes:

- **The product was not exact.** `Val` multiplies the first digits by a power of ten that is rounded itself. Close to
  the middle between two numbers, the error decided. Now `Val` knows by how much the product can be wrong, and if the
  middle lies within that, it compares all digits with it in large integers.
- **The result was rounded twice,** first to an `Extended` or a `Double`, and then to the type of the variable. `Val`
  and `Read` now get the size of the variable. The compiler keeps with a number of the source on which side of its
  largest type the written number lies.

What a number in the source does:

- **Stored in a `Single` or a `Double`,** it is rounded once. So is one with a sign, an untyped constant, also of
  another unit, a default parameter, a constant of a generic type and a cast such as `Double(0.1)`. `Single(Double(X))`
  rounds twice, as with variables.
- **In a calculation or a comparison,** it keeps its value: an `Extended` on x86_64 without Windows and on i386, and a
  `Double` elsewhere. So `D = 0.1` is still false there after `D := 0.1`. `D < X` and `D > X` change if the second
  rounding went the wrong way. After `D := 1.0000000000000003330669065604`, `D` was above that number, and is below it
  now.
- **Its type does not change,** with one exception. Where the largest type is a `Double`,
  `1.0000000000000001110223032897` was wrongly read as 1.0 and counted as a `Single`. It is a `Double` now, so another
  overloaded routine can be called.

The version of the `.ppu` format goes up, so the compiler refuses units of an earlier build.

One limit stays. `StrToFloat` gives an `Extended` on x86_64 Linux and i386, so `D := StrToFloat(S)` rounds twice.
`Val(S, D, Code)` and `TryStrToFloat(S, D)` round once.

An ordinary number takes `Val` 9 to 11 ns longer on x86_64 and 7 to 10 ns on i386, of 100 to 300 ns. 3.2.4 has the fault
and keeps its results, since the fix changes what programs read and compute.

`tests/test/tconstreal2.pp` covers the places of a number in the source. `scripts/number-literals.py` compares numbers
of many kinds with exact arithmetic, see [DESIGN.md](../../../DESIGN.md). The figures here are from the ten kinds it had
when 0445 was written. With 3,000 numbers of each kind, 13,696 results were wrong for x86_64 Linux and 14,845 for ARM64
Linux, and with 0445 none was. With 1,000 to 2,000 of each kind, none was wrong on eleven more targets, and with 200 or
300 none for compilers that themselves run on ARM64, 32-bit ARM and 64-bit Windows, where the largest type is a
`Double`.

0449 (issue #350): with 0445, `Val`, `Read` and a number in the source gave 0 for an `Extended` from about 2.6E4913 on.
`Val` kept the exponents in variables of the type `Integer`, which has 16 bits in the system unit, and the sum of two
was more than 32767. The exponents that 0445 added to `val_real` and its helpers have 32 bits now. Older ones still have
16: `D.e`, `e10`, the parameter of `pack_float` and the variables of the two routines for a power of ten. They stay
between -32767 and 32767. What else 0445 added as an `Integer` counts digits, bits or words of a large number, and is at
most 390. Numbers from about 2.4E4932 on are too large for an `Extended` and give infinity. Before 0445, those up to
1E4995 became 0, and with many digits up to about 1E5023. The form of the code for a 128-bit type, which no target uses,
had the fault from about 4.6E4898 on and is right too.

`tests/test/tconstreal3.pp` reads every power of ten from 1E-5000 to 1E4999 with both signs, and numbers at both ends of
the range. The script has three more kinds for the range of an `Extended`.

## The minus of a `Double` on ARM without a unit for it

0446 (issue #340): on 32-bit ARM, `-D` of a `Double` variable `D` was calculated as `0 - D` where no floating-point unit
calculates with a `Double`. That is so without any unit, the default of `arm-linux`, and with a unit for `Single`
numbers only, such as `-CfFPV4_SP_D16`. So `-D` of 0 was +0, `1 / -D` was +infinity, and a NaN kept its sign. Now the
sign bit is inverted, in integer registers. A `Single` was right, and so is 3.2.4 without any unit.

A compiler that itself runs on such an ARM also stored the constant `-0.0` as +0. Build it again for the change.

`tests/test/tminuszero1.pp` covers it, and the row `arm-linux:arith` the default.

## ARM units that calculate with `Single` only

0447 (issue #341): some 32-bit ARM units have no instructions for a `Double`: `FPV4_SP_D16` (Cortex-M4F), `FPV4_S16`
and `FPV5_SP_D16`. The compiler used some of them all the same: to convert between `Single` and `Double`, for `FMADouble`,
and, with `{$FPUTYPE}`, for constants such as 1.0. GNU `as` refuses them, the compiler's own object writer does not, and
QEMU has them all. Now conversions call the routines (on Windows CE `__stod` and `__dtos` of the system), and constants
come from memory. The compiler refuses `FMADouble` as it does without a unit: "The function used, is not supported by
the selected instruction set: FMA". Other units keep their code, with one exception: a
constant follows `{$FPUTYPE}` in the other direction too. With `-CfFPV4_SP_D16` and `{$FPUTYPE VFPV3}`, 1.0 comes from an
instruction of VFPv3, and came from memory.

`Abs`, `Sqr` and `Sqrt` of a `Double`, and `X * X`, ended the program with run-time error 207, as the run-time library
only had placeholders for them. They calculate now. `<` and `<=` of two `Single` numbers were true if one of them was
a NaN, and are false now.

`FPV5_D16` has the instructions for a `Double`, but the compiler does not know that and calculates in software. Before,
only conversions used the unit, and constants with `{$FPUTYPE}`. Now they do not either, with the same results.
The names of `FPV5_D16` and `FPV5_SP_D16` for clang were exchanged.

`tests/test/tfpusingle1.pp` covers it. No smoke row does, as the libraries of `arm-linux` are built without a unit, and
the compiler refuses them in a program with one.

## `{$FPUTYPE}` in an ARM program that calculates in software

0448 (issue #345): on 32-bit ARM, the command line decides whether a program calculates in software, as `arm-linux` does
by default. `{$FPUTYPE VFPV2}` in the source then changed the unit, but not that switch, and the code generator asked now
for the one, now for the other. The minus of a `Single` was `eor s0,s0,#-2147483648`, which does not exist, and a
`WriteLn` of a number stopped the compiler with internal error 2009112902. `-Ce` with `-CfVFPV2` was the same.

Now the calculations stay in software, and the program has the same code as without the directive. The directive tells the
assembler which instructions the source may use in assembler code. A note says so, which `-vn` shows. The directive does
not turn the unit on, because the run-time library has to fit: without a unit, its `LongJmp` does not restore the
registers `D8` to `D15`.

`{$FPUTYPE SOFT}` in a program with a unit stopped the compiler with an internal error. It is an error now that names
`-CfSOFT`.

`tests/test/tfputype1.pp` and the row `arm-linux:fputype` cover it.

## Named `Currency` constants

0450 (issue #352): on i386, i8086 and x86_64, except 64-bit Windows, a named `Currency` constant with a quotient was
10,000 times too small. `const A = Currency(10) / 4` was 0.0002, while `C := Currency(10) / 4` stored 2.5.

A `Currency` is a floating-point number there. The compiler has such a constant either as the amount or as the amount
multiplied by 10000, and a flag of the node says which. The symbol of a named constant kept the number without the flag,
and each use took the number for the multiplied one. A conversion and a sum are multiplied, and a quotient is not. A
product with a number was multiplied too, until 0434 gave products more digits. So `Currency(7.5) * 3` was wrong in
builds of `main` from 0434 to 0449, but in no release.

Everything that the compiler makes from a symbol had the fault: a default parameter, also with the quotient itself, a
constant of another unit, an `inline` function and the constant parameter of a generic. `{$if}` had the opposite one: it
compared 75000 for `Currency(7.5)`, and refused the constant where `Currency` is an `Int64`.

Now the symbol keeps the flags of the node, and the exact amount beside the number, in the `.ppu` too. So a named amount
is the same node as its calculation in place, except for a division by 0: `C := 2 / 0` compiles, and a named `2 / 0` is
refused where a `Currency` is needed, as before. That also changes `Abs` of a `Currency` constant where `Currency` is an
`Int64`: with a name, it lost the digits that no `Double` has. `{$if}` and the debug information use the amount, and
`ppudump` shows what the symbol keeps. The version of the `.ppu` format goes up. A named constant that is no amount,
such as `const D = Double(67540214030792.87)`, still becomes the `Currency` that a variable with its value becomes.

A `Currency` constant as the value of a typed constant, of a field of one or of an initialized variable with a
floating-point type was 10,000 times too large there, with a name and in place: `const D: Double = Currency(7.5)` was
75000. Where `Currency` is an `Int64`, such a declaration was refused. Now the amount is converted as an assignment
converts it. A quotient such as `Currency(10) / 4` was right there, and compiled everywhere.

3.2.4 has the faults of `{$if}` and of these typed constants too, and keeps them. For x86 it refuses a quotient as a
constant, and its products are right.

The symbol of a whole number keeps the flag of 0433 too. With `{$Q+}` and `const A = High(Int64) + 1`, `I := A` is
refused for an `Int64`, as `I := High(Int64) + 1` was before. It gave the lowest number. A `QWord` still takes it.

The default parameters of a routine's header and its body are now compared by their amounts. They were compared by the
stored numbers, so `Currency(2.5)` in the header and `Currency(50000) / 2` in the body, which is 25000, were equal, and
`Currency(10) / 4` and `Currency(2.5)` were not. Where `Currency` is an `Int64`, `Currency(2.5)` and the whole number
25000 were equal. An amount and a whole number still never are, as 1.0 and 1, except for 0 where both are an `Int64`. The
amounts 0 and -0 are equal now. Two values of a `Double` parameter are equal if they are the same `Double`.

`tests/test/tconstcurr13.pp` to `tconstcurr15.pp` cover this comparison, `tconstcurr16.pp` the typed constants,
`tconstovf5.pp` the whole number, and `tconstcurr11.pp` the other places.
`scripts/currency-constants.py` compares each of its calculations in place, as a named constant and as a default
parameter.

## A calculation outside of a routine, with checks

0451 (issue #353): with `{$Q+}`, `{$R+}` or `{$S+}`, `(A / B) - C` of `Currency` constants stopped the compiler with an
access violation on the same systems. It did so as a default parameter, and as a constant or an initial value in the
interface of a unit. With these checks, the compiler marks the current routine as one that calls others, and there is no
routine at these places. Now it tests for that.

`tests/test/tconstcurr12.pp` and the script cover it.

## Generics of a unit with a floating-point or set constant

0452 (issue #354): a unit with `generic TReal<const N: Double>` stopped the compiler with an access violation, and so did
a parameter of a set type or of another floating-point type, such as `Currency` on x86. The symbol of such a parameter
had a kind, but no memory for a value, which the compiler reads when it writes the `.ppu`. Now the value is 0 or the
empty set until a specialization gives one, as with whole numbers.

In a program, such generics compiled, but one that specializes itself with another of these constants got itself: in a
method of `TReal<0.5>`, `specialize TReal<0.25>` had 0.5. The compiler compared two such constants by a length that they
do not have. It compares their values now, and for a `Single` also on which side of its `Double` the number in the source
is, as the name of the specialization does.

3.2.4 has no constant parameters.

`tests/test/tgenconst34.pp` covers it.

0456 (issue #356): two specializations were one type if their constants are the same number in the compiler's largest
type, but different `Single` or `Double` numbers. `1.000000059604644775390624` is 1 as a `Single`, and the same number
with 626 at its end is 1.00000012. The compiler gave the two classes their own code and names, and still accepted an
assignment from one to the other and refused overloaded routines for both. `same_generic_constant` in `symutil.pas` now
compares them everywhere. `tests/test/tgenconst35.pp` and `tgenconst36.pp` cover it.

## Calculations with 80 and 128 bits in software

0453 (issue #348): the units `sfpux80` and `sfpu128` calculate with 80-bit and 128-bit numbers in software. Their source
`softfpu.pp` is a translation of Berkeley SoftFloat 2b from C, and more than 40 of its routines gave other results than
the original. Examples are `floatx80_to_int64` of 1001.5, which was 234 and is 1002, and `floatx80_to_int32` of 2^31, which
was the lowest `LongInt` and is the highest. The faults in the source:

- **A mask of 8 bits.** `not` was calculated in a byte, so clearing the last bit also cleared all bits above the eighth.
  That hit whole numbers from a fraction of a half or more, and products and quotients below the smallest normal number.
- **The `&&` and `!` of C became the `and` and `not` of numbers.** So rounding up and down looked at one bit of what is
  cut off. Numbers too large for a `LongInt` became the lowest one. The underflow flag could be missing, and the wrong one
  of two NaNs could be the result.
- **A shift without the sign.** On 32-bit processors, `floatx80_sqrt` and `float128_sqrt` of a number below 1 were wrong.
- **Signed and unsigned numbers in one comparison.** `floatx80_rounding_precision` of 32 or 64 gave wrong results.
- **The bits of a NaN** got lost in a conversion, or became others. The NaN of an invalid `float128` calculation had all
  bits set.
- **One case each** in `float64_is_signaling_nan`, in `floatx80_to_int64_round_to_zero` of -2^63 and -infinity, and in
  the rounding of a `Double` that is calculated with 32-bit numbers on a 64-bit processor.

This concerns programs that use these units, or `ufloatx80` and `ufloat128`, and 0455. Programs for a processor without a
floating-point unit, such as ARM Linux with software floating point, calculate each `Single` and `Double` with the same
source. There, only results with a NaN change: a signaling NaN such as 7FF0000020000000 in a calculation or a comparison
now raises `EInvalidOp`, and the sum of two NaNs can be the other one of the two. All 100 routines were
compared with the C original, and on x86_64 also with the processor and with exact fractions. The inputs were the limits
of each type, zeros, infinities, both kinds of NaN and random numbers, in all four rounding modes. None of 66 million
results and flags differs on x86_64, and none on i386, ARM64, ARM and 64-bit RISC-V. On big-endian processors, the
routines for 80 and 128 bits treat a NaN as the C original does for x86, and not as it does for SPARC.
`tests/test/tsoftfpu1.pp` and `tsoftfpu2.pp` cover each fault that changes a result.

## The flags of floating-point exceptions in software

0454 (issue #355): `float_raise`, which these routines call for an exception, always called `SysResetFPU`. That clears
`softfloat_exception_flags` on all processors but x86, so the flag of a masked exception was gone at once, with those set
before. It also raised every exception whose flag was set and which was not masked. So on x86, an exception that the
program had handled, or whose flag was set while it was masked, was raised again by the next one, even if that was
masked. Now a masked exception only sets its flag, and only an exception that occurs is raised.

The results of the routines stay the same. What the processor reports is checked against the mask before `float_raise`.
3.2.4 keeps the fault. `tests/test/tsoftfpu2.pp` covers it.

## Constants for x86 from a compiler without 80-bit numbers

0455 (issue #346): for x86 targets other than 64-bit Windows, the compiler holds `Currency` and `Extended` constants in
an `Extended`. On a host without one, that was a `Double`. So amounts above 225 billion could lose their last digits:
`C := 922337203685477.5807 - 0.0001` was 922337203685477.5807 and is .5806. Of the 4,051 calculations of
`scripts/currency-constants.py`, 865 were wrong for x86_64 Linux and for i386 Linux with a compiler that runs on ARM64,
and none is now. The amounts of named constants in the debug information were wrong too, and the script checks them.

The new unit `compiler/real80.pas` has a type with 80 bits and its operators, which use `sfpux80`. `bestreal` is this
type in an x86 compiler that is built with `-dFPC_SOFT_FPUX80` for a host without `Extended`, and `Extended` in the
others. Sums, products, quotients, square roots, conversions and the decimal digits are the same as with the processor.
`Exp`, `Ln`, `Sin`, `Cos` and `ArcTan` of a constant can have another last digit. For 64-bit Windows, whose largest type
is a `Double`, these compilers still calculate with a `Double`, and their constants do not change.

For 64-bit Windows, a compiler that runs on x86_64 Linux read numbers with 80 bits. So `{$if 0.1 + 0.2 = 0.3}` was true
there and `const C = 0.1; {$if C = 0.1}` false, and 1.100000023841858 chose a `Double` parameter instead of a `Single`.
It now gives what a compiler on Windows gives. Numbers after `.single` and `.double` in assembler code are the nearest
ones on all x86 targets, and a number after `.tfloat` has 80 bits for 64-bit Windows too, whatever the compiler runs on.

A division by a power of two becomes a product with its reciprocal. That is infinite in a `Single` or a `Double` if the
divisor is small enough, so `D / Double(4.94E-324)` was infinity, or NaN with a `D` of 0. That hit a `Single` on all
targets and a `Double` on x86. Such a division stays now.

These compilers generate the same code as those that run on x86_64: 1,857 compilations of test programs with
floating-point numbers, for x86_64 Linux and for i386 Linux at `-O2`, give the same code with both.
`tests/test/tconstreal4.pp` and `tconstreal5.pp` cover it, and the row `<target>:arith`. If `sfpux80` is the one without
0453, such a compiler stops at its start instead of giving wrong constants.

## `Currency` with a `Double`, with more decimals, and in steps

0457 (issue #358) is for targets where `Currency` is a 64-bit integer, scaled by 10000: all processors but i386, i8086
and x86_64, and x86_64 for 64-bit Windows. On the others, only numbers in the source with more than four decimals
change.

**A `Double` beside a `Currency` lost its digits.** The compiler converted it to a `Currency` first. So `C * D` with a
`D` of 0.00001 was 0, and `1000000 * D` with 1.50125 was 1501200 instead of 1501250. A number in the source was rounded
in the same way on all processors. Now such a sum, difference or product is a floating-point calculation, and its result
has the largest floating-point type, a `Double`. Upstream does that since `853be46686` and `0945e249bd`.

**A product was cut off to four decimals,** in each step. So `9.99 * 0.0825` was 0.8241, and `9.99 * 1.055 * 1000` was
10539.4000. Now:

- A number in the source with at most four decimals is an exact amount. `C * 1.19` is calculated with whole numbers, has
  the type `Currency`, and is rounded to the nearest amount, a tie to the even one. Upstream rounds like that since
  `85483dba7f`. Constants are rounded in the same way.
- `taddnode.calculate_steps` in `nadd.pas` looks at a product that can lose digits. If it is multiplied or divided
  again, or added to another such product or to a `Double`, all steps are calculated with a `Double`. The type does not
  change: if it would be a `Currency`, the result is rounded to one once, at the end. `C * 1.19 + Shipping` and
  `Price * Quantity * 1.055` need no `Double`, because only one of their products can lose digits.
- A `Double` has about 16 digits. So several steps, and calculations with a `Double` variable, can be wrong in the last
  digits where an amount is above about 100 billion. `scripts/currency-rates.py` counts these results.

**Comparisons:** a calculated side with a `Double` or with a quotient is rounded to a `Currency` before it is compared
with one. So `C * D = R` is true after `R := C * D`, and `C / 3 = R` after `R := C / 3`. A function of the unit `System`
with a `Currency`, such as `Sqr(C)` or `Sqrt(C)`, is a calculated side too. Next to a number, a quotient keeps its
digits, so `C / 3 > 0` is true for a `C` of 0.0001. A `Currency` and a `Double` that are not calculated are compared as
floating-point numbers. So 0 is less than 0.00001, and 1E300 is larger than every amount.

The compiler marks such calculations with `tnf_currency_result` and `tnf_currency_quotient`. A rule that changes a
calculation has to keep the mark: a division by a constant becomes a product, and a minus moves.

**Conversions:** `Int64(C)` is the scaled number, 25000 for 2.5, as on x86. It was 2. `LongInt(C)` and other integer
types are refused, as on x86, also for a constant. Both are upstream's `1e281948c3`. A `Currency` becomes a `Single`
through a `Double`, upstream's `d4b8d3a1d3`.

**Overflow:** with `{$Q+}`, a floating-point number that no `Currency` holds raises `EIntOverflow`, in
`fpc_round_currency_checkoverflow`. AArch64 converts such a number to the highest or the lowest amount without an
exception, and still does without `{$Q+}`. On macOS with Apple silicon, the processor raises `EInvalidOp` for it, with
and without `{$Q+}`, as before.

**Databases:** the PostgreSQL and Oracle units build an amount from groups of digits. They add `Currency` numbers now,
since a sum with a floating-point number would lose digits of large amounts.

`Abs(Double(C) * 1.055)`, stored in a `Currency`, was `C` itself at `-O4`. That came from 0440 and was in no release.

`tests/test/tcurrreal1.pp`, `tcurrcmp1.pp`, `tcurrcmp2.pp`, `tcurrcast1.pp`, `tcurrsteps1.pp` to `tcurrsteps3.pp`,
`tcurrmulround.pp`, `tcurrmulround2.pp`, `tcurrfromreal1.pp`, `tcurrency3.pp`, `tcurrency4.pp` and
`tests/webtbs/tw40550.pp` cover it. `scripts/currency-constants.py` has numbers with more than four decimals and
`Double` variables now, and `scripts/currency-rates.py` and `scripts/currency-expressions.py` are new.

0458 (issue #359): on 32-bit processors, the debug information had only the lower half of a named `Currency` constant
that needs more than 32 bits. `aggas.pas` cut off each constant that is no `aitconst_64bit`, but the debug information
has other kinds with 64 bits. `scripts/currency-constants.py` covers it.

0459 (issue #362) takes four fixes from upstream:

- `unaligned(C)`, `aligned(C)` and `volatile(C)` lost the mark that the number is scaled (`7659dba8e0`).
  `D := unaligned(C)` was 10,000 times too large. Test: `tunaligned1.pp`.
- On i386 and x86_64, except 64-bit Windows, `Val` read a `Currency` as a floating-point number. It accepted one that is
  too large, and lost digits if the x87 calculates with 53 bits (`64058d57cc`). The routine that it uses now rounded
  once for each digit too many, on the other processors already: 3.356848 was 3.3569. Ours rounds once, a tie to the
  even amount, for numbers in the source too. Test: `tw42108.pp`.
- A variant that no `Currency` holds became another amount, and raises `EVariantOverflowError` now (`4fde9bf9cb`). Ours
  also covers custom variants. Test: `tvarcurrrange.pp`.
- `TFMTBCDField.AsCurrency` did not store an amount in a field with fewer than four decimals (`2164e05b5e`). Test:
  `tdbfmtbcdcurr1.pp`.

0460 (issue #361): on m68k, `Round` of a `Double` from 2^52 on could be another number, if bit 31 of its lower half is
set. That half was a signed number. So amounts from about 450 billion on could be wrong. Test: `troundwhole1.pp`.

0461 (issue #363): on x86, next to a number that no `Currency` holds, the operands of a calculation become `Extended`.
If only inlining or a known value shows such a number, as in `(C + Lowest) - Two`, this happens after the first pass.
Then `firstpass_new_statements` in `nutils.pas` has to run the first pass of these conversions, and did it for constants
only. So the compiler stopped with an internal error at `-O4`. That came from 0434 and was in no release. Test:
`tcurrlarge1.pp`.

0462 (issue #364): on macOS on x86_64, an exception of the x87 left the numbers of the interrupted calculation on its
register stack. After seven exceptions it was full, and each calculation with `Currency` or `Extended` raised
`EInvalidOp`. Now the signal handler empties it, as the one for Linux does. Test: `tx87stack1.pp`.

**Upstream's other `Currency` fixes since `fa51767875`.** Their tests pass with this series, without these commits:
`5719db7cd6`, `e09d3638c5`, `7b140d35cd`, `c52699bcbc`, `8b40479473`, `94c7fd042c`, `7e7671146f`, `c761a08ecd`,
`7c0cc3b759`, `baedf8728f`, `5d72ef5bad`, `8521554847`, `288fd6dfa4`, `0d76f2fb7f` and `dea162fe5b`. These come with a
newer base:

| Commit | What is left until then |
|---|---|
| `f9d4efa681` | a `Currency` in a `bitpacked` record or array stops the compiler with internal error 200706091 |
| `7b7ea12e5f` | `div` and `mod` of `Currency` compile where it is an integer, with right results, and not on x86 |
| `dbe07c47d8` | `Val` reports an error for a text with a `#0` in it. With the newer base, the text ends there |
| `aada19e3b1` | conversions of variants with an `FmtBCD` |

**Where this series differs from upstream on purpose.** Keep these when the base moves:

- **Numbers with at most four decimals:** they are exact amounts in a product, a sum and a difference. Upstream
  calculates `C * 1.19` with a `Double`, which can be 0.0001 off from about 110 billion on.
- **Comparisons:** a `Currency` and a `Double` that are not calculated are compared as floating-point numbers. Upstream
  rounds the `Double` to a `Currency`, so 0 equals 0.00001.
- **Steps** have the type `Currency` if all their numbers are amounts, and are rounded once.
- **The overflow check** of a floating-point number that becomes a `Currency`, with `{$Q+}`.
- **`Val`** rounds once, a tie to the even amount (0459). Upstream's routine rounds once for each digit too many.
- **`Round` on m68k** (0460) and **the x87 on macOS** (0462). Upstream's `main` still has these faults.

## Updating the series

`FPC_EXPECT_TREE` in `toolchain.conf` pins the tree produced by applying the patch series to the base.
The build fails if the base or the series drifts.

To take a new series from a branch built on the same base:

    scripts/update-series.sh 3.3.1 <git-url>#<branch>

It rewrites `patches/`, updates `FPC_EXPECT_TREE` and writes `SERIES_AUTHOR` into our own patches. Review the
diff, commit, and tag the next build (`3.3.1-b<N+1>`).
