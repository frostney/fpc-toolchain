{ %OPT=-O2 }
{ smoke-isomod.pas: the smoke row <target>:isomod (SMOKE_ISOMOD in toolchain.conf). With the mode switch isomod, which
  the modes iso and extendedpascal set, mod gives a number that is not negative. It evaluated each operand two or three
  times on every processor, so a function was called again and the result was a mixture of its values. The lowest number
  of a type gave a wrong result, and so did a left operand of a type without 0, such as Low(Int64)..-1 (patch 0391,
  issue #262). A mode switch counts only at the start of a program, so this is not in crossvalue. A divisor of a type
  such as 1..High(Int64) made the division one without a sign, also for div (patch 0391, issue #269). Where Currency
  is an Int64 scaled by 10000, mod gave numbers that were not scaled back (patch 0412, issue #272).
  Prints "isomod ok", or each wrong value and exits with 1. }
{$mode objfpc}{$modeswitch isomod}{$Q-,R-}
program isomod;

type
  PLongInt = ^LongInt;
  TPositive = 1..High(LongInt);
  TPositiveInt64 = 1..High(Int64);
  TNegative = Low(LongInt)..-1;
  TNegativeInt64 = Low(Int64)..-1;

var
  Failures: LongInt;
  Calls: LongInt;
  Number: LongInt;
  Large: Int64;
  Place: PLongInt;
  Values: array[0..1] of LongInt = (-7, 27);

procedure Check(const What: string; Got, Wanted, WantedCalls: Int64);
begin
  if (Got <> Wanted) or (Calls <> WantedCalls) then
  begin
    Inc(Failures);
    WriteLn('wrong: ', What, ' is ', Got, ' after ', Calls, ' calls, not ', Wanted, ' after ', WantedCalls);
  end;
  Calls := 0;
end;

function Next: LongInt; noinline;
begin
  Dec(Number, 107);
  Inc(Calls);
  Result := Number;
end;

function NextInt64: Int64; noinline;
begin
  Dec(Large, 10000000007);
  Inc(Calls);
  Result := Large;
end;

function Ten: LongInt; noinline;
begin
  Inc(Calls);
  Result := 10;
end;

function Take: PLongInt; noinline;
begin
  Inc(Calls);
  Result := Place;
  Inc(Place);
end;

function OfVariables(A, B: LongInt): LongInt; noinline;
begin
  Result := A mod B;
end;

function OfInt64(A, B: Int64): Int64; noinline;
begin
  Result := A mod B;
end;

{$if defined(FPC_CURRENCY_IS_INT64) and not defined(FPC_COMP_IS_INT64_ONLY)}
function OfCurrency(A, B: Currency): Currency;
begin
  Result := A mod B;
end;
{$endif}

function OfPositive(A: LongInt; B: TPositive): LongInt; noinline;
begin
  Result := A mod B;
end;

function OfPositiveInt64(A: Int64; B: TPositiveInt64): Int64; noinline;
begin
  Result := A mod B;
end;

function OfNegative(A: TNegative; B: LongInt): LongInt; noinline;
begin
  Result := A mod B;
end;

function OfNegativeInt64(A: TNegativeInt64; B: Int64): Int64; noinline;
begin
  Result := A mod B;
end;

function Quotient(A: LongInt; B: TPositive): LongInt; noinline;
begin
  Result := A div B;
end;

function QuotientOfInt64(A: Int64; B: TPositiveInt64): Int64; noinline;
begin
  Result := A div B;
end;

function QuotientOfPositive(A: TPositiveInt64; B: Int64): Int64; noinline;
begin
  Result := A div B;
end;

begin
  Number := 100;
  Large := 100;
  Place := @Values[0];
  Check('a function mod a constant', Next mod 10, 3, 1);
  Check('a function mod a function', Next mod Ten, 6, 2);
  Check('an Int64 mod a function', NextInt64 mod Ten, 3, 2);
  Check('an Int64 mod a constant', NextInt64 mod 1000, 86, 1);
  Check('a pointer from a function', Take^ mod 10, 3, 1);
  Check('variables', OfVariables(-20, 7), 1, 0);
  Check('variables without a remainder', OfVariables(-21, 7), 0, 0);
  Check('positive variables', OfVariables(20, 7), 6, 0);
  Check('the lowest LongInt mod 7', OfVariables(Low(LongInt), 7), 5, 0);
  Check('the lowest Int64 mod 7', OfInt64(Low(Int64), 7), 6, 0);
  Check('a divisor from 1 on', OfPositive(-20, 7), 1, 0);
  Check('an Int64 divisor from 1 on', OfPositiveInt64(-20, 7), 1, 0);
  Check('a number up to -1', OfNegative(-21, 7), 0, 0);
  Check('an Int64 up to -1', OfNegativeInt64(-21, 7), 0, 0);
  Check('an Int64 up to -1 with a remainder', OfNegativeInt64(-20, 7), 1, 0);
  Check('-20 div a number from 1 on', Quotient(-20, 7), -2, 0);
  Check('-20 div an Int64 from 1 on', QuotientOfInt64(-20, 7), -2, 0);
  Check('an Int64 from 1 on div -7', QuotientOfPositive(20, -7), -2, 0);
  Check('a function mod 1', Next mod 1, 0, 1);
  Check('a sum with a function mod 1', (NextInt64 + 5) mod 1, 0, 1);
{$if defined(FPC_CURRENCY_IS_INT64) and not defined(FPC_COMP_IS_INT64_ONLY)}
  { times 2, for a whole number }
  Check('the Currency -7.5 mod 2', Trunc(OfCurrency(-7.5, 2) * 2), 1, 0);
  Check('the Currency 7.5 mod 2', Trunc(OfCurrency(7.5, 2) * 2), 3, 0);
{$endif}
  if Failures > 0 then
    Halt(1);
  WriteLn('isomod ok');
end.
