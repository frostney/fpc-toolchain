{ %OPT=-O2 }
{ smoke-arith.pas: the smoke row <target>:arith (SMOKE_ARITH in toolchain.conf). Calculations with numbers near the ends
  of their types.
  - On most 64-bit processors, not PowerPC64, (A + B) div C was calculated in 32 bits when the result is a LongInt or a
    LongWord, so a sum that needs more was cut off first. A function as the divisor was called twice (3.3.1's patch
    0395, issue #265). 3.2.4 had the fault only in divisions without a sign and in calculations such as
    (A div B) and 255, and called no function twice (0053 of 3.2.4).
  - (A shl N) and $ffff was calculated in 32 bits, so a count from 32 on did not give 0 (0395 of 3.3.1, issue #270).
  - An Int64 shifted right or divided by a power of 2 lost bits of its upper half on SPARC. On m68k, the shift left its
    parameter on the stack, so another call got wrong arguments (0396 and 0397, 3.2.4's 0054 and 0055, issue #267).
  Prints "arith ok", or each wrong value and exits with 1. }
{$mode objfpc}{$Q-,R-}
program arith;

uses
  SysUtils;

const
  Large: array[0..3] of Int64 = (3037000499, 3037000500, 4294967296, 1234567890123456789);

var
  Failures: LongInt;
  Calls: LongInt;

procedure Fail(const What: string; const Got, Wanted: string);
begin
  Inc(Failures);
  if Failures <= 20 then
    WriteLn('wrong: ', What, ' is ', Got, ', not ', Wanted);
end;

procedure CheckInt(const What: string; Got, Wanted: Int64);
begin
  if Got <> Wanted then
    Fail(What, IntToStr(Got), IntToStr(Wanted));
end;

{ A division of a sum or a product with a result of 32 bits }

function Ten: LongInt;
begin
  Inc(Calls);
  Result := Calls * 10;
end;

function SumDiv(A, B, C: LongInt): LongInt;
begin
  Result := (A + B) div C;
end;

function SumDivFour(A, B: LongInt): LongInt;
begin
  Result := (A + B) div 4;
end;

function ProductMod(A, B, C: LongInt): LongInt;
begin
  Result := (A * B) mod C;
end;

function SumDivWord(A, B, C: LongWord): LongWord;
begin
  Result := (A + B) div C;
end;

function SumDivTen(A, B: LongInt): LongInt;
begin
  Result := (A + B) div Ten;
end;

function WordsDivThousand(A, B, C: Word): LongInt;
begin
  Result := (LongWord(A) * B * C) div 1000;
end;

function LowestDiv(A: LongInt): LongInt;
begin
  Result := Low(LongInt) div A;
end;

function LowestMod(A: LongInt): LongInt;
begin
  Result := Low(LongInt) mod A;
end;

{ A division and a shift in a calculation of which only the lower bits are needed }

function QuotientBits(A, B, C: Int64): LongInt;
begin
  Result := (A + B div C) and 255;
end;

function ShiftBits(A: Int64; Count: LongInt): LongInt;
begin
  Result := (A shl Count) and $ffff;
end;

{ In 32 bits these are other numbers: a 32-bit processor calculates in 32 bits, as Delphi does }
procedure Narrowed;
begin
{$ifdef CPU64}
  CheckInt('(2000000000 + 2000000000) div 4', SumDiv(2000000000, 2000000000, 4), 1000000000);
  CheckInt('(2000000000 + 2000000000) div the constant 4', SumDivFour(2000000000, 2000000000), 1000000000);
  CheckInt('(100000 * 100000) mod 7', ProductMod(100000, 100000, 7), 4);
  CheckInt('(4000000000 + 4000000000) div 8', SumDivWord(4000000000, 4000000000, 8), 1000000000);
  CheckInt('(3000 * 3000 * 4000) div 1000', WordsDivThousand(3000, 3000, 4000), 36000000);
  CheckInt('Low(LongInt) div -1', LowestDiv(-1), Low(LongInt));
  CheckInt('Low(LongInt) mod -1', LowestMod(-1), 0);
{$endif CPU64}
  CheckInt('(5 + 2^32 div 2^31) and 255', QuotientBits(5, 4294967296, 2147483648), 7);
  CheckInt('(1 shl 40) and $ffff', ShiftBits(1, 40), 0);
  CheckInt('(3 shl 14) and $ffff', ShiftBits(3, 14), 49152);
  CheckInt('(300 + 400) div a function', SumDivTen(300, 400), 70);
  CheckInt('the calls of the function', Calls, 1);
end;

function Third(A: Int64; B: Byte; C: Int64): Int64;
begin
  Result := C;
end;

{ shifts of the upper half into the lower one }
procedure Shifts;
var
  A, Wanted: Int64;
  I, J: LongInt;
begin
  for I := 0 to 3 do
  begin
    A := Large[I] * -3;
    Wanted := A;
    for J := 0 to 63 do
    begin
      CheckInt(IntToStr(A) + ' shifted right by ' + IntToStr(J), SarInt64(A, J), Wanted);
      { one place further, with the same sign }
      Wanted := Int64(QWord(Wanted) shr 1) or (Wanted and Low(Int64));
    end;
  end;
  A := Large[2];
  CheckInt('4294967296 div 2', A div 2, 2147483648);
  A := -Large[2];
  CheckInt('-4294967296 div 65536', A div 65536, -65536);
  CheckInt('the argument after a shift', Third(SarInt64(A, 1), 1, 77), 77);
  CheckInt('the argument before a shift', Third(3, SarInt64(A, 32), 78), 78);
end;

begin
  Narrowed;
  Shifts;
  if Failures > 0 then
    Halt(1);
  WriteLn('arith ok');
end.
