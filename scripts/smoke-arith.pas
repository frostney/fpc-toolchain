{ %OPT=-O2 }
{ smoke-arith.pas: the smoke row <target>:arith (SMOKE_ARITH in toolchain.conf). Calculations with numbers near the ends
  of their types.
  - On 64-bit processors, (A + B) div C was calculated in 32 bits when the result is a LongInt or a LongWord, so a sum
    that needs more was cut off first. A function as the divisor was called twice (3.3.1's patch 0395, 3.2.4's 0053,
    issue #265).
  - An Int64 shifted right or divided by a power of 2 lost bits of its upper half on SPARC. On m68k, the shift left its
    parameter on the stack, so another call got wrong arguments (0396 and 0397, 3.2.4's 0054 and 0055, issue #267).
  - With overflow checks, a calculation of each type has to raise an exception when the exact result does not fit, and
    only then. Many processors missed some or reported others. PowerPC64 divided a QWord by a large constant wrongly
    (3.3.1's patches 0398 to 0405, issues #75 and #266).
  Prints "arith ok", or each wrong value and exits with 1. }
{$mode objfpc}{$Q-,R-}
program arith;

uses
  SysUtils;

type
  TOperation = (opAdd, opSubtract, opMultiply, opDivide, opInc, opDec, opAbs, opNegate);

const
  Names: array[TOperation] of string = ('+', '-', '*', 'div', 'Inc', 'Dec', 'Abs', 'negated');
  Small: array[0..11] of Int64 = (0, 1, 2, 3, 7, 1000, 32768, 65535, 65536, 46340, 46341, 1000000007);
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

{ In 32 bits these are other numbers: a 32-bit processor calculates in 32 bits, as Delphi does }
procedure Narrowed;
begin
{$ifdef CPU64}
  CheckInt('(2000000000 + 2000000000) div 4', SumDiv(2000000000, 2000000000, 4), 1000000000);
  CheckInt('(2000000000 + 2000000000) div the constant 4', SumDivFour(2000000000, 2000000000), 1000000000);
  CheckInt('(100000 * 100000) mod 7', ProductMod(100000, 100000, 7), 4);
  CheckInt('(4000000000 + 4000000000) div 8', SumDivWord(4000000000, 4000000000, 8), 1000000000);
{$endif CPU64}
  CheckInt('(300 + 400) div a function', SumDivTen(300, 400), 70);
  CheckInt('the calls of the function', Calls, 1);
end;

{$if FPC_FULLVERSION >= 30300}
{ The calculations with checks. A 64-bit processor calculates with a LongInt in 64 bits, so the range check has to
  report what does not fit }
{$push}{$Q+,R+}
{$macro on}
{$define Calculate :=
  Result := 0;
  case Op of
    opAdd: Result := A + B;
    opSubtract: Result := A - B;
    opMultiply: Result := A * B;
    opDivide: Result := A div B;
    opInc: begin Result := A; Inc(Result, B); end;
    opDec: begin Result := A; Dec(Result, B); end;
}
function OfLongInt(Op: TOperation; A, B: LongInt): LongInt;
begin
  Calculate
    opAbs: Result := Abs(A);
    opNegate: Result := -A;
  end;
end;

function OfLongWord(Op: TOperation; A, B: LongWord): LongWord;
begin
  Calculate
  end;
end;

function OfInt64(Op: TOperation; A, B: Int64): Int64;
begin
  Calculate
    opAbs: Result := Abs(A);
    opNegate: Result := -A;
  end;
end;

function OfQWord(Op: TOperation; A, B: QWord): QWord;
begin
  Calculate
  end;
end;

{ divisions by a constant after a comparison that sets the overflow flag for some numbers }
function TenthOf(A, C: LongInt): LongInt;
begin
  Result := 0;
  if C > Low(LongInt) then
    Result := A div 10;
end;

function EighthOf(A, C: Int64): Int64;
begin
  Result := 0;
  if C > Low(Int64) then
    Result := A div 8;
end;

function TenthOfInt64(A, C: Int64): Int64;
begin
  Result := 0;
  if C > Low(Int64) then
    Result := A div 10;
end;
{$pop}

function Magnitude(A: Int64): QWord;
begin
  if A < 0 then
    Result := QWord(0) - QWord(A)
  else
    Result := QWord(A);
end;

{ whether the exact result of an operation with two signed numbers is not from Lowest to -Lowest - 1 }
function Overflows(Op: TOperation; A, B, Lowest: Int64): Boolean;
var
  R: Int64;
  Limit: QWord;
begin
  Result := False;
  case Op of
    opAdd, opInc:
      begin
        R := Int64(QWord(A) + QWord(B));
        Result := ((A < 0) = (B < 0)) and ((R < 0) <> (A < 0)) or (R < Lowest) or (R > not Lowest);
      end;
    opSubtract, opDec:
      begin
        R := Int64(QWord(A) - QWord(B));
        Result := ((A < 0) <> (B < 0)) and ((R < 0) <> (A < 0)) or (R < Lowest) or (R > not Lowest);
      end;
    opMultiply:
      if (A <> 0) and (B <> 0) then
      begin
        Limit := QWord(not Lowest);
        if (A < 0) <> (B < 0) then
          Limit := Limit + 1;
        Result := Magnitude(A) > Limit div Magnitude(B);
      end;
    opDivide:
      Result := (A = Lowest) and (B = -1);
    opAbs, opNegate:
      Result := A = Lowest;
  end;
end;

function OverflowsUnsigned(Op: TOperation; A, B, Highest: QWord): Boolean;
begin
  Result := False;
  case Op of
    opAdd, opInc: Result := B > Highest - A;
    opSubtract, opDec: Result := B > A;
    opMultiply: Result := (B <> 0) and (A > Highest div B);
  end;
end;

{ the result without checks. A quotient is checked with a product }
function Expected(Op: TOperation; A, B: Int64): Int64;
begin
  case Op of
    opAdd, opInc: Result := Int64(QWord(A) + QWord(B));
    opSubtract, opDec: Result := Int64(QWord(A) - QWord(B));
    opMultiply: Result := Int64(QWord(A) * QWord(B));
    opAbs: Result := Int64(Magnitude(A));
    opNegate: Result := Int64(QWord(0) - QWord(A));
  else
    Result := 0;
  end;
end;

function RightQuotient(A, B, Quotient: Int64): Boolean;
var
  Rest: Int64;
begin
  Rest := A - Quotient * B;
  Result := (Magnitude(Rest) < Magnitude(B)) and ((Rest = 0) or ((Rest < 0) = (A < 0)));
end;

type
  TKind = (kLongInt, kLongWord, kInt64, kQWord);

procedure One(Kind: TKind; Op: TOperation; A, B: Int64);
const
  KindNames: array[TKind] of string = ('LongInt', 'LongWord', 'Int64', 'QWord');
var
  Got: Int64;
  Raised, Wanted, Right: Boolean;
  What: string;
begin
  if (Op = opDivide) and (B = 0) or (Kind in [kLongWord, kQWord]) and (Op in [opAbs, opNegate]) then
    Exit;
{$if defined(CPUMIPS) or defined(CPUM68K)}
  { QEMU ends the program at the trap that reports this }
  if (Op = opDivide) and (B = -1) then
    Exit;
{$endif}
{$ifdef CPUMIPS}
  if Op = opMultiply then
    Exit;
{$endif CPUMIPS}
{$ifdef CPUSPARC32}
  { QEMU's sdivcc gives wrong quotients for negative numbers }
  if (Op = opDivide) and (Kind = kLongInt) and ((A < 0) or (B < 0)) then
    Exit;
{$endif CPUSPARC32}
  case Kind of
    kLongInt: Wanted := Overflows(Op, A, B, Low(LongInt));
    kLongWord: Wanted := OverflowsUnsigned(Op, QWord(A), QWord(B), High(LongWord));
    kInt64: Wanted := Overflows(Op, A, B, Low(Int64));
    kQWord: Wanted := OverflowsUnsigned(Op, QWord(A), QWord(B), High(QWord));
  end;
  Got := 0;
  Raised := False;
  try
    case Kind of
      kLongInt: Got := OfLongInt(Op, LongInt(A), LongInt(B));
      kLongWord: Got := OfLongWord(Op, LongWord(A), LongWord(B));
      kInt64: Got := OfInt64(Op, A, B);
      kQWord: Got := Int64(OfQWord(Op, QWord(A), QWord(B)));
    end;
  except
    { an x86 processor reports an overflow of a division as a division by 0 }
    on EIntOverflow do
      Raised := True;
    on ERangeError do
      Raised := True;
    on EDivByZero do
      Raised := Op = opDivide;
  end;
  if (Raised = Wanted) and Raised then
    Exit;
  if Op <> opDivide then
    Right := Got = Expected(Op, A, B)
  else if Kind = kQWord then
    Right := QWord(Got) = QWord(A) div QWord(B)
  else
    Right := RightQuotient(A, B, Got);
  if (Raised <> Wanted) or not Right then
  begin
    What := KindNames[Kind] + ' ' + IntToStr(A) + ' ' + Names[Op] + ' ' + IntToStr(B);
    if Raised then
      Fail(What, 'reported as an overflow', 'one')
    else if Wanted then
      Fail(What, IntToStr(Got), 'reported as an overflow')
    else
      Fail(What, IntToStr(Got), 'that');
  end;
end;

{ all operations with two numbers from the start and the end of a type }
procedure Checked;
var
  Kind: TKind;
  Op: TOperation;
  Numbers: array[0..79] of Int64;
  Count, I, J: LongInt;

  procedure Add(A: Int64);
  begin
    Numbers[Count] := A;
    Inc(Count);
  end;

begin
  for Kind := Low(TKind) to High(TKind) do
  begin
    Count := 0;
    for I := 0 to High(Small) do
      case Kind of
        kLongInt:
          begin
            Add(Small[I]);
            Add(-Small[I]);
            if I < 4 then
            begin
              Add(High(LongInt) - Small[I]);
              Add(Low(LongInt) + Small[I]);
            end;
          end;
        kLongWord:
          begin
            Add(Small[I]);
            if I < 4 then
              Add(High(LongWord) - Small[I]);
          end;
        kInt64:
          begin
            Add(Small[I]);
            Add(-Small[I]);
            if I < 4 then
            begin
              Add(High(Int64) - Small[I]);
              Add(Low(Int64) + Small[I]);
              Add(Large[I]);
              Add(-Large[I]);
            end;
          end;
        kQWord:
          begin
            Add(Small[I]);
            if I < 4 then
            begin
              Add(Int64(High(QWord) - QWord(Small[I])));
              Add(Large[I]);
              Add(Low(Int64) + Small[I]);
            end;
          end;
      end;
    for Op := Low(TOperation) to High(TOperation) do
      for I := 0 to Count - 1 do
        for J := 0 to Count - 1 do
          if (J = 0) or not (Op in [opAbs, opNegate]) then
            One(Kind, Op, Numbers[I], Numbers[J]);
  end;
end;

{ a QWord divided by constants from 2^63 on }
function DivLarge(A: QWord): QWord;
begin
  Result := A div QWord(18446744073709551614);
end;

function DivHalf(A: QWord): QWord;
begin
  Result := A div QWord(9223372036854775808);
end;

procedure Constants;
begin
  try
{$ifndef CPUSPARC32}
    CheckInt('a LongInt div 10 with a check', TenthOf(-123, -5), -12);
{$endif CPUSPARC32}
    CheckInt('an Int64 div 8 with a check', EighthOf(-123, -5), -15);
    CheckInt('an Int64 div 10 with a check', TenthOfInt64(-123, 5), -12);
    CheckInt('2 div (2^64 - 2)', Int64(DivLarge(2)), 0);
    CheckInt('(2^64 - 1) div (2^64 - 2)', Int64(DivLarge(High(QWord))), 1);
    CheckInt('(2^64 - 1) div 2^63', Int64(DivHalf(High(QWord))), 1);
  except
    on E: Exception do
      Fail('a division by a constant', E.ClassName, 'a number');
  end;
end;
{$endif}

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
{$if FPC_FULLVERSION >= 30300}
  Checked;
  Constants;
{$endif}
  Shifts;
  if Failures > 0 then
    Halt(1);
  WriteLn('arith ok');
end.
