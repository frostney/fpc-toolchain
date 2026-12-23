{ %OPT=-O3 }
{ smoke-strength.pas: the smoke row <target>:strength (SMOKE_STRENGTH in toolchain.conf), compiled with the options of
  its first line. Loop strength reduction (from -O3) replaces I * M and A[I] in a for loop by a value that steps with
  the counter. It evaluated the start value of the loop twice (checks 1 to 9, patch 0171, issue 79). It also dropped
  range and overflow checks, and reported overflows of values the loop never uses (checks 10 to 18, patch 0172, issue
  80). Prints "strength ok". }
{$mode objfpc}
program strength;

uses
  SysUtils;

type
  TItem = packed record
    A, B, C: LongInt;
  end;

const
  { nine of them fit the counter's type, twelve do not }
  Ninth = High(SizeInt) div 9;

var
  Calls: Integer;
  Trace: string;
  Items: array[0..9] of TItem;

procedure Check(AActual, AExpected: Int64; ACode: Integer);
begin
  if AActual <> AExpected then
    begin
      WriteLn('failed: ', ACode, ', got ', AActual, ', expected ', AExpected);
      Halt(ACode);
    end;
end;

procedure MissingError(ACode: Integer);
begin
  WriteLn('failed: ', ACode, ', no error');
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
  for I := Next('a') + 3 downto Next('b') do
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
  Check(Down(7), 63, 7);
  Check(Calls, 2, 8);
  if Trace <> 'ab' then
    begin
      WriteLn('failed: 9, order ', Trace);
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
  WriteLn('strength ok');
end.
