{ %OPT=-O2 }
{ smoke-ssethread.pas: the smoke row <target>:ssethread (SMOKE_SSETHREAD in toolchain.conf). On Windows, the compiler
  adds a call that looks up the address of a thread variable. On i386 with SSE2 the compiler did not know that a call it
  adds overwrites the SSE registers (patch 0348, issue #242). The lookup of the run-time library seldom uses them, so
  this program puts one in front of it that overwrites all that a function may change. Prints "ssethread ok", or each
  wrong value and exits with 1. }
{$mode objfpc}
{$asmmode att}
{$ifdef CPUI386}
{$fputype SSE2}
{$endif}
program ssethread;

threadvar
  Kept: Double;
  Doubled: Double;

var
  { the function of the run-time library, which the code of the compiler calls }
  Relocate: Pointer; external name 'FPC_THREADVAR_RELOCATE';
  OldRelocate: Pointer;
  Failures: LongInt;

{$ifdef CPUI386}
function Overwrite(Offset: LongWord): Pointer; assembler; nostackframe;
asm
  call *OldRelocate
  xorps %xmm0,%xmm0
  xorps %xmm1,%xmm1
  xorps %xmm2,%xmm2
  xorps %xmm3,%xmm3
  xorps %xmm4,%xmm4
  xorps %xmm5,%xmm5
  xorps %xmm6,%xmm6
  xorps %xmm7,%xmm7
end;
{$else}
function Overwrite(Offset: LongWord): Pointer; assembler; nostackframe;
asm
  subq $40,%rsp
  call *OldRelocate(%rip)
  addq $40,%rsp
  xorps %xmm0,%xmm0
  xorps %xmm1,%xmm1
  xorps %xmm2,%xmm2
  xorps %xmm3,%xmm3
  xorps %xmm4,%xmm4
  xorps %xmm5,%xmm5
end;
{$endif}

procedure Check(const What: string; Got, Wanted: Double);
begin
  if Got = Wanted then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What, ' is ', Got:0:2, ', not ', Wanted:0:2);
end;

procedure Store(A, B: Double); noinline;
begin
  Kept := A;
  Doubled := B * 2;
end;

begin
  Kept := 1;
  OldRelocate := Relocate;
  if OldRelocate = nil then
  begin
    WriteLn('wrong: the program has no lookup for thread variables');
    Halt(1);
  end;
  Relocate := @Overwrite;
  Store(3, 4);
  Relocate := OldRelocate;
  Check('the first value', Kept, 3);
  Check('the second value', Doubled, 8);
  if Failures > 0 then
    Halt(1);
  WriteLn('ssethread ok');
end.
