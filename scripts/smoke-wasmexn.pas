{ %OPT=-CTwasmexceptions -Xe }
{ smoke-wasmexn.pas: the smoke row <target>:wasmexn (SMOKE_WASMEXN in toolchain.conf), compiled with the options of
  its first line. A wasm32-wasip1 program built against the shipped native WebAssembly exception (exnref) units
  selected by -CTwasmexceptions in fpc.cfg (patch 0152) and linked with wasm-ld (-Xe) against wasi-libc through
  wasilibc. It checks cross-procedure raise/catch (typed on-handlers, unmatched type skipped, re-raise, and nested
  raise inside an except handler), try..finally unwinding (normal exit, Exit inside try, and exception propagation
  with managed AnsiString cleanup), __stack_pointer restoration across repeated caught exceptions in a loop — both
  with an implicit try..finally frame and in a zero-frame procedure (localsize = 0) with a bare try..except (patch
  0153) — and C library calls (strlen, malloc/free, qsort with Pascal callbacks that catch inside or raise across C
  frames), ending with "wasmexn ok" written to C's buffered stdout and flushed by wasilibc's finalization. }
{$mode objfpc}
{$H+}
{$GOTO ON}
{$ifndef FPC_WASM_EXNREF_EXCEPTIONS}
  {$error smoke-wasmexn requires -CTwasmexceptions (FPC_WASM_EXNREF_EXCEPTIONS)}
{$endif}
program wasmexn;

uses
  wasilibc, SysUtils;

type
  size_t = PtrUInt;
  EMyError = class(Exception);
  EOtherError = class(Exception);
  TCompare = function(A, B: Pointer): LongInt; cdecl;

function strlen(S: PChar): size_t; cdecl; external name 'strlen';
procedure qsort(Base: Pointer; N, Size: size_t; Cmp: TCompare); cdecl; external name 'qsort';
function malloc(N: size_t): Pointer; cdecl; external name 'malloc';
procedure free(P: Pointer); cdecl; external name 'free';
function fputs(S: PChar; F: Pointer): LongInt; cdecl; external name 'fputs';

var
  c_stdout: Pointer; external name 'stdout';
  Trace: string = '';
  ZeroCaught: Integer = 0;
  ZeroExceptSP: PtrUInt = 0;
  Failures: Integer = 0;

procedure Check(Ok: Boolean; const What: string);
begin
  if not Ok then
  begin
    WriteLn('wasmexn FAIL: ', What);
    Inc(Failures);
  end;
end;

function GetSP: PtrUInt; assembler; nostackframe;
asm
  global.get $__stack_pointer
end;

procedure RaiseDeep(Depth: Integer);
var
  LocalStr: string;
begin
  LocalStr := 'd' + IntToStr(Depth);
  if Depth > 0 then
  begin
    try
      RaiseDeep(Depth - 1);
    finally
      Trace := Trace + 'F' + IntToStr(Depth) + ';';
    end;
  end
  else
    raise EMyError.Create('boom:' + LocalStr);
end;

procedure TestCrossProcAndFinally;
var
  CaughtMsg: string;
begin
  Trace := '';
  CaughtMsg := '';
  try
    try
      RaiseDeep(3);
    except
      on E: EOtherError do
        Check(False, 'wrong handler matched');
      on E: EMyError do
      begin
        CaughtMsg := E.Message;
        Trace := Trace + 'C1;';
        raise;
      end;
    end;
  except
    on E: Exception do
      Trace := Trace + 'C2:' + E.Message + ';';
  end;
  Check(CaughtMsg = 'boom:d0', 'caught message: ' + CaughtMsg);
  Check(Trace = 'F1;F2;F3;C1;C2:boom:d0;', 'unwind trace: ' + Trace);
end;

procedure TestFinallyNormalAndExit;
var
  Hit: Integer;

  procedure NormalFinally;
  begin
    try
      Inc(Hit, 10);
    finally
      Inc(Hit, 1);
    end;
  end;

  procedure ExitFinally;
  begin
    try
      Inc(Hit, 100);
      Exit;
      Inc(Hit, 1000);
    finally
      Inc(Hit, 2);
    end;
  end;

begin
  Hit := 0;
  NormalFinally;
  ExitFinally;
  Check(Hit = 113, 'finally normal/exit: ' + IntToStr(Hit));
end;

procedure TestNestedRaise;
var
  Msg: string;
begin
  Msg := '';
  try
    try
      raise EMyError.Create('first');
    except
      on E: EMyError do
        raise EOtherError.Create('second:' + E.Message);
    end;
  except
    on E: EOtherError do
      Msg := E.Message;
  end;
  Check(Msg = 'second:first', 'nested raise: ' + Msg);
end;

procedure RaiseWithBigFrame;
var
  Buf: array[0..511] of Byte;
begin
  Buf[0] := 1;
  Buf[511] := 2;
  if Buf[0] <> Buf[511] then
    raise EMyError.Create('big-frame');
end;

{ Implicit try..finally with a managed local and no explicit try block:
  verifies unwinding through an implicit finally frame with a linear stack frame. }
procedure ImplicitFinallyPassThrough(const Prefix: string);
var
  S: string;
begin
  S := Prefix + ':pass';
  if Length(S) > 0 then
    RaiseWithBigFrame;
end;

{ Void call so ZeroFrameCatch stays localsize = 0 (no return-value temp on
  the linear stack); comparing against a baseline call outside the try checks
  the exact __stack_pointer inside ZeroFrameCatch's except handler before
  g_proc_exit runs. }
procedure RecordZeroExceptSP;
begin
  ZeroExceptSP := GetSP;
end;

{ Zero-frame catching procedure (no locals, bare try..except, localsize = 0):
  exercises patch 0153's frame_pointer_ref := base_pointer_ref path directly. }
procedure ZeroFrameCatch;
begin
  try
    RaiseWithBigFrame;
  except
    RecordZeroExceptSP;
    Inc(ZeroCaught);
  end;
end;

procedure TestStackPointerRestore;
var
  SPBefore, SPAfter, ExpectedZeroSP: PtrUInt;
  I: Integer;
begin
  SPBefore := GetSP;
  for I := 1 to 100 do
  begin
    try
      ImplicitFinallyPassThrough('iter');
    except
      on E: EMyError do ;
    end;
  end;
  SPAfter := GetSP;
  Check(SPBefore = SPAfter, 'stack pointer leaked (framed): before=' + IntToStr(SPBefore) + ' after=' + IntToStr(SPAfter));

  RecordZeroExceptSP;
  ExpectedZeroSP := ZeroExceptSP;
  ZeroCaught := 0;
  ZeroExceptSP := 0;
  SPBefore := GetSP;
  for I := 1 to 100 do
    ZeroFrameCatch;
  SPAfter := GetSP;
  Check(ZeroCaught = 100, 'zero-frame catch count: ' + IntToStr(ZeroCaught));
  Check(ZeroExceptSP = ExpectedZeroSP, 'zero-frame except SP: expected=' + IntToStr(ExpectedZeroSP) + ' got=' + IntToStr(ZeroExceptSP));
  Check(SPBefore = SPAfter, 'stack pointer leaked (zero-frame): before=' + IntToStr(SPBefore) + ' after=' + IntToStr(SPAfter));
end;

function CompareWithInternalCatch(A, B: Pointer): LongInt; cdecl;
begin
  try
    if PLongInt(A)^ = 8 then
      raise EMyError.Create('in-cb');
  except
    on E: EMyError do ;
  end;
  Result := PLongInt(A)^ - PLongInt(B)^;
end;

function CompareAndRaise(A, B: Pointer): LongInt; cdecl;
begin
  if (A <> nil) and (B <> nil) then
    raise EMyError.Create('across-c');
  Result := 0;
end;

procedure TestCLib;
var
  A: array[0..5] of LongInt = (8, 3, 1, 6, 2, 4);
  B: array[0..3] of LongInt = (4, 2, 3, 1);
  P: PByte;
  I: Integer;
  SPBefore, SPAfter: PtrUInt;
  Caught: string;
begin
  Check(strlen('exnref') = 6, 'strlen');
  P := malloc(64);
  Check(P <> nil, 'malloc');
  free(P);
  qsort(@A[0], Length(A), SizeOf(LongInt), @CompareWithInternalCatch);
  for I := 0 to High(A) - 1 do
    Check(A[I] < A[I + 1], 'qsort order');

  { Unwind across C qsort frame and verify __stack_pointer is restored at the Pascal catch site. }
  SPBefore := GetSP;
  Caught := '';
  try
    qsort(@B[0], Length(B), SizeOf(LongInt), @CompareAndRaise);
  except
    on E: EMyError do
      Caught := E.Message;
  end;
  SPAfter := GetSP;
  Check(Caught = 'across-c', 'raise across C qsort: ' + Caught);
  Check(SPBefore = SPAfter, 'stack pointer after C unwind: before=' + IntToStr(SPBefore) + ' after=' + IntToStr(SPAfter));
end;

{ Exercise native exnref try_table + a_catch operand-1 resolution inside procedures with goto and br_table
  (patch 0155), including an inner try..except with its own goto label and Break targeting a flattened outer loop. }
function GotoWithExnRefCase(Mode: LongInt): LongInt;
label LRetry, LFinish;
var
  Tries: LongInt;
  Caught, Retry: Boolean;
begin
  Result := 0;
  Tries := 0;
LRetry:
  Inc(Tries);
  Caught := False;
  Retry := False;
  try
    try
      case Mode of
        0: Result := Result + 10;
        1: raise EMyError.Create('exn1');
        2: if Tries = 1 then
             raise EMyError.Create('exn2')
           else
             Result := Result + 20;
        3: Result := Result + 30;
        4: Result := Result + 40;
      end;
    finally
      Result := Result + 1;
    end;
  except
    on E: EMyError do
    begin
      Result := Result + 100;
      Caught := True;
      if (Mode = 2) and (Tries = 1) then
        Retry := True;
    end;
  end;
  if Retry then
    goto LRetry;
  if Caught then
    goto LFinish;
  Result := Result + 1000;
LFinish:
  Result := Result + Tries * 10000;
end;

function InnerTryGotoBreakExnRef(N: LongInt): LongInt;
label LOuter, LInner;
var
  I: LongInt;
begin
  Result := 0;
  I := 0;
  while I < N do
  begin
    Inc(I);
    if I = 1 then
      goto LOuter;
    try
      if I = 2 then
        goto LInner;
      if I = 4 then
        Break;
      Result := Result + 10;
    LInner:
      Result := Result + 5;
      if I = 3 then
        Break;
    except
      Result := Result + 5000;
    end;
  LOuter:
    Result := Result + 1;
  end;
end;

procedure TestGotoWithExnRef;
begin
  Check(GotoWithExnRefCase(0) = 11011, 'goto-exnref(0)');
  Check(GotoWithExnRefCase(1) = 10101, 'goto-exnref(1)');
  Check(GotoWithExnRefCase(2) = 21122, 'goto-exnref(2)');
  Check(InnerTryGotoBreakExnRef(5) = 22, 'inner-try-goto-break-exnref(5)');
end;

begin
  TestCrossProcAndFinally;
  TestFinallyNormalAndExit;
  TestNestedRaise;
  TestStackPointerRestore;
  TestCLib;
  TestGotoWithExnRef;
  if Failures <> 0 then
    Halt(1);
  { no newline: only wasilibc's finalization flush writes it }
  fputs('wasmexn ok', c_stdout);
end.
