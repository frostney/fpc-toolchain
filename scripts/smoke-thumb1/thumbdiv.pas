{ thumbdiv.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). div, mod and Abs, also with
  overflow checks. In Thumb-2 code for a processor whose Thumb code has a divide instruction, such as ARMv7-R and
  ARMv7-M, mod evaluated each operand two or more times unless the divisor is a power of 2, a division by 0 gave 0, and
  with $Q+ a quotient that fits was reported as an overflow after a comparison (patch 0392, issue #262). Abs with $Q+
  reported one too, as ARM code and as Thumb-2 code (patch 0393, issue #262).
  Prints "thumbdiv ok", or what went wrong and exits with 1. }
{$mode objfpc}
program thumbdiv;

uses
  SysUtils;

type
  { a divisor of this type made the division one without a sign (patch 0391, issue #269) }
  TPositive = 8..100000;

var
  Bad: LongInt = 0;
  Calls: LongInt = 0;
  Number: LongInt = 100;

procedure Check(const What: ShortString; Got, Want: LongInt);
begin
  if Got <> Want then
  begin
    WriteLn(What, ' gives ', Got, ', not ', Want);
    Inc(Bad);
  end;
end;

function Next: LongInt; noinline;
begin
  Inc(Number, 7);
  Inc(Calls);
  Result := Number;
end;

function NextWord: LongWord; noinline;
begin
  Result := LongWord(Next);
end;

function Ten: LongInt; noinline;
begin
  Inc(Calls);
  Result := 10;
end;

function Quotient(A, B: LongInt): LongInt; noinline;
begin
  Result := A div B;
end;

function Remainder(A, B: LongInt): LongInt; noinline;
begin
  Result := A mod B;
end;

function QuotientOfWords(A, B: LongWord): LongWord; noinline;
begin
  Result := A div B;
end;

{ div and mod after a comparison that sets the overflow flag for some numbers }
{$push}{$Q+}
function CheckedQuotient(A, B, C: LongInt): LongInt; noinline;
begin
  Result := 0;
  if C > Low(LongInt) then
    Result := A div B;
end;

function CheckedRemainder(A, B, C: LongInt): LongInt; noinline;
begin
  Result := 0;
  if C > Low(LongInt) then
    Result := A mod B;
end;

function CheckedTenth(A: LongInt): LongInt; noinline;
begin
  Result := 0;
  if A > Low(LongInt) then
    Result := A div 10;
end;

function CheckedNegative(A: LongInt): LongInt; noinline;
begin
  Result := 0;
  if A > Low(LongInt) then
    Result := A div -1;
end;

function CheckedAbs(A, C: LongInt): LongInt; noinline;
begin
  Result := 0;
  if C > Low(LongInt) then
    Result := Abs(A);
end;
{$pop}

{ smaller code has its own way to calculate the remainder of a division by a power of 2 }
{$push}{$optimization size}
function SmallEighth(A: LongInt): LongInt; noinline;
begin
  Result := A mod 8;
end;

function SmallTypedEighth(A: LongInt): LongInt; noinline;
begin
  Result := A mod TPositive(8);
end;

function SmallTypedQuotient(A: LongInt): LongInt; noinline;
begin
  Result := A div Low(TPositive);
end;

function SmallHalf: LongInt; noinline;
begin
  Result := Next mod 2;
end;
{$pop}

{ the optimizer knows that the divisor is 0, and must not remove the error with the division }
{$push}{$optimization level4}
function KnownZero(A: LongInt): LongInt; noinline;
var
  B: LongInt;
begin
  B := 0;
  Result := A mod B;
end;
{$pop}

procedure Operands;
begin
  Calls := 0;
  Check('Next mod 10', Next mod 10, 7);
  Check('the calls of Next mod 10', Calls, 1);
  Calls := 0;
  Check('Next mod Ten', Next mod Ten, 4);
  Check('the calls of Next mod Ten', Calls, 2);
  Calls := 0;
  Check('NextWord mod 10', NextWord mod 10, 1);
  Check('the calls of NextWord mod 10', Calls, 1);
  Calls := 0;
  Check('Next mod 8', Next mod 8, 0);
  Check('the calls of Next mod 8', Calls, 1);
  Calls := 0;
  Check('Next mod 1', Next mod 1, 0);
  Check('the calls of Next mod 1', Calls, 1);
  Calls := 0;
  Check('Next mod -1', Next mod -1, 0);
  Check('the calls of Next mod -1', Calls, 1);
  Calls := 0;
  Check('Next mod 2 in small code', SmallHalf, 1);
  Check('the calls of Next mod 2 in small code', Calls, 1);
end;

procedure Values;
begin
  Check('-7 div 2', Quotient(-7, 2), -3);
  Check('-7 mod 2', Remainder(-7, 2), -1);
  Check('7 mod -3', Remainder(7, -3), 1);
  Check('Low(LongInt) mod -1', CheckedRemainder(Low(LongInt), -1, 0), 0);
  Check('-7 mod 8', Remainder(-7, 8), -7);
  Check('-7 mod 8 in small code', SmallEighth(-7), -7);
  Check('-7 mod a typed 8 in small code', SmallTypedEighth(-7), -7);
  Check('-20 div a typed 8 in small code', SmallTypedQuotient(-20), -2);
  Check('a checked div', CheckedQuotient(100, 7, 5), 14);
  Check('a checked mod', CheckedRemainder(100, 7, 5), 2);
  Check('a checked div of a negative number', CheckedQuotient(-100, 7, -5), -14);
  Check('a checked div by 10', CheckedTenth(123), 12);
  Check('a checked div by -1', CheckedNegative(123), -123);
  Check('a checked Abs of a positive number', CheckedAbs(5, 5), 5);
  Check('a checked Abs of a negative number', CheckedAbs(-5, 5), 5);
  Check('a checked Abs of 0', CheckedAbs(0, 1), 0);
end;

{ What is 1 for a division by 0 and 2 for an overflow }
procedure Raises(What: LongInt);
var
  Got: LongInt;
begin
  Got := 0;
  try
    case What of
      1: Check('5 div 0', Quotient(5, 0), 0);
      2: Check('5 mod 0', Remainder(5, 0), 0);
      3: Check('5 div 0 of longwords', LongInt(QuotientOfWords(5, 0)), 0);
      4: Check('5 mod a 0 that the compiler knows', KnownZero(5), 0);
      5: Check('Abs(Low(LongInt))', CheckedAbs(Low(LongInt), 0), 0);
      6: Check('Low(LongInt) div -1', CheckedQuotient(Low(LongInt), -1, 0), 0);
    end;
  except
    on EDivByZero do
      Got := 1;
    on EIntOverflow do
      Got := 2;
  end;
  if What >= 5 then
    Check('the exception of Abs(Low(LongInt)) or Low(LongInt) div -1', Got, 2)
  else
    Check('the exception of a division by 0', Got, 1);
end;

var
  I: LongInt;
begin
  try
    Operands;
    Values;
    for I := 1 to 5 do
      Raises(I);
{$ifdef CPUARMV7R}
    { the divide instruction of Thumb code is followed by a check, a call of the run-time library is not }
    Raises(6);
{$endif CPUARMV7R}
  except
    on E: Exception do
    begin
      WriteLn('raises ', E.ClassName);
      Inc(Bad);
    end;
  end;
  if Bad > 0 then
    Halt(1);
  WriteLn('thumbdiv ok');
end.
