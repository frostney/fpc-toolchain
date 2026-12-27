{ checks.inc: the body of each unit in this directory, which differ in their optimization level only }
{ The switches that -O1 to -O4 set on each processor. LEVEL1 to LEVEL4 as a directive sets only that name and none of
  the level's optimizations, and a directive takes one name. }
{$if FPC_FULLVERSION >= 30301}{$define TRUNK}{$endif}
{$ifdef O1}
  {$optimization LEVEL1}
  {$optimization PEEPHOLE}
{$endif}
{$ifdef O2}
  {$optimization REGVAR}
  {$optimization CSE}
  {$ifndef cpusparc}{$optimization STACKFRAME}{$endif}
  {$ifndef cpumips}
    {$optimization LEVEL2}
    {$optimization REMOVEEMPTYPROCS}
    {$optimization TAILREC}
    {$ifdef TRUNK}
      {$optimization UNUSEDPARA}
      {$ifndef cpum68k}{$optimization CONSTS}{$endif}
    {$endif}
  {$endif}
{$endif}
{$ifdef O3}
  {$if not defined(cpumips) or not defined(TRUNK)}{$optimization LOOPUNROLL}{$endif}
  {$ifndef cpumips}
    {$optimization LEVEL3}
    {$optimization CONSTPROP}
    {$optimization DFA}
    {$ifdef TRUNK}
      {$optimization STRENGTH}
      {$optimization USELOADMODIFYSTORE}
      {$optimization FORLOOP}
    {$endif}
  {$endif}
{$endif}
{$ifdef O4}
  {$optimization LEVEL4}
  {$optimization ORDERFIELDS}
  {$optimization DEADVALUES}
  {$optimization FASTMATH}
  {$ifdef cpui386}{$optimization USEEBP}{$endif}
  {$ifdef cpux86_64}
    {$optimization USERBP}
    {$ifdef TRUNK}{$optimization SLP}{$endif}
  {$endif}
{$endif}
{$macro on}
{$if defined(cpui386) or defined(cpux86_64)}{$define X86}{$asmmode att}{$endif}
{$optimization noautoinline}
{$warn 5033 off} { a function that leaves its result alone is one of the checks }

interface

{ the number of routines that returned another address than their caller gave them, each written to the output }
function Check(const Level: string): LongInt;

implementation

uses
  SysUtils;

type
  TBig = record
    A, B, C: Int64;
  end;
  { not a size that any of these conventions returns in registers }
  TOdd = packed record
    A, B: Int64;
    C: Byte;
  end;
  TName = string[31];
  TBytes = set of Byte;

const
  Input = 5;

var
  Seen: Int64;

{ as the last call of a routine, leaves another value in the register of a result }
function Note(X: Int64): Int64;
begin
  Seen := Seen * 3 + X;
  Result := Seen;
end;

function Triple(X: Int64): TBig;
begin
  Result.A := X;
  Result.B := X + 1;
  Result.C := X + 2;
  Note(X);
end;

{$ifdef cpui386}
{ calls F with First and Second on the stack, whichever side takes them off again, and returns eax }
function CallRoutine(F: CodePointer; First, Second: Pointer): Pointer; assembler; nostackframe; register;
asm
  pushl %ebx
  movl %esp, %ebx
  andl $-16, %esp
  subl $8, %esp
  pushl %ecx
  pushl %edx
  call *%eax
  movl %ebx, %esp
  popl %ebx
end;
{$endif}
{$ifdef cpusparc}
{ calls F, which finds First behind the caller's registers, and returns the first return register }
function CallRoutine(F: CodePointer; First, Second: Pointer): Pointer; assembler; nostackframe;
asm
  save %sp, -96, %sp
  st %i1, [%sp+64]
  mov %i2, %o0
  jmpl %i0, %o7
  nop
  .long 24 { read by callers that check the size of the result, never run }
  mov %o0, %i0
  ret
  restore
end;
{$endif}

{$ifdef cpum68k}
var
  { a record's address comes in a1, that of another result on the stack in front of the parameters }
  IsRecord: Boolean = True;

{ calls F with First as the address of its result and returns a0, or nil when d0 differs }
function CallAt(F: CodePointer; First, FirstPushed, NextPushed: Pointer): Pointer; assembler;
asm
  move.l NextPushed, -(sp)
  move.l FirstPushed, -(sp)
  move.l First, a1
  move.l F, a0
  jsr (a0)
  addq.l #8, sp
  cmp.l a0, d0
  beq @Same
  suba.l a0, a0
@Same:
  move.l a0, d0
end;

function CallRoutine(F: CodePointer; First, Second: Pointer): Pointer;
begin
  if IsRecord then
    Result := CallAt(F, First, Second, nil)
  else
    Result := CallAt(F, nil, First, Second);
end;
{$endif}

{$define CONV := cdecl}    {$define TROUTINES := TRoutinesCdecl}    {$i routines.inc}
{$define CONV := cppdecl}  {$define TROUTINES := TRoutinesCppdecl}  {$i routines.inc}
{$ifdef X86}
{$define CONV := mwpascal} {$define TROUTINES := TRoutinesMwpascal} {$i routines.inc}
{$define CONV := stdcall}  {$define TROUTINES := TRoutinesStdcall}  {$i routines.inc}
{$endif}
{$ifdef cpux86_64}
{$define CONV := sysv_abi_default} {$define TROUTINES := TRoutinesSysvDefault} {$i routines.inc}
{$define CONV := sysv_abi_cdecl}   {$define TROUTINES := TRoutinesSysvCdecl}   {$i routines.inc}
{$define CONV := ms_abi_default}   {$define TROUTINES := TRoutinesMsDefault}   {$i routines.inc}
{$define CONV := ms_abi_cdecl}     {$define TROUTINES := TRoutinesMsCdecl}     {$i routines.inc}
{$define CONV := vectorcall}       {$define TROUTINES := TRoutinesVectorcall}  {$i routines.inc}
{$endif}

{$ifdef windows}
{ a safecall routine returns its error code in that register, 0 here, and its result through a last parameter }
function Safe(X: PtrInt): TBig; safecall;
begin
  Result := Triple(X);
end;
{$endif}

function Check(const Level: string): LongInt;
{$ifdef windows}
var
  Buffer: TBig;
  Code: LongInt;
{$endif}
begin
  Result := TRoutinesCdecl.Check('cdecl ' + Level) + TRoutinesCppdecl.Check('cppdecl ' + Level);
{$ifdef X86}
  Inc(Result, TRoutinesMwpascal.Check('mwpascal ' + Level) + TRoutinesStdcall.Check('stdcall ' + Level));
{$endif}
{$ifdef cpux86_64}
  Inc(Result, TRoutinesSysvDefault.Check('sysv_abi_default ' + Level) +
    TRoutinesSysvCdecl.Check('sysv_abi_cdecl ' + Level) + TRoutinesMsDefault.Check('ms_abi_default ' + Level) +
    TRoutinesMsCdecl.Check('ms_abi_cdecl ' + Level) + TRoutinesVectorcall.Check('vectorcall ' + Level));
{$endif}
{$ifdef windows}
{$ifdef cpui386}
  Code := LongInt(CallRoutine(@Safe, Pointer(Input), @Buffer));
{$else}
  Code := LongInt(PtrInt(TRoutinesStdcall.TCall(CodePointer(@Safe))(Pointer(Input), PtrInt(@Buffer))));
{$endif}
  if (Code <> 0) or (Buffer.A <> Input) then
  begin
    WriteLn('safecall ', Level, ': returned ', Code);
    Inc(Result);
  end;
{$endif}
end;

end.
