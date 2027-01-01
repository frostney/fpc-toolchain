# Patches

Applied in name order on `release_3_2_4-branch` at `82947b0d` (rc2 plus 8 commits). 0001 and 0002 come unchanged from
`fixes_3_2`; 0003 to 0008 are ours, the 3.2.4 ports of 3.3.1's patches 0146, 0144, 0165, 0201, 0223 and 0227. So are
0009, which is the part of 0222 for macOS programs, and 0010 and 0011, the ports of 0228 and 0229. 0012 is the same part
of an upstream commit as 3.3.1's 0296, and 0013 is the port of 0297. 0014 is an upstream fix that 3.3.1's base has, 0015
and 0016 are the ports of 0298 and 0299, and 0017 is the part of 0302 that 3.2.4 needs: its unit has no indexed
properties and does not write record properties. 0018 is the part of 0303 that it needs, as it has no anonymous
functions. 0019 is from 3.3.1's base, and 0020 to 0030 are the ports of 0305, 0307, 0310 to 0313 and 0315 to 0319. 0031,
0033 to 0035, 0037 and 0041 do what 3.3.1's base does, 0032 is the part of 0314 that 3.2.4 needs, 0036, 0038, 0039,
0042 to 0046 and 0048 are the ports of 0321, 0325, 0327, 0329, 0336, 0338, 0340, 0341 and 0343, 0047 is the part of
0342 that 3.2.4 needs, as it passes no records in the registers of ARM's hard-float ABI, and 0040 is from 0328 and
3.3.1's base. 0049 to 0055 are the ports of 0358, 0360, 0362, 0348 and 0395 to 0397, 0056 is the same upstream
commit as 0408, 0057 and 0058 are the ports of 0409 and 0410, and 0060 to 0063, 0065, 0066, 0068 and 0069 are the
ports of 0418, 0420, 0424, 0426, 0435, 0436, 0438 and 0439. 0067 is for 3.2.4 only, since 3.3.1 has another
`heaptrc`.

| patch | upstream | why |
|---|---|---|
| 0001 | `d3f0905b` | A forked child of a threaded program can deadlock converting `TProcess.CurrentDirectory`. lwpt and GocciaScript's compliance runner set it. Unix only. |
| 0002 | `c118291b` | The same deadlock when the child opens `/dev/null` for `poNoConsole`, which lwpt's tests use. Unix only. |
| 0003 | none | At `-O2` an `Exit` taken before the function result moves to another register returned that register's stale value ([#24](https://github.com/frostney/fpc-toolchain/issues/24), FPC issue #41558). GocciaScript hit it with 3.3.1. All targets. |
| 0004 | none | On aarch64 and mips a nested `inline` routine, inlined into its parent, read the parent's stack-passed parameters from other slots of the frame ([#25](https://github.com/frostney/fpc-toolchain/issues/25)). GocciaScript hit it with 3.3.1. aarch64 and mips. |
| 0005 | none | A single quote in an output path, such as `O'Brien/`, broke the shell commands the compiler writes: `ppas.sh` (`-s`) stopped with a syntax error, and so did the assembler pipe (`-ap`) where the compiler pipes to an external assembler, as on aarch64 Linux ([#70](https://github.com/frostney/fpc-toolchain/issues/70)). Unix hosts. |
| 0006 | none | One x86_64 peephole rule could take a memory operand for a register when the compiler's own memory lay at an unlucky address ([#97](https://github.com/frostney/fpc-toolchain/issues/97)). It has not been seen with 3.2.4; the same fault in other rules gave wrong code with 3.3.1. No test covers this rule. |
| 0007 | none | The atomic functions, such as `InterlockedExchange`, gave no order to the loads and stores around them on aarch64, arm and PowerPC, so data that one thread hands to another could arrive late ([#131](https://github.com/frostney/fpc-toolchain/issues/131)). aarch64, arm and PowerPC. |
| 0008 | none | A shared library whose file name has more than 72 characters recorded only the first 72 as its soname, without a message, so a program linked with it looked for a file that does not exist ([#130](https://github.com/frostney/fpc-toolchain/issues/130)). The smoke row `<host>:soname` (`SMOKE_SONAME`) reads such a soname back. Linux and BSD. |
| 0009 | none | On macOS a program with stack checking (`-Ct`) crashed when its main thread's stack was full, where it should have reported the overflow, and on x86_64 it reported one after 256 KB ([#135](https://github.com/frostney/fpc-toolchain/issues/135)). macOS. |
| 0010 | none | On Windows a stack overflow found in a routine with 4 KB or more of local variables could end the program without a message, on x86_64 always ([#139](https://github.com/frostney/fpc-toolchain/issues/139)). Windows. |
| 0011 | none | The same end when the overflow came at an unlucky place, because the RTL never asked Windows to keep room for the exception's handlers. Windows. |
| 0012 | c842e6b6b5, in part | A routine could return with the upper half of its caller's `xmm6` to `xmm15` changed ([#153](https://github.com/frostney/fpc-toolchain/issues/153)), which a C program that calls a library notices. x86_64 Windows. |
| 0013 | none | A function with a C calling convention did not return the address of its result when the caller passes that address, as the ABIs ask ([#155](https://github.com/frostney/fpc-toolchain/issues/155)). A caller built with Microsoft's compiler reads the result through it and crashed. x86_64, i386, mips and sparc. 0015 has the part for the callbacks of the `Rtti` unit. |
| 0014 | [`1923c8a6`](https://gitlab.com/freepascal.org/fpc/source/-/commit/1923c8a6117876ed9646ed0ea8a7f8f2f49123bf), in 3.3.1's base | A record whose only field is a `Single` or a `Double` went in an xmm register on 64-bit Windows, so a C function got a wrong value, and a `const` record of one `Single` that a routine passes on stopped the compiler with internal error 2009112505 ([#159](https://github.com/frostney/fpc-toolchain/issues/159)). |
| 0015 | none | The `Rtti` unit's calls and callbacks passed and returned records, static arrays, objects, large sets, characters and 64-bit Booleans differently from the compiler on 64-bit Windows and i386, and callbacks on 64-bit Windows gave wrong arguments to every method whose result is in memory ([#156](https://github.com/frostney/fpc-toolchain/issues/156)). On every processor, a callback that returned a record with a string left its caller a string that was already freed, and never freed what its result and `var` parameters held before. |
| 0016 | none | The defect of 0013 on m68k Linux ([#157](https://github.com/frostney/fpc-toolchain/issues/157)): the address is in `a0`, where gcc returns it, and in `d0`, where LLVM does. On a 68000 or ColdFire, a routine with more than 32 KB of variables no longer loses the result in `a0` when it restores its registers. |
| 0017 | none | The `Rtti` unit's callbacks failed with an open array parameter, and wrote the address of an untyped `var` parameter into the variable. A result or `var` parameter given as a value of another type was copied with the wrong size. `Currency` values lost digits, through `Invoke` on i386 and `ffi.manager`, and in properties on 64-bit Windows. On 64-bit Windows a callback made at run time cannot raise an exception for its caller, as it has no unwind information, so the `EInvalidCast` for a value that does not fit ends the program there ([#163](https://github.com/frostney/fpc-toolchain/issues/163)). |
| 0018 | none | `specialize` was unknown in the `except` part of a `try` statement, and in `{$mode delphi}` a specialized routine gave "Illegal expression" there ([#164](https://github.com/frostney/fpc-toolchain/issues/164)). Outside Delphi mode `specialize` is a reserved word there now, as it is everywhere else. |
| 0019 | in 3.3.1's base | On x86_64 Linux and macOS an `Extended` argument on the stack, or a record of one, was not at an address that is a multiple of 16, so a C routine read something else ([#167](https://github.com/frostney/fpc-toolchain/issues/167)). Units that pass such values have to be compiled again: a unit from before puts them at the other address. |
| 0020 | none | On AArch64, from `-O2`, a routine that takes or returns a record of a one-element array of `Double` or `Single` did not assemble ([#168](https://github.com/frostney/fpc-toolchain/issues/168)). |
| 0021 | none | `ffi.manager`, which makes the `Rtti` unit's calls and callbacks with `libffi`, passed arrays, objects, sets, short strings, Variants and many records differently from the compiler. On x86_64 Linux and macOS no call worked at all, because `ffi.pp` had another number for the calling convention than `libffi`, and on macOS it did not link the library. The address of a callback was that of its data, not of its code. On MIPS, RISC-V and AArch64 Windows `libffi` wrote behind the record `ffi_cif`. On i386 the unit serves `cdecl` and `stdcall` only, on x86_64 Linux and macOS it refuses small `bitpacked` records and passes records aligned to 16 bytes wrongly, and 0023, 0024, 0026, 0029 and 0030 correct what was left on 32-bit ARM, MIPS, PowerPC and SPARC64 ([#165](https://github.com/frostney/fpc-toolchain/issues/165)). |
| 0022 | none | A unit did not store that a record has a variant part, so on big-endian PowerPC64 a program passed some of these records in other registers than the unit's routine expected ([#173](https://github.com/frostney/fpc-toolchain/issues/173)). The format of the units changes, so units from before have to be compiled again; the compiler says so. |
| 0023 | none | Some arguments and results of C functions were not where the C compilers put them: small values and records on the stack of PowerPC, big-endian PowerPC64 and SPARC64, `Int64` and `Double` on the stack of PowerPC, records of 8 bytes on MIPS, and small records as results on m68k Linux ([#174](https://github.com/frostney/fpc-toolchain/issues/174)). On m68k, a call that passes a `Double` directly below the frame pointer changed that pointer, and the program crashed. Units that pass such values have to be compiled again; the compiler does that for all units because of 0022. |
| 0024 | none | On 32-bit ARM and MIPS, `RecInitData` of the `TypInfo` unit read the managed fields of a record at another place than the compiler puts them, so the `Rtti` unit took some records with a string for records without one, and it read wrong parameter types of method types. `ffi.manager` has the same for the fields of a record; on MIPS it passed the address of a result behind `Self`, and on m68k Linux it did not follow 0023 ([#172](https://github.com/frostney/fpc-toolchain/issues/172)). |
| 0025 | none | A SPARC64 Linux program that uses a shared library but not the C library hung at its start. The smoke row `dynstart` reads the code of the start routine, since a build has no dynamic linker for the target ([#175](https://github.com/frostney/fpc-toolchain/issues/175)). |
| 0026 | none | On SPARC64 Linux, C functions got wrong values for `Double`s after the sixth argument, records with floating-point fields, records of an odd size and large results ([#177](https://github.com/frostney/fpc-toolchain/issues/177)). |
| 0027 | none | On SPARC64 and MIPS, reading or writing a `Double` or `Single` of a packed record that is not aligned stopped the program ([#178](https://github.com/frostney/fpc-toolchain/issues/178)). |
| 0028 | none | From `-O2` on MIPS, a value cut to 8 bits before the store of another byte was stored in place of it ([#182](https://github.com/frostney/fpc-toolchain/issues/182)). |
| 0029 | none | C functions got wrong values for packed records that start with an `Int64` or `Double` on ARM and MIPS, records of a floating-point number and an empty record on PowerPC64 and m68k, and records of 3, 5, 6 or 7 bytes on PowerPC64. A record of one byte was wrong on big-endian MIPS and SPARC64, also between Pascal routines ([#183](https://github.com/frostney/fpc-toolchain/issues/183)). |
| 0030 | none | `MaxLength` of a short string and the published properties of a class were read at another place than the compiler puts them, on processors that need aligned data. `ffi.manager` passes dynamic arrays and numbers behind an empty record on MIPS as the compiler does, and packed records to `cdecl` routines on ARM and MIPS, as far as the type information shows that they are packed, and on SPARC64 empty records and numbers in arrays as 0026 does ([#172](https://github.com/frostney/fpc-toolchain/issues/172)). |
| 0031 | in 3.3.1's base | A class variable in a record counted as one of its fields, so the record was passed and returned in another place than the same record without it: on the stack on x86_64 Linux and macOS, and in other registers for two to four equal floating-point numbers on AArch64. C functions and `ffi.manager` got wrong values ([#185](https://github.com/frostney/fpc-toolchain/issues/185)). Units that pass such records have to be compiled again; the compiler does that for all units because of 0022. |
| 0032 | none | From `-O2` on PowerPC and big-endian PowerPC64, a write to a part of a short string or of a record of three bytes was lost when that is a field of a record small enough for a register ([#191](https://github.com/frostney/fpc-toolchain/issues/191)). |
| 0033 | in 3.3.1's base | The operators `Initialize` and `Finalize` of a class variable's type also ran with those of the record or object that declares it, at an address outside of it, which crashed the program or changed other memory ([#192](https://github.com/frostney/fpc-toolchain/issues/192)). |
| 0034 | in 3.3.1's base | On ARM macOS, a routine that copies a packed record from the stack stopped the compiler with internal error 2014121702: the compiler took the record to have its usual alignment there ([#195](https://github.com/frostney/fpc-toolchain/issues/195)). |
| 0035 | in 3.3.1's base | On AArch64, a `cdecl` routine that has an array of strings as a parameter did not count the strings in its copy of the array, so the program could end with runtime error 216 ([#195](https://github.com/frostney/fpc-toolchain/issues/195)). |
| 0036 | none | On ARM macOS and iOS, C functions got wrong values for small records on the stack, unless they have only floating-point numbers of one type. The same happened in Pascal routines that C calls ([#197](https://github.com/frostney/fpc-toolchain/issues/197)). Compile units again that pass such records. |
| 0037 | in 3.3.1's base | On AArch64 with `-Os`, a copy of a record of 40 to 64 bytes with 8-byte fields, or of 20 to 32 with 4-byte fields, wrote up to four times that much memory ([#196](https://github.com/frostney/fpc-toolchain/issues/196)). |
| 0038 | none | On x86_64 and i386, the frame information of a program built with `-g` (`.debug_frame`) did not say where a routine keeps the registers that it saved, and debuggers could not read it on 64-bit systems ([#194](https://github.com/frostney/fpc-toolchain/issues/194)). The code does not change. |
| 0039 | none | On m68k, each call of a `cdecl` function with a result in memory left 4 bytes on the stack, so a long loop of them crashed ([#204](https://github.com/frostney/fpc-toolchain/issues/204)). |
| 0040 | none | `ffi.manager` passed packed records, small sets, Variants and records in callbacks on SPARC64 differently from the compiler, and on MIPS the address of a result other than a record or a method pointer before Self. The compiler for SPARC64 stopped with internal error 200408203 at an empty record as a parameter ([#172](https://github.com/frostney/fpc-toolchain/issues/172)). |
| 0041 | in 3.3.1's base | On MIPS, SPARC and SPARC64, a program stopped at a packed record at an odd address that was passed by value, on MIPS at every 16-bit and 32-bit number at an odd address ([#210](https://github.com/frostney/fpc-toolchain/issues/210)). |
| 0042 | none | From `-O2` on, storing a 64-bit variable at an odd address, as in a packed record, destroyed the variable on MIPS. On SPARC64 a negative 32-bit number read from there as a 64-bit one lost its sign ([#212](https://github.com/frostney/fpc-toolchain/issues/212)). |
| 0043 | none | In mode Delphi, a generic with its type arguments was read right only as the first and only operand of an expression. `N + TMath.Same<LongInt>(1)` gave an internal error, or no code at all without a message. In `with M do N := Inst<LongInt>(2)`, the generic method ran with the `Self` of the method around it instead of `M` ([#215](https://github.com/frostney/fpc-toolchain/issues/215)). In modes other than Delphi, `TMath.Same<LongInt>(1)` without `specialize` is now an error everywhere; it gave no code in some places. Limits: `TSon.Same < 5` is an error when `TSon` has a generic `Same<T>` and only its parent class has a `Same` that is not generic, and `Son.Same<LongInt>(1)` is one when it is the other way round. If something that is not generic has the name of the generic, `Name<Type>=` and `Name<Type>>` need a space before the last sign. A constant from a unit that comes later in `uses` hides a generic with the same name. In a declaration, a generic of a unit is not found behind another type of that name (`TItem = TOther`). `@TMath.Same<LongInt>` is not supported. |
| 0044 | none | A library compiled without `-Cg`, the default on several processors, such as AArch64, i386 and ARM, was linked with GCC's `crtbegin.o` and `crtend.o`, which are for programs. A handler that it gave to C's `atexit` then ran at the end of the program, when the library was gone, and the program crashed ([#219](https://github.com/frostney/fpc-toolchain/issues/219)). |
| 0045 | none | On MIPS a global `Int64` that is not at a multiple of 8, as in a packed record, was read and written 64 KB lower in part when it lay across an address with 32 KB in its low 16 bits, because the high part of the first byte's address was used for all of it ([#221](https://github.com/frostney/fpc-toolchain/issues/221)). MIPS and MIPSel. |
| 0046 | none | On AArch64, a record with a variant part of one to four `Single` or `Double`, such as a vector with `X, Y` or an array, and one of a `Double` and a `TDateTime`, was passed to C and returned in integer registers instead of floating-point ones ([#228](https://github.com/frostney/fpc-toolchain/issues/228)). `ffi.manager` follows the same rule, and lists a record's numbers of one kind at one place only once, as a record with more than 64 of them in its variants failed on x86_64. |
| 0047 | none | On ARM Linux with `-CaEABIHF`, a `Double` on the stack did not start at a multiple of 8, and a record was split between registers and the stack behind a floating-point argument on the stack ([#229](https://github.com/frostney/fpc-toolchain/issues/229)). Limit: records of floating-point numbers are still in integer registers with this ABI. |
| 0048 | none | On x86_64, a record of 16 bytes whose second half is padding could not be returned. 3.2.4 has no `align`, so no source is known that makes one ([#230](https://github.com/frostney/fpc-toolchain/issues/230)). |
| 0049 | none | On MIPS, `W - W` was not 0 with optimization, because only one of two equal operands was replaced. A pointer stored at its own address was lost ([#239](https://github.com/frostney/fpc-toolchain/issues/239)). |
| 0050 | none | On PowerPC64, a `Double` stored as a `Single` was cut instead of rounded, also without optimization, a negated `LongWord` kept bits above its 32, and a product with `High(QWord)` was wrong ([#239](https://github.com/frostney/fpc-toolchain/issues/239)). |
| 0051 | none | On SPARC64, the product of two `LongInt` values, the remainder of two `LongWord` values and `LongWord(S)` of a negative `ShortInt` or `SmallInt` kept bits above their 32. On SPARC and SPARC64, a `Single` was moved into a register that is half of a `Double` still in use, and `mod` without overflow checks tested an old overflow flag ([#239](https://github.com/frostney/fpc-toolchain/issues/239)). |
| 0052 | none | On i386 with `-CfSSE2` or later, the compiler did not know that a call it adds itself overwrites the SSE registers. No program that 3.2.4 compiles wrongly is known ([#242](https://github.com/frostney/fpc-toolchain/issues/242)). |
| 0053 | none | On 64-bit processors other than PowerPC64, `(A + B) div C` of unsigned numbers was calculated in 32 bits when the result has 32 bits, so a sum or product that needs more was cut off, and so was an operand of the division in `(A + B div C) and 255` ([#265](https://github.com/frostney/fpc-toolchain/issues/265)). Our 3.3.1's patch 0395. |
| 0054 | none | On SPARC, an `Int64` shifted right with its sign, or divided by a power of 2, lost bits of its upper half: `4294967296 div 2` was 0 ([#267](https://github.com/frostney/fpc-toolchain/issues/267)). Our 3.3.1's patch 0396. |
| 0055 | none | On m68k, the same shift left its parameter on the stack, so another call could get wrong arguments ([#267](https://github.com/frostney/fpc-toolchain/issues/267)). Our 3.3.1's patch 0397. |
| 0056 | `0d1f9e2ccd` | `ToArray` of a collection in `Generics.Collections` crashed with an access violation when its enumerator could not be made, for example without memory, and the exception was lost ([#268](https://github.com/frostney/fpc-toolchain/issues/268)). |
| 0057 | none | On ARM Linux, a program that links the C library ended without it: what C code printed to a file or a pipe was lost, and `atexit` functions did not run ([#283](https://github.com/frostney/fpc-toolchain/issues/283)). Our 3.3.1's patch 0409. |
| 0058 | none | A raise, `CaptureBacktrace` and `dump_stack` on a stack that the program made itself, such as a coroutine's, could crash the program, since they read what the frame of its first routine points to ([#287](https://github.com/frostney/fpc-toolchain/issues/287)). MIPS Linux and OpenBSD keep the fault. Our 3.3.1's patch 0410. |
| 0060 | none | On AArch64 with `$Q+`, a `Currency` multiplied by 1 or 0, or with 0 added or subtracted, stopped the compiler with internal error 2014112304 ([#299](https://github.com/frostney/fpc-toolchain/issues/299)). Port of 3.3.1's 0418. Smoke row `<target>:arith`. |
| 0061 | none | On PowerPC64 and SPARC64, a negative `LongInt` shifted right by a variable count of 0 lost its sign in the upper half of the register, so `-5 shr 0` was 4294967291 as an `Int64` ([#293](https://github.com/frostney/fpc-toolchain/issues/293)). No other count and no other type had it. Port of 3.3.1's 0420. Smoke row `<target>:arith`. |
| 0062 | none | A `Single` converted to `Currency` was multiplied by 10000 as a `Single`, which holds 24 bits, so 79997.5 became 79997.4976. So did `C + 79997.5` for a `Currency` `C`, since the constant is a `Single` ([#303](https://github.com/frostney/fpc-toolchain/issues/303)). Port of 3.3.1's 0424. Smoke row `<target>:arith`. |
| 0063 | none | With `$Q+` on PowerPC64, `-D` of a `Double` and `-(A / B)` of two `Currency` numbers raised `EIntOverflow` after an earlier overflow that the program had caught ([#306](https://github.com/frostney/fpc-toolchain/issues/306)). Port of 3.3.1's 0426. Smoke row `<target>:arith`. |
| 0065 | none | A program that ran out of memory could end with exit code 217 and no message, since a raise had no memory for its own record ([#309](https://github.com/frostney/fpc-toolchain/issues/309)). Our 3.3.1's patch 0435. |
| 0066 | none | With `$Q+` on 64-bit Windows, `(-C) + 0`, `1 * (-C)` and `(-C) * 0` of a `Currency` raised `EIntOverflow` for a result that fits ([#316](https://github.com/frostney/fpc-toolchain/issues/316)). Port of 3.3.1's 0436. Smoke row `<target>:arith`. |
| 0067 | none | `heaptrc` reported the first free of some blocks as a second one, and the program ended with exit code 1. It keeps a block's checksum and the mark of a released block in one field, and the checksum could be equal to the mark ([#331](https://github.com/frostney/fpc-toolchain/issues/331)). The checksum is never the mark now. 3.3.1's `heaptrc` has no such checksums. Smoke row `<target>:heapmark`. |
| 0068 | none | `-(X div 4)` of an `Int64` `X` whose value is known stopped the compiler on i386 with internal error 200204021, from `-O3` on ([#319](https://github.com/frostney/fpc-toolchain/issues/319)). Port of 3.3.1's 0438. Smoke row `<target>:arith`. |
| 0069 | none | With `$Q+` on 32-bit PowerPC, `-D` of a `Double` raised `EIntOverflow` after a division by 0 that the program had caught ([#320](https://github.com/frostney/fpc-toolchain/issues/320)). Port of 3.3.1's 0439. Smoke row `<target>:arith`. |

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

0005 quotes a single quote and a backslash in a path for a POSIX shell, in `compiler/cfileutl.pas` and
`compiler/cscript.pas`; it is 3.3.1's patch 0165 (issue #63), which applies to 3.2.4 unchanged. `maybequoted` and
`maybequoted_for_script` wrote a single quote inside a single-quoted Unix string as `\'` and a backslash as `\\`, but a
shell takes everything between single quotes literally, so `\'` ended the quoted text. A single quote is now written
as `'\''` and a backslash as itself. `UnixRequoteWithDoubleQuotes`, which turns such a command line into the
Windows-style quoting `ExecuteProcess` takes when the compiler starts the assembler or the linker itself, now reads it
as a shell does, and the `echo Linking` and `DoExitLink` lines of `ppas.sh` quote the file name too. With 3.2.4-rc2+3
and the output directory `O'Brien/out`, `ppas.sh` stopped with a syntax error on x86_64 and aarch64 Linux and on
aarch64 macOS, and the assembler pipe (`-ap`) with `Unterminated quoted string` on aarch64 Linux. `-ap` built on the
other two: x86_64 Linux writes its objects with the internal assembler, and macOS assembles with clang
(`as_clang_asdarwin`), which `TExternalAssembler.DoPipe` does not pipe to. The default route, which starts the
assembler and the linker itself, built on all three. The smoke row
`<host>:quotedpath` (`SMOKE_QUOTEDPATH`) builds a unit and a program into a directory named `it's quoted` by default,
with `-ap` and with `-s` and its `ppas.sh`, and runs the program, on x86_64 and aarch64 Linux and macOS.

0007 makes the atomic functions and the reference counts of strings, dynamic arrays and interfaces full memory
barriers, as they are on x86 and MIPS; it is 3.3.1's patch 0223 without LSE and RISC-V, which 3.2.4 does not have.
aarch64 now uses `stlxr` and `dmb ish`, ARMv6 and later `dmb` or its older form on both sides of the `ldrex`/`strex`
loop, and PowerPC `sync`. The shipped arm units for Linux call a kernel routine that has the barriers; there only a
compare-exchange that fails was no barrier. `ReadBarrier`, `WriteBarrier` and `ReadWriteBarrier` did nothing in those
units, on ARMv6K, ARMv6Z and ARMv6T2 and in Thumb-2 code, and PowerPC's `ReadWriteBarrier` ordered no stores; they work
now. On Apple silicon two threads handed over about one million values, with each of the functions in turn, in 20 runs:
with 3.2.4-rc2+4, 40 to 164 of them arrived before the data written ahead of them, and with the patch none. It is
carried although no project of ours has reported it: the fault shows only sometimes and on code that is right, and
programs with threads built with 3.2.4 run on Apple silicon. The smoke row `<target>:atomic` (`SMOKE_ATOMIC`) runs that
program on all five hosts and Win32.

0009 takes the size of the main thread's stack from the system on macOS. The RTL used `InitialStkLen`, 8 MB, but the
system's default is 8,176 KB, so the stack ended before the check could report it. On x86_64 the compiler set
`InitialStkLen` to 256 KB, so the check reported an overflow when most of the stack was free; it is 8 MB there too now.
The smoke row `<target>:stackcheck` (`SMOKE_STACKCHECK`) overflows the main thread's stack of a program built with `-Ct`
on Linux and macOS.

0010 lets a routine touch the stack's pages before it moves the stack pointer, so that the unwind information is right
and room is left for the exception. 0011 calls `SetThreadStackGuarantee` for the main thread and for every thread that
the RTL starts, as 3.3.1 does: 32 KB on x86_64 and 16 KB on i386. In a library that is the thread that loads it, which
keeps the room afterwards. They are carried although no project of ours has reported it, since a program that ends
without a message gives its user nothing to report. The smoke row `<target>:bigframe` (`SMOKE_BIGFRAME`) overflows
stacks with 9, 20 and 40 KB of local variables.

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

[#64](https://github.com/frostney/fpc-toolchain/issues/64) is not a compiler bug, but 3.2.4 has it too: the Darwin
errno table spells `EILSEQ`'s message `llegal byte sequence`, which `SysErrorMessage(92)` returns on every Darwin
target. GocciaScript hit it with 3.3.1 (patch 0166); no project built with 3.2.4 has, so 3.2.4 does not carry it.
A port is the same one-line change to `rtl/darwin/errnostr.inc`, line 122, as 3.3.1's patch 0166 (whose context
differs from 3.2.4's at the end of the file), with `SMOKE_ERRNOSTR` for the smoke row.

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
| [#77](https://github.com/frostney/fpc-toolchain/issues/77) | wrong code or a failed compile: a 64-bit product beside the 32-bit product of the same operands, on aarch64, arm and i386 | -O2+ | 0169 |
| [#84](https://github.com/frostney/fpc-toolchain/issues/84) | wrong code: a constant kept after a write through another name | -O3, -O4 | 0175 |
| [#87](https://github.com/frostney/fpc-toolchain/issues/87) | wrong code: a value parameter of an inlined routine changes with the variable that was passed, or that variable with it | all, inline | 0181 |
| [#89](https://github.com/frostney/fpc-toolchain/issues/89) | internal error 200306031: a `not` of a local that is a known constant, on x86_64 | -O3, -O4 | 0183 |
| [#90](https://github.com/frostney/fpc-toolchain/issues/90) | wrong code: `P := P^.Next; P^.Next := P` in a loop does not write, on x86 | -O2+ | 0184 |
| [#95](https://github.com/frostney/fpc-toolchain/issues/95) | wrong code: a variable with an `Initialize` operator in an inlined routine is initialized once, not at every call | all, inline | 0187 |
| [#103](https://github.com/frostney/fpc-toolchain/issues/103) | wrong code: a `LongWord` that is stored and read again keeps the sign of the 64-bit value it came from, on x86_64 | -O1 to -O3 | 0190 |
| [#104](https://github.com/frostney/fpc-toolchain/issues/104) | wrong code: `L := LongWord(QWord(L) shr 32)` leaves `L` as it is, on x86_64 | -O2+ | 0192 |
| [#107](https://github.com/frostney/fpc-toolchain/issues/107) | wrong code: no overflow error for `QWord(0) - A`, on x86_64 | all | 0196 |
| [#111](https://github.com/frostney/fpc-toolchain/issues/111) | rejects valid code: with range or overflow checks, a known value that does not fit stops the compiler, also in a branch that never runs | -O3, -O4 | 0196, 0200 |

For 3.2.4 final, drop the patches the final contains (`git cherry`) and tag `3.2.4-b1`.
