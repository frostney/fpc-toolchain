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
  - With overflow and range checks, the operations below with two numbers of one type have to raise an exception when
    the exact result does not fit, and only then. With overflow checks alone that is so for LongInt on a 32-bit
    processor and for Int64 and QWord on all. Many processors missed some or reported others. PowerPC64 divided a QWord
    by 2^64 - 2 and other constants of the form 2^64 - 2^N wrongly (3.3.1's patches 0398 to 0405, issues #75 and #266).
  - A number of a type such as 1..High(Int64), whose range has no negative numbers, was compared with an Int64 without
    looking at the sign, and divided so in an inlined routine or when the compiler knew its value. On 32-bit PowerPC,
    its negation lost the sign (0406 of 3.3.1, issue #269).
  - PowerPC64 loaded some constants from -4294967295 to -2147516417 as positive numbers (0407 of 3.3.1, issue #271).
  Prints "arith ok", or each wrong value and exits with 1. }
{$mode objfpc}{$Q-,R-}
program arith;

uses
  SysUtils;

type
  TOperation = (opAdd, opSubtract, opMultiply, opDivide, opRemainder, opInc, opDec, opAbs, opNegate);

const
  Names: array[TOperation] of string = ('+', '-', '*', 'div', 'mod', 'Inc', 'Dec', 'Abs', 'negated');
  Small: array[0..11] of Int64 = (0, 1, 2, 3, 7, 1000, 32768, 65535, 65536, 46340, 46341, 1000000007);
  Large: array[0..3] of Int64 = (3037000499, 3037000500, 4294967296, 1234567890123456789);

var
  Failures: LongInt;
  Calls: LongInt;
  Zero: LongWord;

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

{ Constants in the code }

procedure Loaded(Got: Int64; const Wanted: string);
begin
  if IntToStr(Got) <> Wanted then
    Fail('the constant ' + Wanted, IntToStr(Got), Wanted);
end;

procedure Loads;
begin
  Loaded(32768, '32768');
  Loaded(2147450880, '2147450880');
  Loaded(2147483647, '2147483647');
  Loaded(2147483648, '2147483648');
  Loaded(4294934528, '4294934528');
  Loaded(4294967295, '4294967295');
  Loaded(1234567890123456789, '1234567890123456789');
  Loaded(-32769, '-32769');
  Loaded(-2147483648, '-2147483648');
  Loaded(-2147483649, '-2147483649');
  Loaded(-2147516416, '-2147516416');
  Loaded(-2147516417, '-2147516417');
  Loaded(-3511627779, '-3511627779');
  Loaded(-4000000000, '-4000000000');
  Loaded(-4294934528, '-4294934528');
  Loaded(-4294967295, '-4294967295');
  Loaded(-4294967296, '-4294967296');
  Loaded(-1234567890123456789, '-1234567890123456789');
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

{$if FPC_FULLVERSION >= 30300}
{ The calculations with checks. A 64-bit processor calculates with a LongInt in 64 bits, so the range check has to
  report what does not fit }
{$push}{$macro on}
{$define Calculate :=
  Result := 0;
  case Op of
    opAdd: Result := A + B;
    opSubtract: Result := A - B;
    opMultiply: Result := A * B;
    opDivide: Result := A div B;
    opRemainder: Result := A mod B;
    opInc: begin Result := A; Inc(Result, B); end;
    opDec: begin Result := A; Dec(Result, B); end;
}
{$define CalculateSigned :=
  Calculate
    opAbs: Result := Abs(A);
    opNegate: Result := -A;
  end;
}
{$Q+,R+}
function OfLongInt(Op: TOperation; A, B: LongInt): LongInt;
begin
  CalculateSigned
end;

function OfLongWord(Op: TOperation; A, B: LongWord): LongWord;
begin
  Calculate
  end;
end;

function OfInt64(Op: TOperation; A, B: Int64): Int64;
begin
  CalculateSigned
end;

function OfQWord(Op: TOperation; A, B: QWord): QWord;
begin
  Calculate
  end;
end;

{$Q+,R-}
function OverflowOfLongInt(Op: TOperation; A, B: LongInt): LongInt;
begin
  CalculateSigned
end;

function OverflowOfInt64(Op: TOperation; A, B: Int64): Int64;
begin
  CalculateSigned
end;

function OverflowOfQWord(Op: TOperation; A, B: QWord): QWord;
begin
  Calculate
  end;
end;

{ steps with the other sign }
procedure IncQWord(var A: QWord; B: LongInt);
begin
  Inc(A, B);
end;

procedure DecQWord(var A: QWord; B: Int64);
begin
  Dec(A, B);
end;

procedure IncQWordByMinusFour(var A: QWord);
begin
  Inc(A, -4);
end;

procedure IncInt64(var A: Int64; B: QWord);
begin
  Inc(A, B);
end;

{ steps of a signed type that are not negative }
procedure IncQWordBySize(var A: QWord);
begin
  Inc(A, SizeOf(QWord));
end;

procedure DecQWordBySize(var A: QWord);
begin
  Dec(A, SizeOf(QWord));
end;

procedure IncQWordByFiveBillion(var A: QWord);
begin
  Inc(A, 5000000000);
end;

{ the highest or the lowest number of the operands' type is not the one of LongInt or Int64 }
type
  TMostlyNegative = Low(LongInt)..5;
  TMostlyNegativeInt64 = Low(Int64)..5;
  TFromMinus1000 = -1000..High(LongInt);
  TUpToFiveBillion = -5000000000..5000000000;

function DivMostlyNegative(A, B: TMostlyNegative): Int64; noinline;
begin
  Result := A div B;
end;

function DivMostlyNegativeInt64(A, B: TMostlyNegativeInt64): Int64; noinline;
begin
  Result := A div B;
end;

function DivFromMinus1000(A: LongInt; B: TFromMinus1000): Int64; noinline;
begin
  Result := A div B;
end;

function DivUpToFiveBillion(A, B: TUpToFiveBillion): Int64; noinline;
begin
  Result := A div B;
end;

{ the divisor is 0 only after it is cut off }
function DivCutOff(A, B: LongWord): LongWord;
begin
  Result := A div Word(B or $10000);
end;

function TripleCurrency(A: Currency): Currency;
begin
  Result := A * 3;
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

function RightRemainder(A, B, Rest: Int64): Boolean;
begin
  Result := (Magnitude(Rest) < Magnitude(B)) and ((Rest = 0) or ((Rest < 0) = (A < 0)));
end;

{ Numbers of a signed type whose range has no negative ones }

type
  TNatural = 0..High(Int64);
  TPositive = 1..High(Int64);
  TPositiveLong = 1..High(LongInt);

function LessThanNatural(A: Int64; B: TNatural): Boolean;
begin
  Result := A < B;
end;

function LessThanPositive(A: Int64; B: TPositive): Boolean;
begin
  Result := A < B;
end;

function PositiveMore(B: TPositive; A: Int64): Boolean;
begin
  Result := B > A;
end;

function PositiveAtMost(B: TPositive; A: Int64): Boolean;
begin
  Result := B <= A;
end;

function PositiveMoreThanLong(B: TPositive; A: LongInt): Boolean;
begin
  Result := B > A;
end;

{ the same inlined, where a variable takes the place of the parameter }
{$push}{$inline on}
function InlinedLess(A: Int64; B: TPositive): Boolean; inline;
begin
  Result := A < B;
end;

function InlinedDiv(A: Int64; B: TPositive): Int64; inline;
begin
  Result := A div B;
end;

function InlinedMod(A: Int64; B: TPositive): Int64; inline;
begin
  Result := A mod B;
end;
{$pop}

{ the same with a variable whose value the compiler knows }
{$push}{$optimization constprop}
function LessThanKnown(A: Int64): Boolean;
var
  B: TPositive;
begin
  B := 7;
  Result := A < B;
end;

function KnownAtLeast(A: Int64): Boolean;
var
  B: TPositive;
begin
  B := 7;
  Result := B >= A;
end;

function DivKnown(A: Int64): Int64;
var
  B: TPositive;
begin
  B := 7;
  Result := A div B;
end;

function ModKnown(A: Int64): Int64;
var
  B: TPositive;
begin
  B := 7;
  Result := A mod B;
end;
{$pop}

function MinusPositive(B: TPositive): Int64;
begin
  Result := -B;
end;

function MinusPositiveLong(B: TPositiveLong): Int64;
begin
  Result := -B;
end;

procedure Ranges;
const
  Signed: array[0..5] of Int64 = (Low(Int64), -4294967297, -7, 0, 7, High(Int64));
  Positive: array[0..3] of Int64 = (1, 7, 4294967296, High(Int64));
var
  I, J: LongInt;
  A, B, Quotient: Int64;
  What: string;
begin
  for I := Low(Signed) to High(Signed) do
    for J := Low(Positive) to High(Positive) do
    begin
      A := Signed[I];
      B := Positive[J];
      What := IntToStr(A) + ' and the positive ' + IntToStr(B);
      { which is smaller, found without a comparison of the two }
      CheckInt(What + ', <', Ord(LessThanPositive(A, B)), Ord((A < 0) or (QWord(A) < QWord(B))));
      CheckInt(What + ', < from 0', Ord(LessThanNatural(A, B)), Ord((A < 0) or (QWord(A) < QWord(B))));
      CheckInt(What + ', < inlined', Ord(InlinedLess(A, B)), Ord((A < 0) or (QWord(A) < QWord(B))));
      Quotient := InlinedDiv(A, B);
      if not RightRemainder(A, B, A - Quotient * B) then
        Fail(What + ', div inlined', IntToStr(Quotient), 'the quotient');
      CheckInt(What + ', mod inlined', InlinedMod(A, B), A - Quotient * B);
      CheckInt(What + ', > turned round', Ord(PositiveMore(B, A)), Ord((A < 0) or (QWord(A) < QWord(B))));
      CheckInt(What + ', <= turned round', Ord(PositiveAtMost(B, A)), Ord((A >= 0) and (QWord(B) <= QWord(A))));
      if A = LongInt(A) then
        CheckInt(What + ', > a LongInt', Ord(PositiveMoreThanLong(B, LongInt(A))),
          Ord((A < 0) or (QWord(A) < QWord(B))));
    end;
  for I := Low(Signed) to High(Signed) do
  begin
    A := Signed[I];
    What := IntToStr(A) + ' and a known 7';
    CheckInt(What + ', <', Ord(LessThanKnown(A)), Ord((A < 0) or (QWord(A) < 7)));
    CheckInt(What + ', >= turned round', Ord(KnownAtLeast(A)), Ord((A < 0) or (QWord(A) <= 7)));
    Quotient := DivKnown(A);
    if not RightRemainder(A, 7, A - Quotient * 7) then
      Fail(What + ', div', IntToStr(Quotient), 'the quotient');
    CheckInt(What + ', mod', ModKnown(A), A - Quotient * 7);
  end;
  for J := Low(Positive) to High(Positive) do
  begin
    B := Positive[J];
    CheckInt('the negated ' + IntToStr(B), MinusPositive(B), Int64(QWord(0) - QWord(B)));
    if B <= High(LongInt) then
      CheckInt('the negated LongInt ' + IntToStr(B), MinusPositiveLong(LongInt(B)), Int64(QWord(0) - QWord(B)));
  end;
end;

type
  TKind = (kLongInt, kLongWord, kInt64, kQWord);

procedure One(Kind: TKind; Op: TOperation; A, B: Int64; Range: Boolean);
const
  KindNames: array[TKind] of string = ('LongInt', 'LongWord', 'Int64', 'QWord');
var
  Got: Int64;
  Raised, Wanted, Right: Boolean;
  What: string;
begin
  if (Op in [opDivide, opRemainder]) and (B = 0) or (Kind in [kLongWord, kQWord]) and (Op in [opAbs, opNegate]) then
    Exit;
{$if defined(CPUMIPS) or defined(CPUM68K)}
  { QEMU ends the program at the trap that reports this }
  if (Op in [opDivide, opRemainder]) and (Kind = kLongInt) and (B = -1) then
    Exit;
{$endif}
{$ifdef CPUSPARC32}
  { QEMU's sdiv gives wrong quotients for negative numbers }
  if (Op in [opDivide, opRemainder]) and (Kind = kLongInt) and ((A < 0) or (B < 0)) then
    Exit;
{$endif CPUSPARC32}
{$if defined(CPUI386) or defined(CPUX86_64)}
  { an x86 processor reports Low(...) mod -1 }
  if (Op = opRemainder) and (B = -1) then
    Exit;
{$endif}
  case Kind of
    kLongInt: Wanted := Overflows(Op, A, B, Low(LongInt));
    kLongWord: Wanted := OverflowsUnsigned(Op, QWord(A), QWord(B), High(LongWord));
    kInt64: Wanted := Overflows(Op, A, B, Low(Int64));
    kQWord: Wanted := OverflowsUnsigned(Op, QWord(A), QWord(B), High(QWord));
  end;
{$ifdef CPUMIPS}
  { the same trap }
  if Wanted and (Op = opMultiply) and (Kind in [kLongInt, kLongWord]) then
    Exit;
{$endif CPUMIPS}
  Got := 0;
  Raised := False;
  try
    case Kind of
      kLongInt:
        if Range then
          Got := OfLongInt(Op, LongInt(A), LongInt(B))
        else
          Got := OverflowOfLongInt(Op, LongInt(A), LongInt(B));
      kLongWord: Got := OfLongWord(Op, LongWord(A), LongWord(B));
      kInt64:
        if Range then
          Got := OfInt64(Op, A, B)
        else
          Got := OverflowOfInt64(Op, A, B);
      kQWord:
        if Range then
          Got := Int64(OfQWord(Op, QWord(A), QWord(B)))
        else
          Got := Int64(OverflowOfQWord(Op, QWord(A), QWord(B)));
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
  if not (Op in [opDivide, opRemainder]) then
    Right := Got = Expected(Op, A, B)
  else if Kind = kQWord then
    if Op = opDivide then
      Right := QWord(Got) = QWord(A) div QWord(B)
    else
      Right := QWord(Got) = QWord(A) mod QWord(B)
  else if Op = opDivide then
    Right := RightRemainder(A, B, A - Got * B)
  else
    Right := RightRemainder(A, B, Got) and ((A - Got) mod B = 0);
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
          begin
            One(Kind, Op, Numbers[I], Numbers[J], True);
            { a type narrower than a register is calculated in a wider one }
{$ifdef CPU64}
            if Kind in [kInt64, kQWord] then
{$else}
            if Kind <> kLongWord then
{$endif CPU64}
              One(Kind, Op, Numbers[I], Numbers[J], False);
          end;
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
var
  Q: QWord;
  I: Int64;
  Raised: Boolean;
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
    Q := 20;
    IncQWord(Q, -4);
    CheckInt('Inc of the QWord 20 by the LongInt -4', Int64(Q), 16);
    IncQWordByMinusFour(Q);
    CheckInt('Inc of the QWord 16 by -4', Int64(Q), 12);
    DecQWord(Q, -8);
    CheckInt('Dec of the QWord 12 by the Int64 -8', Int64(Q), 20);
    Q := High(Int64);
    IncQWord(Q, 1);
    CheckInt('Inc of the QWord 2^63 - 1 by the LongInt 1', Int64(Q), Low(Int64));
    Q := High(Int64);
    IncQWordBySize(Q);
    CheckInt('Inc of the QWord 2^63 - 1 by SizeOf', Int64(Q), Low(Int64) + 7);
    DecQWordBySize(Q);
    CheckInt('Dec of the QWord 2^63 + 7 by SizeOf', Int64(Q), High(Int64));
    IncQWordByFiveBillion(Q);
    CheckInt('Inc of the QWord 2^63 - 1 by 5000000000', Int64(Q), Low(Int64) + 4999999999);
{$ifndef CPUSPARC32}
    CheckInt('-6 div -1 of numbers up to 5', DivMostlyNegative(-6, -1), 6);
    CheckInt('-1000 div -1 of numbers from -1000', DivFromMinus1000(-1000, -1), 1000);
{$endif CPUSPARC32}
    CheckInt('-6 div -1 of Int64 numbers up to 5', DivMostlyNegativeInt64(-6, -1), 6);
    CheckInt('-5000000000 div -1', DivUpToFiveBillion(-5000000000, -1), 5000000000);
    I := -5;
    IncInt64(I, QWord(Low(Int64)));
    CheckInt('Inc of -5 by the QWord 2^63', I, High(Int64) - 4);
    if TripleCurrency(-7.5) <> -22.5 then
      Fail('-7.5 * 3 with a check', CurrToStr(TripleCurrency(-7.5)), '-22.5');
  except
    on E: Exception do
      Fail('a calculation that fits', E.ClassName, 'a number');
  end;
  Raised := False;
  Q := 5;
  try
    DecQWordBySize(Q);
  except
    on EIntOverflow do
      Raised := True;
  end;
  if not Raised then
    Fail('Dec of the QWord 5 by SizeOf', IntToStr(Q), 'reported as an overflow');
{$if not defined(CPUMIPS) and not defined(CPUM68K)}
  Raised := False;
  try
    I := DivMostlyNegativeInt64(Low(Int64), -1);
  except
    on EIntOverflow do
      Raised := True;
    on EDivByZero do
      Raised := True;
  end;
  if not Raised then
    Fail('Low(Int64) div -1 of numbers up to 5', IntToStr(I), 'reported as an overflow');
{$if not defined(CPU64) and not defined(CPUSPARC32)}
  Raised := False;
  try
    I := DivMostlyNegative(Low(LongInt), -1);
  except
    on EIntOverflow do
      Raised := True;
    on EDivByZero do
      Raised := True;
  end;
  if not Raised then
    Fail('Low(LongInt) div -1 of numbers up to 5', IntToStr(I), 'reported as an overflow');
  Raised := False;
  try
    I := DivFromMinus1000(Low(LongInt), -1);
  except
    on EIntOverflow do
      Raised := True;
    on EDivByZero do
      Raised := True;
  end;
  if not Raised then
    Fail('Low(LongInt) div -1 of numbers from -1000', IntToStr(I), 'reported as an overflow');
{$endif}
{$endif}
{$if defined(FPC_CURRENCY_IS_INT64) and not defined(FPC_COMP_IS_INT64_ONLY)}
  Raised := False;
  try
    TripleCurrency(600000000000000);
  except
    on EIntOverflow do
      Raised := True;
  end;
  if not Raised then
    Fail('600000000000000 * 3 as a Currency', 'a number', 'reported as an overflow');
{$endif}
{$if not defined(CPUWASM) and not defined(CPUMIPS) and not defined(CPUM68K)}
  { there a division by 0 ends the program, on MIPS and m68k only under QEMU }
  Raised := False;
  try
    DivCutOff(5, Zero);
  except
    on EDivByZero do
      Raised := True;
  end;
  if not Raised then
    Fail('5 div Word($10000)', 'a number', 'reported as a division by 0');
{$endif}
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
  Loads;
  Ranges;
  Checked;
  Constants;
{$endif}
  Shifts;
  if Failures > 0 then
    Halt(1);
  WriteLn('arith ok');
end.
