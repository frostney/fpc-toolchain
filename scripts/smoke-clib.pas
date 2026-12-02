{ %OPT=-Xe }
{ smoke-clib.pas: the smoke row <target>:clib (SMOKE_CLIB in toolchain.conf), compiled with the options of its first
  line. A wasm32-wasip1 program linked by the shipped wasm-ld (-Xe) against the shipped wasi-libc and compiler-rt
  builtins: the RTL unit wasilibc (patch 0151) names them with $linklib, the external linker passes them on (patch
  0150), and the fpc.cfg the installer writes finds them (-Fl). It calls C functions of the sysroot: string
  functions, qsort with a Pascal callback, vsnprintf with a double (compiler-rt's long double helpers), and the
  malloc family, which wasilibc puts on the FPC heap. Every block lies above __heap_base, the static data and the
  stack, which wasm-ld puts in another order than FPC's internal linker (patches 0148 and 0149); C and Pascal
  blocks allocated in turn do not overlap, and the static data stays as it was. An allocation the heap cannot
  satisfy returns nil with errno ENOMEM instead of stopping the program; the $M maximum caps linear memory at 32
  MiB (wasm-ld --max-memory) so that allocation fails for certain. The program ends with "clib ok", written
  without a newline to C's buffered stdout, which only wasilibc's flush at the end of the program writes out. }
{$mode objfpc}
{$M 1048576,0,33554432}
program clib;

uses
  wasilibc;

type
  size_t = PtrUInt;
  TCompare = function(A, B: Pointer): LongInt; cdecl;

function strlen(S: PChar): size_t; cdecl; external name 'strlen';
function strcmp(A, B: PChar): LongInt; cdecl; external name 'strcmp';
function strdup(S: PChar): PChar; cdecl; external name 'strdup';
function vsnprintf(Buf: PChar; N: size_t; Fmt: PChar; Args: Pointer): LongInt; cdecl; external name 'vsnprintf';
procedure qsort(Base: Pointer; N, Size: size_t; Cmp: TCompare); cdecl; external name 'qsort';
function malloc(N: size_t): Pointer; cdecl; external name 'malloc';
function calloc(N, Size: size_t): Pointer; cdecl; external name 'calloc';
function realloc(P: Pointer; N: size_t): Pointer; cdecl; external name 'realloc';
function posix_memalign(MemPtr: PPointer; Align, Size: size_t): LongInt; cdecl; external name 'posix_memalign';
procedure free(P: Pointer); cdecl; external name 'free';
function fputs(S: PChar; F: Pointer): LongInt; cdecl; external name 'fputs';

var
  errno: LongInt; external name 'errno';
  HeapBase: Byte; external name '__heap_base';
  c_stdout: Pointer; external name 'stdout';

const
  ENOMEM = 48;
  Blocks = 400;
  { a constant the heap would overwrite if it started inside the data }
  Marker: array[0..7] of AnsiChar = 'clibdata';

var
  Failures: Integer = 0;

procedure Check(Ok: Boolean; const What: AnsiString);
begin
  if not Ok then
  begin
    WriteLn('clib FAIL: ', What);
    Inc(Failures);
  end;
end;

function CompareInts(A, B: Pointer): LongInt; cdecl;
begin
  Result := PLongInt(A)^ - PLongInt(B)^;
end;

procedure TestStrings;
var
  P: PChar;
begin
  Check(strlen('hello, wasm') = 11, 'strlen');
  P := strdup('from the FPC heap');
  Check((P <> nil) and (strcmp(P, 'from the FPC heap') = 0), 'strdup');
  free(P);
end;

procedure TestQsort;
var
  A: array[0..7] of LongInt = (5, 3, 8, 1, 7, 2, 6, 4);
  I: Integer;
begin
  qsort(@A[0], Length(A), SizeOf(LongInt), @CompareInts);
  for I := 0 to High(A) do
    Check(A[I] = I + 1, 'qsort');
end;

procedure TestFormat;
type
  { wasm32's C va_list: the arguments in memory, each at its own alignment }
  TArgs = record
    I: LongInt;
    Pad: LongInt;
    D: Double;
  end;
var
  Args: TArgs;
  Buf: array[0..63] of AnsiChar;
begin
  Args.I := 42;
  Args.Pad := 0;
  Args.D := 2.5;
  Check((vsnprintf(@Buf[0], SizeOf(Buf), '%d %.3f', @Args) = 8) and (strcmp(@Buf[0], '42 2.500') = 0),
    'vsnprintf: ' + PChar(@Buf[0]));
end;

{ the heap starts above the static data and the stack, whichever comes first }
procedure TestHeapPlace;
var
  P, Q: Pointer;
begin
  P := GetMem(16);
  Q := malloc(16);
  Check((PtrUInt(P) >= PtrUInt(@HeapBase)) and (PtrUInt(Q) >= PtrUInt(@HeapBase)), 'heap below __heap_base');
  Check((PtrUInt(P) > PtrUInt(@Marker)) and (PtrUInt(Q) > PtrUInt(@Marker)), 'heap inside the static data');
  Check((PtrUInt(P) >= PtrUInt(StackTop)) and (PtrUInt(Q) >= PtrUInt(StackTop)), 'heap inside the stack');
  FreeMem(P);
  free(Q);
end;

{ C and Pascal blocks in turn, each filled with its own byte: no block may overwrite another }
procedure TestHeapsShare;
var
  P: array[0..Blocks - 1] of PByte;
  Size: array[0..Blocks - 1] of size_t;
  I, J: Integer;
  Ok: Boolean;
begin
  for I := 0 to Blocks - 1 do
  begin
    Size[I] := 1 + (I * 7919) mod 3000;
    if Odd(I) then
      P[I] := malloc(Size[I])
    else
      P[I] := GetMem(Size[I]);
    Check(P[I] <> nil, 'allocation');
    if Odd(I) then
      Check(PtrUInt(P[I]) mod 16 = 0, 'malloc alignment');
    FillChar(P[I]^, Size[I], Byte(I));
  end;
  Ok := True;
  for I := 0 to Blocks - 1 do
    for J := 0 to Size[I] - 1 do
      if P[I][J] <> Byte(I) then
        Ok := False;
  Check(Ok, 'C and Pascal blocks overlap');
  for I := 0 to Blocks - 1 do
    if Odd(I) then
      free(P[I])
    else
      FreeMem(P[I]);
  Check(Marker = 'clibdata', 'static data overwritten');
end;

procedure TestMallocFamily;
var
  P, Q: PByte;
  I: Integer;
begin
  P := calloc(100, 10);
  Check(P <> nil, 'calloc');
  for I := 0 to 999 do
    if P[I] <> 0 then
    begin
      Check(False, 'calloc zeroes');
      Break;
    end;
  for I := 0 to 999 do
    P[I] := Byte(I);
  Q := realloc(P, 5000);
  Check(Q <> nil, 'realloc');
  for I := 0 to 999 do
    if Q[I] <> Byte(I) then
    begin
      Check(False, 'realloc keeps the contents');
      Break;
    end;
  P := realloc(Q, 100);
  Check((P = Q) and (P[99] = 99), 'realloc shrinks in place');
  { as wasi-libc's dlmalloc: a live block, not nil, which C code may take for a failure }
  Q := realloc(P, 0);
  Check(Q = P, 'realloc to 0 keeps the block');
  free(Q);
  Check(posix_memalign(@P, 64, 100) = 0, 'posix_memalign');
  Check(PtrUInt(P) mod 64 = 0, 'posix_memalign alignment');
  free(P);
  errno := 0;
  { 16 * $10000001 wraps to 16 bytes }
  Check(calloc($10000001, 16) = nil, 'calloc overflow');
  Check(errno = ENOMEM, 'calloc overflow errno');
  errno := 0;
  { more than the 32 MiB of linear memory that the $M maximum allows: nil, not runtime error 203 }
  Check(malloc(64 * 1024 * 1024) = nil, 'malloc beyond memory');
  Check(errno = ENOMEM, 'malloc beyond memory errno');
  P := malloc(1000);
  Check(P <> nil, 'malloc after a failed one');
  free(P);
end;

begin
  TestStrings;
  TestQsort;
  TestFormat;
  TestHeapPlace;
  TestHeapsShare;
  TestMallocFamily;
  if Failures <> 0 then
    Halt(1);
  { no newline: only the flush at the end of the program writes it }
  fputs('clib ok', c_stdout);
end.
