{ %OPT=-O4 -Xe }
{ smoke-wasmgoto.pas: the smoke row <target>:wasmgoto (SMOKE_WASMGOTO in toolchain.conf), compiled with the options
  of its first line. Exercises wasm32 selective goto lowering and br_table in procedures with labels (patch 0155):
  forward-only goto cascade (0 backward targets), single backward loop with br_table and goto into a case arm
  (1 backward target), multi-backward irreducible control flow with br_table and nested loops (>= 2 backward targets),
  a prefix jump crossing a backward loop target, try..except/try..finally around goto, and goto+br_table inside a try
  block, ending with "wasmgoto ok". }
{$mode objfpc}
{$H+}
{$GOTO ON}
program wasmgoto;

uses
  SysUtils;

var
  Failures: Integer = 0;

procedure Check(Got, Expected: LongInt; const What: string);
begin
  if Got <> Expected then
  begin
    WriteLn('wasmgoto FAIL ', What, ': got ', Got, ' expected ', Expected);
    Inc(Failures);
  end;
end;

{ 1. Forward-only gotos (0 backward targets -> forward block cascade) with br_table }
function TestForwardCascade(X: LongInt): LongInt;
label LMid, LEnd;
begin
  Result := 0;
  if X < 0 then
    goto LEnd;
  case X of
    0: Result := 10;
    1: begin Result := 20; goto LMid; end;
    2: Result := 30;
    3: Result := 40;
    4: begin Result := 50; goto LEnd; end;
    5: Result := 60;
  else
    Result := 99;
  end;
  Result := Result + 1;
LMid:
  Result := Result + 100;
LEnd:
  Result := Result + 1000;
end;

{ 2. Single backward loop (1 backward target -> direct loop) with br_table + goto into case arm + bailout }
function TestSingleLoopCaseAndGoto(N: LongInt): LongInt;
label LSharedArm, LBail;
var
  I, Op: LongInt;
begin
  Result := 0;
  I := 0;
  while I < N do
  begin
    Op := I mod 6;
    case Op of
      0: Result := Result + 1;
      1: goto LSharedArm;
      2: begin
           Result := Result + 2;
         LSharedArm:
           Result := Result + 10;
         end;
      3: begin
           if Result > 50 then
             goto LBail;
           Result := Result + 3;
         end;
      4: begin
           Inc(I);
           Continue;
         end;
      5: Result := Result + 5;
    end;
    Inc(I);
  end;
  Exit;
LBail:
  Result := Result + 10000;
end;

{ 3. Multiple backward targets (>= 2 -> general br_table state machine) + br_table + nested loop }
function TestMultiBackwardSM(N: LongInt): LongInt;
label LTop, LSecond, LDone;
var
  I, J, Step: LongInt;
begin
  Result := 0;
  I := 0;
  Step := 0;
LTop:
  Inc(Step);
  if Step > N then
    goto LDone;
  for J := 1 to 3 do
    Result := Result + J;
LSecond:
  Inc(I);
  case I mod 5 of
    0: begin Result := Result + 1; goto LTop; end;
    1: begin Result := Result + 2; goto LSecond; end;
    2: Result := Result + 4;
    3: Result := Result + 8;
    4: begin
         Result := Result + 16;
         if I < 12 then
           goto LTop
         else
           goto LDone;
       end;
  end;
  if I < 20 then
    goto LSecond;
LDone:
  Result := Result + Step * 100;
end;

{ 4. Prefix jump crossing a single backward loop target (falls back to general state machine) }
function TestPrefixCrossesLoop(Skip: Boolean; N: LongInt): LongInt;
label LLoop, LAfter;
var
  I: LongInt;
begin
  Result := 0;
  if Skip then
    goto LAfter;
  I := 0;
LLoop:
  Result := Result + I;
  Inc(I);
  if I < N then
    goto LLoop;
LAfter:
  Result := Result + 7;
end;

{ 5. Goto around try..except and try..finally with br_table }
function TestTryAndGoto(Mode: LongInt): LongInt;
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
        1: raise Exception.Create('boom1');
        2: if Tries = 1 then
             raise Exception.Create('boom2')
           else
             Result := Result + 20;
        3: Result := Result + 30;
        4: Result := Result + 40;
      end;
    finally
      Result := Result + 1;
    end;
  except
    on E: Exception do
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

{ 6. Goto + br_table inside a try block }
function TestGotoInsideTry(X: LongInt): LongInt;
label LInner, LDoneTry;
begin
  Result := 0;
  try
    case X of
      0: goto LInner;
      1: raise Exception.Create('err');
      2: Result := 20;
      3: goto LDoneTry;
      4: Result := 40;
    end;
    Result := Result + 5;
  LInner:
    Result := Result + 42;
  LDoneTry:
    Result := Result + 100;
  except
    Result := 99;
  end;
end;

{ 7. CR-1 regression: outer while with goto target wrapping try..except with inner goto + Break }
function TestOuterLoopTryInnerGotoBreak(N: LongInt): LongInt;
label LOuterSkip;
var
  I: LongInt;
begin
  Result := 0;
  I := 0;
  while I < N do
  begin
    Inc(I);
    if I = 2 then
      goto LOuterSkip;
    try
      case I mod 5 of
        0: Result := Result + 100;
        1: Result := Result + 10;
        2: Result := Result + 20;
        3: begin
             Result := Result + 30;
             Break;
           end;
        4: raise Exception.Create('unused');
      end;
    except
      Result := Result + 9999;
    end;
    Result := Result + 1;
  LOuterSkip:
    Result := Result + 2;
  end;
end;

{ 8. CR-1 regression with inner goto label inside try..except AND Break to flattened outer while }
function TestInnerTryGotoAndBreak(N: LongInt): LongInt;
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

begin
  Check(TestForwardCascade(-1), 1000, 'fwd(-1)');
  Check(TestForwardCascade(0), 1111, 'fwd(0)');
  Check(TestForwardCascade(1), 1120, 'fwd(1)');
  Check(TestForwardCascade(4), 1050, 'fwd(4)');
  Check(TestForwardCascade(9), 1200, 'fwd(9)');
  Check(TestSingleLoopCaseAndGoto(20), 10054, 'loop(20)');
  Check(TestSingleLoopCaseAndGoto(5), 26, 'loop(5)');
  Check(TestMultiBackwardSM(5), 622, 'multi(5)');
  Check(TestPrefixCrossesLoop(True, 5), 7, 'cross(T)');
  Check(TestPrefixCrossesLoop(False, 5), 17, 'cross(F)');
  Check(TestTryAndGoto(0), 11011, 'try(0)');
  Check(TestTryAndGoto(1), 10101, 'try(1)');
  Check(TestTryAndGoto(2), 21122, 'try(2)');
  Check(TestGotoInsideTry(0), 142, 'tryin(0)');
  Check(TestGotoInsideTry(1), 99, 'tryin(1)');
  Check(TestGotoInsideTry(2), 167, 'tryin(2)');
  Check(TestGotoInsideTry(3), 100, 'tryin(3)');
  Check(TestOuterLoopTryInnerGotoBreak(5), 45, 'outer-try-break(5)');
  Check(TestInnerTryGotoAndBreak(5), 22, 'inner-try-goto-break(5)');
  if Failures <> 0 then
    Halt(1);
  WriteLn('wasmgoto ok');
end.
