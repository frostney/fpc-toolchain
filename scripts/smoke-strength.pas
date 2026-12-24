{ %OPT=-O3 }
{ smoke-strength.pas: the smoke row <target>:strength (SMOKE_STRENGTH in toolchain.conf), compiled with the options of
  its first line. Loop strength reduction (from -O3) replaces I * M, A[I] and, on x86_64, A[X + I] in a for loop by a
  value that steps with the counter. It evaluated the start value of the loop twice (checks 1 to 9, patch 0172, issue
  79). It also dropped range and overflow checks, and reported overflows of values the loop never uses (checks 10 to 20,
  patch 0173, issue 80), and went on with the old value of a factor that the loop or its bound changes (checks 21 to 32,
  patch 0174, issue 83; the factor in check 29 does not change). Prints "strength ok". }
{$mode objfpc}{$R-}{$Q-}
program strength;

uses
  SysUtils;

type
  TItem = packed record
    A, B, C: LongInt;
  end;

  TNumbers = array[0..9] of LongInt;

const
  { nine of them fit the counter's type, twelve do not }
  Ninth = High(SizeInt) div 9;

var
  Calls: Integer;
  Trace: string;
  Items: array[0..9] of TItem;
  Numbers: TNumbers;
  Squares: array[0..5] of LongInt = (0, 1, 4, 9, 16, 25);
  Factor: LongInt;

threadvar
  ThreadFactor: LongInt;

procedure Check(AActual, AExpected: Int64; ACode: Integer);
begin
  if AActual <> AExpected then
    begin
      WriteLn('strength FAIL: ', ACode, ', got ', AActual, ', expected ', AExpected);
      Halt(ACode);
    end;
end;

procedure MissingError(ACode: Integer);
begin
  WriteLn('strength FAIL: ', ACode, ', no error');
  Halt(ACode);
end;

function Next(AName: Char): LongInt; noinline;
begin
  Inc(Calls);
  Trace := Trace + AName;
  Result := Calls;
end;

function Same(AValue: LongInt): LongInt; noinline;
begin
  Result := AValue;
end;

function ByVariable(ALast, AFactor: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := Next('a') to ALast do
    Result := Result + Same(I * AFactor);
end;

{ two products share the start value }
function ByConstants(ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := Next('a') to ALast do
    Result := Result + Same(I * 100) + Same(I * 7);
end;

{ with a continue the product steps before the body }
function WithContinue(ALast, AFactor: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := Next('a') to ALast do
    begin
      if Same(I) = 2 then
        continue;
      Result := Result + Same(I * AFactor);
    end;
end;

function Down(AFactor: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 4 - Next('a') downto Next('b') - 1 do
    Result := Result + Same(I * AFactor);
end;

function SameWide(AValue: Int64): Int64; noinline;
begin
  Result := AValue;
end;

{$R+}
function Sum(AFirst, ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := AFirst to ALast do
    Result := Result + Items[I].A;
end;

procedure Fill(AFirst, ALast: LongInt); noinline;
var
  I: LongInt;
begin
  for I := AFirst downto ALast do
    Items[I].A := I;
end;

{$R-}{$Q+}
function Last(AFirst, ALast, AFactor: SizeInt): Int64; noinline;
var
  I: SizeInt;
begin
  Result := 0;
  for I := AFirst to ALast do
    Result := SameWide(I * AFactor);
end;

function SumFrom(AOffset, ALast: SizeInt): Int64; noinline;
var
  I: SizeInt;
begin
  Result := 0;
  for I := 1 to ALast do
    Result := Result + Numbers[AOffset + I];
end;

{ with a continue the product steps before the body and starts one step early }
function LastStepped(AFirst, ALast, AFactor: SizeInt): Int64; noinline;
var
  I: SizeInt;
begin
  Result := 0;
  for I := AFirst to ALast do
    begin
      if SameWide(I) = 0 then
        continue;
      Result := SameWide(I * AFactor);
    end;
end;

{$Q-}
function Wrapping(AFirst, ALast, AFactor: SizeInt): Int64; noinline;
var
  I: SizeInt;
begin
  Result := 0;
  for I := AFirst downto ALast do
    Result := SameWide(I * AFactor);
{$Q+}
end;
{$Q-}

procedure Bump; noinline;
begin
  Inc(Factor);
  Inc(ThreadFactor);
  Inc(Numbers[2]);
end;

function BoundOf(AValue: LongInt): LongInt; noinline;
begin
  Factor := 10;
  Result := AValue;
end;

function GlobalFactor(ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to ALast do
    begin
      Result := Result * 1000 + Same(I * Factor);
      Bump;
    end;
end;

function ThreadvarFactor(ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to ALast do
    begin
      Result := Result * 1000 + Same(I * ThreadFactor);
      Bump;
    end;
end;

function NestedFactor(ALast: LongInt): Int64; noinline;
var
  I, M: LongInt;

  procedure Next;
  begin
    Inc(M);
  end;

begin
  M := 7;
  Result := 0;
  for I := 1 to ALast do
    begin
      Result := Result * 1000 + Same(I * M);
      Next;
    end;
end;

function ReferenceFactor(var AFactor: LongInt; ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to ALast do
    begin
      Result := Result * 1000 + Same(I * AFactor);
      Factor := Factor + 1;
    end;
end;

function BoundChangesFactor: Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to BoundOf(3) do
    Result := Result * 1000 + Same(I * Factor);
end;

function ElementFactor(ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to ALast do
    begin
      Result := Result * 1000 + Same(I * Numbers[2]);
      Numbers[2] := Numbers[2] + 1;
    end;
end;

function LocalElementFactor(AIndex, ALast: LongInt): Int64; noinline;
var
  I: LongInt;
  Local: TNumbers;
begin
  Local := Numbers;
  Result := 0;
  for I := 1 to ALast do
    begin
      Result := Result * 1000 + Same(I * Local[AIndex]);
      Local[2] := Local[2] + 1;
    end;
end;

function DynamicElementFactor(ALast: LongInt): Int64; noinline;
var
  I: LongInt;
  First, Second: array of LongInt;
begin
  SetLength(First, 3);
  First[2] := 7;
  Second := First;
  Result := 0;
  for I := 1 to ALast do
    begin
      Result := Result * 1000 + Same(I * First[2]);
      Second[2] := Second[2] + 1;
    end;
end;

{ increments its argument and returns the bound 3 }
function Grow(var AValue: LongInt): LongInt; noinline;
begin
  Inc(AValue);
  Result := 3;
end;

function BoundChangesParameter(AFactor: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to Grow(AFactor) do
    Result := Result * 1000 + Same(I * AFactor);
end;

{ the bound of the inner loop changes the factor of both }
function InnerBoundChangesFactor(AFactor, ALast: LongInt): Int64; noinline;
var
  I, J: LongInt;
begin
  Result := 0;
  for I := 1 to ALast do
    begin
      Result := Result * 1000 + Same(I * AFactor);
      for J := 3 to Grow(AFactor) do
        Result := Result * 1000 + Same(J * AFactor) + Same(J * 5);
    end;
end;

function BoundChangesOffset(AOffset: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to Grow(AOffset) do
    Result := Result * 1000 + Same(Squares[AOffset + I]);
end;

{ still reduced }
function LocalFactor(AFactor, ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to ALast do
    begin
      Result := Result * 1000 + Same(I * AFactor);
      Bump;
    end;
end;

begin
  Check(ByVariable(3, 7), 42, 1);
  Check(Calls, 1, 2);
  Calls := 0;
  Check(ByConstants(3), 642, 3);
  Check(Calls, 1, 4);
  Calls := 0;
  Check(WithContinue(3, 7), 28, 5);
  Check(Calls, 1, 6);
  Calls := 0;
  Trace := '';
  Check(Down(7), 42, 7);
  Check(Calls, 2, 8);
  if Trace <> 'ab' then
    begin
      WriteLn('strength FAIL: 9, order ', Trace);
      Halt(9);
    end;
  Fill(9, 0);
  Check(Sum(0, 9), 45, 10);
  Check(Sum(12, 3), 0, 11);
  try
    Sum(5, 10);
    MissingError(12);
  except
    on ERangeError do ;
  end;
  try
    Fill(3, -1);
    MissingError(13);
  except
    on ERangeError do ;
  end;
  Check(Last(1, 9, Ninth), 9 * Ninth, 14);
  Check(Last(5, 1, 4 * Ninth), 0, 15);
  try
    Last(1, 3, 4 * Ninth);
    MissingError(16);
  except
    on EIntOverflow do ;
  end;
  Check(LastStepped(-9, -9, Ninth), -9 * Ninth, 17);
  Check(Wrapping(5, 3, 4 * Ninth), SizeInt(SizeUInt(Ninth) * 12), 18);
  try
    SumFrom(High(SizeInt) - 1, 3);
    MissingError(19);
  except
    on EIntOverflow do ;
  end;
  Check(SumFrom(High(SizeInt), 0), 0, 20);
  Factor := 7;
  Check(GlobalFactor(3), 7016027, 21);
  ThreadFactor := 7;
  Check(ThreadvarFactor(3), 7016027, 22);
  Check(NestedFactor(3), 7016027, 23);
  Factor := 7;
  Check(ReferenceFactor(Factor, 3), 7016027, 24);
  Factor := 7;
  Check(BoundChangesFactor, 10020030, 25);
  Numbers[2] := 7;
  Check(ElementFactor(3), 7016027, 26);
  Numbers[2] := 7;
  Check(LocalElementFactor(2, 3), 7016027, 27);
  Check(DynamicElementFactor(3), 7016027, 28);
  Check(LocalFactor(7, 3), 7014021, 29);
  Check(BoundChangesParameter(7), 8016024, 30);
  Check(InnerBoundChangesFactor(7, 2), 7039016042, 31);
  Check(BoundChangesOffset(1), 9016025, 32);
  WriteLn('strength ok');
end.
