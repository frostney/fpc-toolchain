{ %OPT=-O2 }
{ smoke-arith.pas: the smoke row <target>:arith (SMOKE_ARITH in toolchain.conf). Calculations with numbers near the ends
  of their types.
  - On most 64-bit processors, not PowerPC64, (A + B) div C was calculated in 32 bits when the result is a LongInt or a
    LongWord, so a sum that needs more was cut off first. A function as the divisor was called twice (3.3.1's patch
    0395, issue #265). 3.2.4 had the fault only in divisions without a sign and in calculations such as
    (A div B) and 255, and called no function twice (0053 of 3.2.4).
  - (A shl N) and $ffff was calculated in 32 bits, so a count from 32 to 47 did not give 0 (0395 of 3.3.1, issue #270).
  - An Int64 shifted right or divided by a power of 2 lost bits of its upper half on SPARC. On m68k, the shift left its
    parameter on the stack, so another call got wrong arguments (0396 and 0397, 3.2.4's 0054 and 0055, issue #267).
  - With overflow and range checks, the operations below with two numbers of one type have to raise an exception when
    the exact result does not fit, and only then. With overflow checks alone that is so for LongInt on a 32-bit
    processor and for Int64 and QWord on all. Many processors missed some or reported others. PowerPC64 divided a QWord
    by 2^64 - 2 and other constants of the form 2^64 - 2^N wrongly (3.3.1's patches 0398 to 0405, issues #75 and #266).
  - A number of a type such as 1..High(Int64), whose range has no negative numbers, was compared with an Int64 without
    looking at the sign. After some optimizations it was also divided so. A negative difference of two such numbers
    counted as a large one, and their quotient as a QWord. On 32-bit PowerPC, the negation lost the sign (0406 of 3.3.1,
    issue #269).
  - PowerPC64 loaded some constants from -4294967295 to -2147516417 as positive numbers (0407 of 3.3.1, issue #271).
  - Where Currency is an Int64 scaled by 10000, its div and mod gave numbers such as 0.0003 for 7.5 div 2, or did not
    compile, and LongInt of the Currency 7.5 was 0 on AArch64. High(Currency) was scaled twice. A product of constants
    was 0, and as the value of a typed constant it did not compile (0412 of 3.3.1, issue #272).
  - A conversion to LongInt without checks made a calculation with a check 32 bits wide, so the check reported results
    that fit, or the compiler stopped with an internal error (0413 of 3.3.1, issue #291).
  - A LongWord div -1 lost its sign. Low(Int64) div -1 was not reported when the compiler found both numbers, and did
    not compile in an inlined function. A number of 1..127 mod 1 did not compile. A number of -5000000000..-1 div -2 was
    never more than 0 in a comparison, and one of 1..High(QWord) div 2 always (0414 of 3.3.1, issue #273).
  - Next mod 1 calls Next and gives 0. As an operand, it stopped the compiler with an internal error, also when an
    inlined function gave the 1 or its operand (0415 of 3.3.1, issue #296).
  - Where Currency is an Int64, Currency(N) * 3 with a whole number N was 10000 times too small or too large (0416 of
    3.3.1, issue #298). A constant too large for such a Currency did not compile, or lost its overflow (0417).
  - A Currency times 1 or plus 0 stopped the compiler on AArch64 with overflow checks (0418 of 3.3.1 and 0060 of 3.2.4,
    issue #299).
  - A LongInt has to fill its 64-bit register with its sign. Low(LongInt) div -1 did not on RISC-V 64 and LoongArch64
    (0419 of 3.3.1, issue #292), and a negative number shr 0 did not on PowerPC64 and SPARC64 (0420 of 3.3.1 and 0061
    of 3.2.4, issue #293). A comparison or an Int64 then used a number that is 4294967296 too large.
    A LongWord has zeros there. One from 2147483648 on did not after shr 0 on LoongArch64 (0421, issue #305).
  - With overflow checks, -D of a Double and -(A / B) of Currency numbers raised EIntOverflow on PowerPC64 after an
    earlier overflow that the program had caught (0426 of 3.3.1 and 0063 of 3.2.4, issue #306).
  - With fast math, X - 2.5 - 1.5 gave a wrong number, or stopped the compiler, when an inlined function made X known
    (0423 of 3.3.1, issue #302).
  - A Single converted to Currency lost digits, and on x86 a Currency constant did (0424 of 3.3.1 and 0062 of 3.2.4,
    issue #303). A product of Currency numbers exactly between two amounts was rounded the wrong way on x86 (0425 of
    3.3.1, issue #304).
  - Where Currency is an Int64, a division by a 0 in the source gave Low(Currency), such as 2 / 0 (0427 of 3.3.1,
    issue #308). With variables it raises an exception or gives the processor's number.
  - With overflow checks, (-C) + 0 and 1 * (-C) of a Currency raised EIntOverflow on 64-bit Windows and SPARC64, since
    the check of the operation that is left out read the flags of the negation (0436 of 3.3.1 and 0066 of 3.2.4,
    issue #316).
  - With overflow checks, -N - 1 did not report the overflow of -N for the lowest N (0428 of 3.3.1, issue #300).
  - Sqr and Abs of a number that the compiler calculated from a variable, such as N mod 1, did not compile (0429 of
    3.3.1, issue #301).
  - The result of a calculation with numbers of a range such as -3000000000..100 was taken for a number of that
    range, so its comparison with a number outside was decided without calculating (0431 of 3.3.1, issue #297).
  - With overflow checks, a product of two numbers of a range such as 0..5000000000 could be larger than an Int64
    without an error, and did not compile on RISC-V 64 (0432 of 3.3.1, issue #312).
  - With overflow checks, 0 * -N and -N mod 1 did not report the overflow of -N, and -Low(Int64) of a constant was
    Low(Int64). 1 * Low(Int64) did not compile (0433 of 3.3.1, issue #307).
  - Where Currency is no Int64, a calculation with known amounts in an inlined function lost digits, and 10000 /
    Low(Int64) did not compile (0434 of 3.3.1, issue #308).
  - With a compiler that runs on ARM64, the lowest Currency in the source was 0.0001 too high (0434 of 3.3.1,
    issue #308).
  - The minus of a known 64-bit quotient stopped the compiler on i386 (0438 of 3.3.1 and 0068 of 3.2.4, issue #319).
  - With overflow checks, -D of a Double raised EIntOverflow on 32-bit PowerPC after a division by 0 that the program
    had caught (0439 of 3.3.1 and 0069 of 3.2.4, issue #320).
  - Where Currency is an Int64, Abs of one lost digits from 900719925474.0993 on (0440 of 3.3.1, issue #318).
  - Where Currency is an Int64, one divided by a Single or by a constant such as 1.5 was calculated as a Single (0441 of
    3.3.1, issue #325).
  - A calculation with Int64 or QWord constants had the smallest type for its value, so a product with a LongInt was
    calculated in 32 bits on a 32-bit processor (0442 of 3.3.1, issue #321).
  - QWord(3) + LongInt(-1) did not compile (0443 of 3.3.1, issue #329).
  - For 64-bit Windows, a compiler that runs on x86_64 Linux calculated constants with more digits than variables have
    (0444 of 3.3.1, issue #334).
  - Val and a number in the source could give the Single or Double beside the nearest one (0445 of 3.3.1, issue #338).
  - On 32-bit ARM without a unit for Doubles, the minus of a Double 0 was +0 (0446 of 3.3.1, issue #340).
  - Val gave 0 for an Extended of 1E4914 or more (0449 of 3.3.1, issue #350).
  Prints "arith ok", or each wrong value and exits with 1. }
{$mode objfpc}{$modeswitch typehelpers}{$Q-,R-}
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

{ numbers next to 2^Bits and -(2^Bits) }
procedure Near(Bits: LongInt; Below, Power, MinusPower, BelowMinusPower: Int64);
var
  Wanted: Int64;
begin
  Wanted := Int64(1) shl Bits;
  CheckInt('the constant ' + IntToStr(Wanted - 1), Below, Wanted - 1);
  CheckInt('the constant ' + IntToStr(Wanted), Power, Wanted);
  CheckInt('the constant ' + IntToStr(-Wanted), MinusPower, -Wanted);
  CheckInt('the constant ' + IntToStr(-Wanted - 1), BelowMinusPower, -Wanted - 1);
end;

procedure Loads;
begin
  Near(15, 32767, 32768, -32768, -32769);
  Near(16, 65535, 65536, -65536, -65537);
  Near(17, 131071, 131072, -131072, -131073);
  Near(18, 262143, 262144, -262144, -262145);
  Near(19, 524287, 524288, -524288, -524289);
  Near(20, 1048575, 1048576, -1048576, -1048577);
  Near(21, 2097151, 2097152, -2097152, -2097153);
  Near(22, 4194303, 4194304, -4194304, -4194305);
  Near(23, 8388607, 8388608, -8388608, -8388609);
  Near(24, 16777215, 16777216, -16777216, -16777217);
  Near(25, 33554431, 33554432, -33554432, -33554433);
  Near(26, 67108863, 67108864, -67108864, -67108865);
  Near(27, 134217727, 134217728, -134217728, -134217729);
  Near(28, 268435455, 268435456, -268435456, -268435457);
  Near(29, 536870911, 536870912, -536870912, -536870913);
  Near(30, 1073741823, 1073741824, -1073741824, -1073741825);
  Near(31, 2147483647, 2147483648, -2147483648, -2147483649);
  Near(32, 4294967295, 4294967296, -4294967296, -4294967297);
  Near(33, 8589934591, 8589934592, -8589934592, -8589934593);
  Near(34, 17179869183, 17179869184, -17179869184, -17179869185);
  Near(35, 34359738367, 34359738368, -34359738368, -34359738369);
  Near(36, 68719476735, 68719476736, -68719476736, -68719476737);
  Near(37, 137438953471, 137438953472, -137438953472, -137438953473);
  Near(38, 274877906943, 274877906944, -274877906944, -274877906945);
  Near(39, 549755813887, 549755813888, -549755813888, -549755813889);
  Near(40, 1099511627775, 1099511627776, -1099511627776, -1099511627777);
  Near(41, 2199023255551, 2199023255552, -2199023255552, -2199023255553);
  Near(42, 4398046511103, 4398046511104, -4398046511104, -4398046511105);
  Near(43, 8796093022207, 8796093022208, -8796093022208, -8796093022209);
  Near(44, 17592186044415, 17592186044416, -17592186044416, -17592186044417);
  Near(45, 35184372088831, 35184372088832, -35184372088832, -35184372088833);
  Near(46, 70368744177663, 70368744177664, -70368744177664, -70368744177665);
  Near(47, 140737488355327, 140737488355328, -140737488355328, -140737488355329);
  Near(48, 281474976710655, 281474976710656, -281474976710656, -281474976710657);
  Near(49, 562949953421311, 562949953421312, -562949953421312, -562949953421313);
  Near(50, 1125899906842623, 1125899906842624, -1125899906842624, -1125899906842625);
  Near(51, 2251799813685247, 2251799813685248, -2251799813685248, -2251799813685249);
  Near(52, 4503599627370495, 4503599627370496, -4503599627370496, -4503599627370497);
  Near(53, 9007199254740991, 9007199254740992, -9007199254740992, -9007199254740993);
  Near(54, 18014398509481983, 18014398509481984, -18014398509481984, -18014398509481985);
  Near(55, 36028797018963967, 36028797018963968, -36028797018963968, -36028797018963969);
  Near(56, 72057594037927935, 72057594037927936, -72057594037927936, -72057594037927937);
  Near(57, 144115188075855871, 144115188075855872, -144115188075855872, -144115188075855873);
  Near(58, 288230376151711743, 288230376151711744, -288230376151711744, -288230376151711745);
  Near(59, 576460752303423487, 576460752303423488, -576460752303423488, -576460752303423489);
  Near(60, 1152921504606846975, 1152921504606846976, -1152921504606846976, -1152921504606846977);
  Near(61, 2305843009213693951, 2305843009213693952, -2305843009213693952, -2305843009213693953);
  Near(62, 4611686018427387903, 4611686018427387904, -4611686018427387904, -4611686018427387905);
  Loaded(9223372036854775807, '9223372036854775807');
  Loaded(Low(Int64), '-9223372036854775808');
  Loaded(2147450880, '2147450880');
  Loaded(4294934528, '4294934528');
  Loaded(1234567890123456789, '1234567890123456789');
  Loaded(-2147516416, '-2147516416');
  Loaded(-2147516417, '-2147516417');
  Loaded(-3511627779, '-3511627779');
  Loaded(-4000000000, '-4000000000');
  Loaded(-4294934528, '-4294934528');
  Loaded(-4294967295, '-4294967295');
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

{$ifdef FPC_CURRENCY_IS_INT64}
function QuotientChecked(A, B: Currency): Currency;
begin
  Result := A div B;
end;

function RemainderChecked(A, B: Currency): Currency;
begin
  Result := A mod B;
end;
{$endif}

{ both numbers are known only after an optimization }
{$push}{$optimization constprop}
function KnownOverflow: Int64;
var
  A, B: Int64;
begin
  A := Low(Int64);
  B := -1;
  Result := A div B;
end;
{$pop}

{$push}{$inline on}
function InlinedQuotient(A, B: Int64): Int64; inline;
begin
  Result := A div B;
end;

function InlinedDivMinus1(A: Int64): Int64; inline;
begin
  Result := A div -1;
end;
{$pop}

{ the numbers have to be calculated, although the result is known }
function NextNumber: Int64;
begin
  Inc(Calls);
  Result := Calls;
end;

function OneMoreThanMod1: Int64;
begin
  Result := (NextNumber mod 1) + 1;
end;

function NegatedMod1: Int64;
begin
  Result := -(NextNumber mod 1);
end;

{ the compiler finds these numbers only when it inlines the functions }
{$push}{$inline on}
function InlinedNumber(A: Int64): Int64; inline;
begin
  Result := A;
end;

function NegatedModInlined1: Int64;
begin
  Result := -(NextNumber mod InlinedNumber(1));
end;

function OneMoreThanModInlined1: Int64;
begin
  Result := (NextNumber mod InlinedNumber(1)) + 1;
end;

function OneMoreThanDivInlined0(A: LongInt): Int64;
begin
  Result := (A div InlinedNumber(0)) + 1;
end;

{$Q+}
function InlinedLowestDiv: Int64;
begin
  Result := InlinedNumber(Low(Int64)) div -1;
end;
{$pop}

{ these are compiled with checks, and LowerProduct and LowerSum with none }
{$push}{$inline on}
function InlinedProduct(A, B: LongInt): Int64; inline;
begin
  Result := Int64(A) * B;
end;

function InlinedSum(A, B: LongInt): Int64; inline;
begin
  Result := Int64(A) + B;
end;
{$pop}

{ this one is compiled with a range check of its operands }
{$push}{$inline on}{$Q-,R+}
function InlinedRangeChecked(A: LongWord; B: LongInt): Int64; inline;
begin
  Result := A + B;
end;
{$pop}

{ here only the conversion has no check }
function LowerOfSum(A, B: LongInt): LongInt;
begin
  Result := LongInt((A + B) {$Q-}); {$Q+}
end;

function LowerOfMaskedSum(A, B, C: LongInt): LongInt;
begin
  Result := LongInt(((A + B) and C) {$Q-}); {$Q+}
end;

function LowerOfShiftedSum(A, B: LongInt): LongInt;
begin
  Result := LongInt(((A + B) shl 1) {$Q-}); {$Q+}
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

{ the same where an optimization puts something else in the place of the variable }
{$push}{$inline on}{$optimization loopunroll}
type
  generic TReplaced<TNumber, TPositiveNumber> = class
  public type
    PPositiveNumber = ^TPositiveNumber;
  public
    class var Shared, Other: TPositiveNumber;
    class function Value: TPositiveNumber; static; inline;
    { one load for two comparisons }
    class function LessThanLoaded(A: TNumber; B: PPositiveNumber): Boolean; static;
    { one address for two loads }
    class function LessThanShared(A: TNumber): Boolean; static;
    { the result of an inlined function }
    class function LessThanValue(A: TNumber): Boolean; static;
    class function DivValue(A: TNumber): TNumber; static;
    { a difference of two such numbers }
    class function DifferenceLess(A, B: TPositiveNumber): Boolean; static;
    class function SharedMinusOtherMinusOneLess: Boolean; static;
    class function CheckedDifference(A, B: TPositiveNumber): Int64; static;
  end;

class function TReplaced.Value: TPositiveNumber;
begin
  Result := Shared;
end;

class function TReplaced.LessThanLoaded(A: TNumber; B: PPositiveNumber): Boolean;
begin
  Result := (B^ > 5) and (A < B^);
end;

class function TReplaced.LessThanShared(A: TNumber): Boolean;
begin
  if Shared = 9 then
    Exit(False);
  Result := A < Shared;
end;

class function TReplaced.LessThanValue(A: TNumber): Boolean;
begin
  Result := A < Value;
end;

class function TReplaced.DivValue(A: TNumber): TNumber;
begin
  Result := A div Value;
end;

class function TReplaced.DifferenceLess(A, B: TPositiveNumber): Boolean;
begin
  Result := A - B < A;
end;

class function TReplaced.SharedMinusOtherMinusOneLess: Boolean;
begin
  Result := Shared - Other - 1 < Shared;
end;

{$push}{$Q+}
class function TReplaced.CheckedDifference(A, B: TPositiveNumber): Int64;
begin
  Result := A - B;
end;
{$pop}

{ constants in the copies of an unrolled loop }
function CountMoreLong(A: LongInt): LongInt;
var
  B: TPositiveLong;
begin
  Result := 0;
  for B := 1 to 3 do
    if A < B then
      Inc(Result);
end;

function SumOfQuotientsLong(A: LongInt): LongInt;
var
  B: TPositiveLong;
begin
  Result := 0;
  for B := 1 to 3 do
    Result := Result + A div B;
end;

{$if defined(CPU64) or defined(CPUWASM)}
{ a 32-bit processor has no loop with a counter of 64 bits }
function CountMore(A: Int64): LongInt;
var
  B: TPositive;
begin
  Result := 0;
  for B := 1 to 3 do
    if A < B then
      Inc(Result);
end;

function SumOfQuotients(A: Int64): Int64;
var
  B: TPositive;
begin
  Result := 0;
  for B := 1 to 3 do
    Result := Result + A div B;
end;
{$endif}
{$pop}

type
  TReplacedInt64 = specialize TReplaced<Int64, TPositive>;
  TReplacedLongInt = specialize TReplaced<LongInt, TPositiveLong>;

{ a bit-packed number, whose highest bit is no sign }
type
  TPacked = bitpacked record
    Large: 0..10000000000;
    Flag: Boolean;
    Small: 0..100000;
  end;

procedure PackedNumbers(const R: TPacked; A: Int64; B: LongInt); noinline;
begin
  CheckInt('the bit-packed 9000000000 - 7', R.Large + A, 8999999993);
  CheckInt('-7 < the bit-packed 9000000000', Ord(A < R.Large), 1);
  CheckInt('the bit-packed 9000000000 div -7', R.Large div A, -1285714285);
  CheckInt('the bit-packed 70000 - 7', R.Small + B, 69993);
  CheckInt('-7 < the bit-packed 70000', Ord(B < R.Small), 1);
{$ifndef CPUSPARC32}
  CheckInt('the bit-packed 70000 div -7', R.Small div B, -10000);
{$endif CPUSPARC32}
end;

{ the quotient and the remainder of two such numbers are signed numbers }
function QuotientMore(A, B: TPositive; C: LongInt): Boolean;
begin
  Result := A div B > C;
end;

function RemainderMore(A, B: TPositive; C: LongInt): Boolean;
begin
  Result := A mod B > C;
end;

function QuotientOfWordMore(A: TPositive; B: LongWord; C: LongInt): Boolean;
begin
  Result := A div B > C;
end;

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
  R: TPacked;
begin
  R.Large := 9000000000;
  R.Flag := False;
  R.Small := 70000;
  PackedNumbers(R, -7, -7);
  CheckInt('100 div 7 > -7', Ord(QuotientMore(100, 7, -7)), 1);
  CheckInt('100 mod 7 > -7', Ord(RemainderMore(100, 7, -7)), 1);
  CheckInt('100 div a LongWord 7 > -7', Ord(QuotientOfWordMore(100, 7, -7)), 1);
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
  TReplacedInt64.Shared := 7;
  TReplacedInt64.Other := 7;
  TReplacedLongInt.Shared := 7;
  TReplacedLongInt.Other := 7;
  for I := 0 to 1 do
  begin
    { -36 and 36 }
    A := 72 * I - 36;
    What := IntToStr(A);
    CheckInt(What + ' < a loaded 7', Ord(TReplacedInt64.LessThanLoaded(A, @TReplacedInt64.Shared)), 1 - I);
    CheckInt(What + ' < a shared 7', Ord(TReplacedInt64.LessThanShared(A)), 1 - I);
    CheckInt(What + ' < the value 7', Ord(TReplacedInt64.LessThanValue(A)), 1 - I);
    CheckInt(What + ' div the value 7', TReplacedInt64.DivValue(A), 10 * I - 5);
{$if defined(CPU64) or defined(CPUWASM)}
    CheckInt(What + ' < 1 to 3', CountMore(A), 3 - 3 * I);
    CheckInt(What + ' div 1 to 3', SumOfQuotients(A), 132 * I - 66);
{$endif}
    What := What + ' as a LongInt';
    CheckInt(What + ' < a loaded 7', Ord(TReplacedLongInt.LessThanLoaded(A, @TReplacedLongInt.Shared)), 1 - I);
    CheckInt(What + ' < a shared 7', Ord(TReplacedLongInt.LessThanShared(A)), 1 - I);
    CheckInt(What + ' < the value 7', Ord(TReplacedLongInt.LessThanValue(A)), 1 - I);
{$ifndef CPUSPARC32}
    CheckInt(What + ' div the value 7', TReplacedLongInt.DivValue(A), 10 * I - 5);
    CheckInt(What + ' div 1 to 3', SumOfQuotientsLong(A), 132 * I - 66);
{$endif CPUSPARC32}
    CheckInt(What + ' < 1 to 3', CountMoreLong(A), 3 - 3 * I);
  end;
  CheckInt('1 - 7 < 1', Ord(TReplacedInt64.DifferenceLess(1, 7)), 1);
  CheckInt('7 - 7 - 1 < 7', Ord(TReplacedInt64.SharedMinusOtherMinusOneLess), 1);
  CheckInt('1 - 7 with a check', TReplacedInt64.CheckedDifference(1, 7), -6);
  CheckInt('1 - 7 < 1 as a LongInt', Ord(TReplacedLongInt.DifferenceLess(1, 7)), 1);
  CheckInt('7 - 7 - 1 < 7 as a LongInt', Ord(TReplacedLongInt.SharedMinusOtherMinusOneLess), 1);
  CheckInt('1 - 7 as a LongInt with a check', TReplacedLongInt.CheckedDifference(1, 7), -6);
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

function LowerProduct(A, B: LongInt): LongInt;
begin
  Result := LongInt(InlinedProduct(A, B));
end;

function LowerSum(A, B: LongInt): LongInt;
begin
  Result := LongInt(InlinedSum(A, B));
end;

function LowerOfRangeChecked(A: LongWord; B: LongInt): LongInt;
begin
  Result := LongInt(InlinedRangeChecked(A, B));
end;

procedure Conversions;
begin
  try
    CheckInt('the lower half of 65536 * 65537', LowerProduct(65536, 65537), 65536);
    CheckInt('the lower half of High(LongInt) + 1', LowerSum(High(LongInt), 1), Low(LongInt));
    CheckInt('the lower half of 4000000000 + 1', LowerOfRangeChecked(4000000000, 1), -294967295);
{$ifdef CPU64}
    { a 32-bit processor adds in 32 bits, and there this is an overflow }
    CheckInt('LongInt(High(LongInt) + 1)', LowerOfSum(High(LongInt), 1), Low(LongInt));
    CheckInt('LongInt((High(LongInt) + 1) and -1)', LowerOfMaskedSum(High(LongInt), 1, -1), Low(LongInt));
    CheckInt('LongInt((High(LongInt) + 2) shl 1)', LowerOfShiftedSum(High(LongInt), 2), 2);
{$endif}
  except
    on E: Exception do
      Fail('a conversion to LongInt without checks', E.ClassName, 'a number');
  end;
end;

{ divisions by 1 and -1 }
type
  TSmallPositive = 1..127;
  TSmallNegative = -9..-1;
  TNegative = -5000000000..-1;
  TLargePositive = 1..5000000000;
  TOverLongInt = 1..3000000000;
  TPositiveQWord = 1..High(QWord);
  { a type of its own, with a routine }
  TDistance = type Int64;
  TDistanceHelper = type helper for TDistance
    function Twice: Int64;
  end;

function TDistanceHelper.Twice: Int64;
begin
  Result := Self * 2;
end;

function WordDivMinus1(A: LongWord): Int64;
begin
  Result := A div -1;
end;

function QWordDivMinus1(A: QWord): Int64;
begin
  Result := A div -1;
end;

function SmallMod1(A: TSmallPositive): LongInt;
begin
  Result := A mod 1;
end;

function SmallNegativeMod1(A: TSmallNegative): LongInt;
begin
  Result := A mod 1;
end;

{$push}{$R+}
function LargeMod1TimesMinus3(A: TLargePositive): Int64;
begin
  Result := (A mod 1) * (-3);
end;
{$pop}

{$push}{$inline on}
function HundredthPlus1(A: TNegative): Int64; inline;
begin
  Result := (A div 100) + 1;
end;
{$pop}

function DivMinus1IsPositive(A: TNegative): Boolean;
begin
  Result := (A div -1) > 0;
end;

function DivMinus2IsPositive(A: TNegative): Boolean;
begin
  Result := (A div -2) > 0;
end;

{ the quotient and the remainder of a number from 1 can be 0 }
function HalfIsPositive(A: TOverLongInt): Boolean;
begin
  Result := (A div 2) > 0;
end;

function RestOfHalfIsPositive(A: TOverLongInt): Boolean;
begin
  Result := (A mod 2) > 0;
end;

function HalfOfQWordIsPositive(A: TPositiveQWord): Boolean;
begin
  Result := (A div 2) > 0;
end;

function RestOfHalfOfQWordIsPositive(A: TPositiveQWord): Boolean;
begin
  Result := (A mod 2) > 0;
end;

{ twice a quotient or remainder can be more than the highest number of the operands }
function TwiceQuotientIsMore(A, B: TLargePositive): Boolean;
begin
  Result := (A div B) * 2 > 5000000000;
end;

function TwiceRemainderIsMore(A, B: TLargePositive): Boolean;
begin
  Result := (A mod B) * 2 > 5000000000;
end;

function TwiceQuotientBy1IsMore(A: TLargePositive): Boolean;
begin
  Result := (A div 1) * 2 > 5000000000;
end;

function TwiceKnownRemainderIsMore(A: TLargePositive): Boolean;
begin
  Result := (A mod 4999999999) * 2 > 5000000000;
end;

function TwiceDistance(A, B: TDistance): Int64;
begin
  Result := (A div B).Twice + (A mod B).Twice;
end;

{ KnownOverflow without a check }
{$push}{$optimization constprop}
function KnownLowestDiv: Int64;
var
  A, B: Int64;
begin
  A := Low(Int64);
  B := -1;
  Result := A div B;
end;
{$pop}

procedure Ones;
begin
  CheckInt('4000000000 div -1', WordDivMinus1(4000000000), -4000000000);
  CheckInt('the QWord 5000000000 div -1', QWordDivMinus1(5000000000), -5000000000);
  CheckInt('100 of 1..127 mod 1', SmallMod1(100), 0);
  CheckInt('-7 of -9..-1 mod 1', SmallNegativeMod1(-7), 0);
  CheckInt('5 of 1..5000000000 mod 1 * -3', LargeMod1TimesMinus3(5), 0);
  CheckInt('-50 of -5000000000..-1 div 100 + 1', HundredthPlus1(-50), 1);
  CheckInt('-50 of -5000000000..-1 div -1 > 0', Ord(DivMinus1IsPositive(-50)), 1);
  CheckInt('-50 of -5000000000..-1 div -2 > 0', Ord(DivMinus2IsPositive(-50)), 1);
  CheckInt('1 of 1..3000000000 div 2 > 0', Ord(HalfIsPositive(1)), 0);
  CheckInt('2 of 1..3000000000 mod 2 > 0', Ord(RestOfHalfIsPositive(2)), 0);
  CheckInt('1 of 1..High(QWord) div 2 > 0', Ord(HalfOfQWordIsPositive(1)), 0);
  CheckInt('2 of 1..High(QWord) mod 2 > 0', Ord(RestOfHalfOfQWordIsPositive(2)), 0);
  CheckInt('(4000000000 div 1) * 2 > 5000000000', Ord(TwiceQuotientIsMore(4000000000, 1)), 1);
  CheckInt('(4000000000 mod 5000000000) * 2 > 5000000000', Ord(TwiceRemainderIsMore(4000000000, 5000000000)), 1);
  CheckInt('(4000000000 div the constant 1) * 2 > 5000000000', Ord(TwiceQuotientBy1IsMore(4000000000)), 1);
  CheckInt('(4000000000 mod the constant 4999999999) * 2 > 5000000000', Ord(TwiceKnownRemainderIsMore(4000000000)), 1);
  CheckInt('Twice of 17 div 5 and of 17 mod 5', TwiceDistance(17, 5), 10);
  Calls := 0;
  CheckInt('NextNumber mod 1 + 1', OneMoreThanMod1, 1);
  CheckInt('-(NextNumber mod 1)', NegatedMod1, 0);
  CheckInt('-(NextNumber mod an inlined 1)', NegatedModInlined1, 0);
  CheckInt('NextNumber mod an inlined 1 + 1', OneMoreThanModInlined1, 1);
  CheckInt('the calls of NextNumber', Calls, 4);
{$if not defined(CPUI386) and not defined(CPUX86_64)}
  { an x86 processor reports it also without a check }
  CheckInt('Low(Int64) div -1 of known numbers', KnownLowestDiv, Low(Int64));
{$endif}
end;

{$ifdef FPC_CURRENCY_IS_INT64}
procedure CheckCurrency(const What: string; Got, Wanted: Currency);
begin
  if Got <> Wanted then
    Fail(What, CurrToStr(Got), CurrToStr(Wanted));
end;

const
  ConstantAmount = Currency(7.5);
  TypedProduct: Currency = ConstantAmount * 2;
  TypedSum: Currency = ConstantAmount + 1;

function Quotient(A, B: Currency): Currency;
begin
  Result := A div B;
end;

function Remainder(A, B: Currency): Currency;
begin
  Result := A mod B;
end;

function QuotientByLong(A: Currency; B: LongInt): Currency;
begin
  Result := A div B;
end;

function RemainderByQWord(A: Currency; B: QWord): Currency;
begin
  Result := A mod B;
end;

function RemainderOfLong(A: LongInt; B: Currency): Currency;
begin
  Result := A mod B;
end;

function RemainderIsMore(A, B, C: Currency): Boolean;
begin
  Result := A mod B > C;
end;

function QuotientAndRemainder(A, B: Currency): Currency;
begin
  Result := (A div B) * B + A mod B;
end;

function WholeQuotient(A, B: Currency): Int64;
begin
  Result := LongInt(Trunc(A div B));
end;

function WholeRemainder(A, B: Currency): Word;
begin
  Result := Word(Trunc(A mod B));
end;

function WholeNumber(A: Currency): LongInt;
begin
  Result := LongInt(Trunc(A));
end;

{ a conversion that is written out cuts the number off, also with a range check }
{$push}{$R+}
function LowByte(A: Currency): Byte;
begin
  Result := Byte(Trunc(A));
end;
{$pop}

{$push}{$inline on}
function InlinedTwice(A, B: Currency): Currency; inline;
begin
  Result := (A div B) * 2;
end;

function InlinedIsRemainder(A, B, C: Currency): Boolean; inline;
begin
  Result := (A mod B) = C;
end;

function InlinedAmount(A: Currency): Currency; inline;
begin
  Result := A;
end;

function OneMoreThanModCent(A: Currency): Currency;
begin
  Result := (A mod InlinedAmount(0.0001)) + 1;
end;

{$Q+}
function InlinedNegated(A: Currency): Currency; inline;
begin
  Result := -A;
end;

function LowestNegatedTwice: Currency;
begin
  Result := -InlinedNegated(Low(Currency));
end;

function InlinedWhole(N: Int64): Currency; inline;
begin
  Result := N;
end;

{ these whole numbers are too large for a Currency. In the source they would be refused }
function CheckedTooLarge: Currency;
begin
  Result := InlinedWhole(922337203685478);
end;

function CheckedLowestPlus(C: Currency): Currency;
begin
  Result := InlinedWhole(Low(Int64)) + C;
end;

{$Q-}
function InlinedDifference(A, B: Currency): Currency; inline;
begin
  Result := A - B;
end;

function InlinedWholeDiv(N: Int64; A: Currency): Currency; inline;
begin
  Result := N div A;
end;

function InlinedWholeTimes(N: Int64; A: Currency): Currency; inline;
begin
  Result := N * A;
end;

function LowestFrom0: Currency;
begin
  Result := InlinedDifference(0, Low(Currency));
end;

function LowestDivAmount: Currency;
begin
  Result := InlinedWholeDiv(Low(Int64), 1);
end;

function LowestTimesAmount: Currency;
begin
  Result := InlinedWholeTimes(Low(Int64), 2);
end;
{$pop}

procedure Currencies;
var
  A: Currency;
begin
  CheckInt('LongInt(300000 div 2)', WholeQuotient(300000, 2), 150000);
  CheckInt('Word(7.5 mod 2)', WholeRemainder(7.5, 2), 1);
  CheckInt('LongInt of the Currency 300000', WholeNumber(300000), 300000);
  CheckInt('Byte of the Currency 300.5', LowByte(300.5), 44);
  CheckCurrency('(7.5 div 2) * 2 in an inlined function', InlinedTwice(7.5, 2), 6);
  CheckInt('7.5 mod 2 = 1.5 in an inlined function', Ord(InlinedIsRemainder(7.5, 2, 1.5)), 1);
  CheckCurrency('0 - Low(Currency) without a check', LowestFrom0, Low(Currency));
  CheckCurrency('Low(Int64) div the Currency 1 without a check', LowestDivAmount, 0);
  CheckCurrency('Low(Int64) * the Currency 2 without a check', LowestTimesAmount, 0);
  A := 7.5;
  CheckCurrency('7.5 div 2', Quotient(A, 2), 3);
  CheckCurrency('7.5 mod 2', Remainder(A, 2), 1.5);
  CheckCurrency('-7.5 div 2', Quotient(-A, 2), -3);
  CheckCurrency('-7.5 mod 2', Remainder(-A, 2), -1.5);
  CheckCurrency('7.5 div 0.7', Quotient(A, 0.7), 10);
  CheckCurrency('7.5 mod 0.7', Remainder(A, 0.7), 0.5);
  CheckCurrency('7.5 div the constant 2', A div 2, 3);
  CheckCurrency('7.5 mod the constant 2', A mod 2, 1.5);
  CheckCurrency('7.5 div the LongInt 2', QuotientByLong(A, 2), 3);
  CheckCurrency('7.5 mod the QWord 2', RemainderByQWord(A, 2), 1.5);
  CheckCurrency('the LongInt 17 mod 7.5', RemainderOfLong(17, A), 2);
  CheckCurrency('the constants 7.5 mod 2', Currency(7.5) mod 2, 1.5);
  CheckCurrency('(7.5 div 2) * 2 + 7.5 mod 2', QuotientAndRemainder(A, 2), A);
  CheckInt('7.5 mod 2 > 1', Ord(RemainderIsMore(A, 2, 1)), 1);
  CheckInt('7.5 mod 2 > 1.5', Ord(RemainderIsMore(A, 2, 1.5)), 0);
  A := -922337203685477.5807;
  CheckCurrency('-922337203685477.5807 div 10000', Quotient(A, 10000), -92233720368);
  CheckCurrency('-922337203685477.5807 mod 10000', Remainder(A, 10000), -5477.5807);
  A := 2;
  CheckCurrency('High(Currency) mod 2', High(Currency) mod A, 1.5807);
  CheckCurrency('Low(Currency) mod 2', Low(Currency) mod A, -1.5808);
  CheckCurrency('2 div High(Currency)', A div High(Currency), 0);
  CheckCurrency('the typed constant 7.5 * 2', TypedProduct, 15);
  CheckCurrency('the typed constant 7.5 + 1', TypedSum, 8.5);
  CheckCurrency('5.5 mod an inlined 0.0001 + 1', OneMoreThanModCent(5.5), 1);
end;
{$endif}

{$push}{$inline on}{$optimization fastmath}
function DifferenceMinusConstant(X, Y: Double): Double; inline;
begin
  Result := (X - Y) - 1.5;
end;

function Ten(const Name: string; A, B: Double): LongInt;
begin
  Result := Round((A + B) * 10);
  if Name = '' then
    Inc(Result);
end;

procedure KnownDifferences;
begin
  CheckInt('(2.5 - 2.5 - 1.5) * 10 with fast math', Ten('a', DifferenceMinusConstant(2.5, 2.5), 0), -15);
  CheckInt('(4.5 - 2.5 - 1.5) * 10 with fast math', Ten('a', 0, DifferenceMinusConstant(4.5, 2.5)), 5);
end;
{$pop}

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
{$ifdef FPC_CURRENCY_IS_INT64}
    CheckCurrency('-7.5 div 2 with a check', QuotientChecked(-7.5, 2), -3);
    CheckCurrency('-7.5 mod 2 with a check', RemainderChecked(-7.5, 2), -1.5);
{$endif}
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
{$ifdef FPC_CURRENCY_IS_INT64}
  Raised := False;
  try
    TripleCurrency(600000000000000);
  except
    on EIntOverflow do
      Raised := True;
  end;
  if not Raised then
    Fail('600000000000000 * 3 as a Currency', 'a number', 'reported as an overflow');
  Raised := False;
  try
    QuotientChecked(600000000000000 + Zero, 0.5);
  except
    on EIntOverflow do
      Raised := True;
  end;
  if not Raised then
    Fail('600000000000000 div 0.5 as a Currency', 'a number', 'reported as an overflow');
{$endif}
  Raised := False;
  try
    I := KnownOverflow;
  except
    on EIntOverflow do
      Raised := True;
    on EDivByZero do
      Raised := True;
  end;
  if not Raised then
    Fail('Low(Int64) div -1 of known numbers', IntToStr(I), 'reported as an overflow');
  Raised := False;
  try
    I := InlinedQuotient(Low(Int64), -1);
  except
    on EIntOverflow do
      Raised := True;
    on EDivByZero do
      Raised := True;
  end;
  if not Raised then
    Fail('Low(Int64) div -1 in an inlined function', IntToStr(I), 'reported as an overflow');
  Raised := False;
  try
    I := InlinedDivMinus1(Low(Int64));
  except
    on EIntOverflow do
      Raised := True;
  end;
  if not Raised then
    Fail('Low(Int64) div the constant -1 in an inlined function', IntToStr(I), 'reported as an overflow');
  Raised := False;
  try
    I := InlinedLowestDiv;
  except
    on EIntOverflow do
      Raised := True;
    on EDivByZero do
      Raised := True;
  end;
  if not Raised then
    Fail('the inlined Low(Int64) div -1', IntToStr(I), 'reported as an overflow');
{$ifdef FPC_CURRENCY_IS_INT64}
  Raised := False;
  try
    LowestNegatedTwice;
  except
    on EIntOverflow do
      Raised := True;
  end;
  if not Raised then
    Fail('-(-Low(Currency)) in an inlined function', 'a number', 'reported as an overflow');
  Raised := False;
  try
    CheckedTooLarge;
  except
    on EIntOverflow do
      Raised := True;
  end;
  if not Raised then
    Fail('922337203685478 as a Currency', 'a number', 'reported as an overflow');
  Raised := False;
  try
    CheckedLowestPlus(1);
  except
    on EIntOverflow do
      Raised := True;
  end;
  if not Raised then
    Fail('Low(Int64) + 1 as a Currency', 'a number', 'reported as an overflow');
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
  Raised := False;
  try
    OneMoreThanDivInlined0(5);
  except
    on EDivByZero do
      Raised := True;
  end;
  if not Raised then
    Fail('5 div an inlined 0 + 1', 'a number', 'reported as a division by 0');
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

{ a Currency is a number times 10000 }
function Scaled(C: Currency): Int64;
begin
  Result := PInt64(@C)^;
end;

function ConvertedTimes3(N: LongInt): Currency;
begin
  Result := Currency(N) * 3;
end;

function ProductOfConverted(N, M: LongInt): Currency;
begin
  Result := Currency(N) * Currency(M);
end;

function ConvertedTimes(N: LongInt; C: Currency): Currency;
begin
  Result := Currency(N) * C;
end;

function ConvertedTimesIsMore(N: LongInt; C, D: Currency): Boolean;
begin
  Result := Currency(N) * C > D;
end;

function ConvertedQuotientPlus(N, M: LongInt; C: Currency): Currency;
begin
  Result := Currency(N) / Currency(M) + C;
end;

function ConvertedTimesConstantTimes(N: Int64; C: Currency): Currency;
begin
  Result := N * Currency(1) * C;
end;

function TimesConvertedTimesConstant(N: Int64; C: Currency): Currency;
begin
  Result := C * (N * Currency(1));
end;

{$push}{$Q+}
function CheckedSquare(N: LongInt): Currency;
begin
  Result := Currency(N) * N;
end;

function CheckedTimes1(C: Currency): Currency;
begin
  Result := C * 1;
end;

function CheckedPlus0(C: Currency): Currency;
begin
  Result := C + 0;
end;

function Checked0Times(N: LongInt): Currency;
begin
  Result := Currency(0) * N;
end;
{$pop}

procedure ConvertedToCurrency;
begin
  CheckInt('Currency(7) * 3 * 10000', Scaled(ConvertedTimes3(7)), 210000);
  CheckInt('Currency(7) * Currency(-3) * 10000', Scaled(ProductOfConverted(7, -3)), -210000);
  CheckInt('Currency(7) * 2.5 * 10000', Scaled(ConvertedTimes(7, 2.5)), 175000);
  CheckInt('Currency(7) * 2.5 > 17', Ord(ConvertedTimesIsMore(7, 2.5, 17)), 1);
  CheckInt('Currency(7) * 2.5 > 18', Ord(ConvertedTimesIsMore(7, 2.5, 18)), 0);
  CheckInt('(Currency(7) / Currency(4) + 2.5) * 10000', Scaled(ConvertedQuotientPlus(7, 4, 2.5)), 42500);
{$if FPC_FULLVERSION >= 30300}
  { 3.2.4 gives 0 on ARM }
  CheckInt('20 * Currency(1) * 0.5 * 10000', Scaled(ConvertedTimesConstantTimes(20, 0.5)), 100000);
  CheckInt('0.5 * (20 * Currency(1)) * 10000', Scaled(TimesConvertedTimesConstant(20, 0.5)), 100000);
{$endif}
  CheckInt('Currency(7) * 7 * 10000 with a check', Scaled(CheckedSquare(7)), 490000);
  CheckInt('2.5 * 1 * 10000 with a check', Scaled(CheckedTimes1(2.5)), 25000);
  CheckInt('(2.5 + 0) * 10000 with a check', Scaled(CheckedPlus0(2.5)), 25000);
  CheckInt('Currency(0) * 7 * 10000 with a check', Scaled(Checked0Times(7)), 0);
end;

{ A LongInt in a register of 64 bits }

function ShiftedWide(A, N: LongInt): Int64;
begin
  Result := LongInt(A shr N);
end;

function ShiftedNegative(A, N: LongInt): Boolean;
begin
  Result := LongInt(A shr N) < 0;
end;

function ShiftedItself(A, N: LongInt): Int64;
begin
  A := A shr N;
  Result := A;
end;

function ShiftedWord(A, N: LongWord): Int64;
begin
  Result := LongWord(A shr N);
end;

function ShiftedLess(A, N, B: LongWord): Boolean;
begin
  Result := (A shr N) < B;
end;

{$if defined(CPU64) and not defined(CPUX86_64) and not defined(CPUSPARC64)}
function QuotientWide(A, B: LongInt): Int64;
begin
  Result := LongInt(A div B);
end;

function QuotientNegative(A, B: LongInt): Boolean;
begin
  Result := LongInt(A div B) < 0;
end;
{$endif}

procedure Widened;
var
  None: LongInt;
begin
  None := LongInt(Zero);
  CheckInt('Int64(-5 shr 0)', ShiftedWide(-5, None), -5);
  CheckInt('-5 shr 0 < 0', Ord(ShiftedNegative(-5, None)), 1);
  CheckInt('A := -5 shr 0', ShiftedItself(-5, None), -5);
  CheckInt('Int64(-5 shr 1)', ShiftedWide(-5, None + 1), 2147483645);
  CheckInt('Int64(-5 shr 31)', ShiftedWide(-5, None + 31), 1);
  CheckInt('Int64(LongWord(4294967291) shr 0)', ShiftedWord(LongWord(-5), Zero), 4294967291);
  CheckInt('LongWord(4294967291) shr 0 < 4294967292', Ord(ShiftedLess(LongWord(-5), Zero, LongWord(-4))), 1);
{ x86 processors stop at the first division. For SPARC64, QEMU's sdiv gives wrong quotients for negative numbers }
{$if defined(CPU64) and not defined(CPUX86_64) and not defined(CPUSPARC64)}
  CheckInt('Int64(LongInt(Low(LongInt) div -1))', QuotientWide(Low(LongInt), None - 1), Low(LongInt));
  CheckInt('LongInt(Low(LongInt) div -1) < 0', Ord(QuotientNegative(Low(LongInt), None - 1)), 1);
  CheckInt('Int64(LongInt(-7 div 2))', QuotientWide(-7, None + 2), -3);
{$endif}
end;

{ A negation of a number with a fraction has no overflow, also after a calculation that had one. 3.2.4 reports no
  overflow of a 64-bit calculation on SPARC64 (issue #266, 3.3.1's patch 0401), so there is none to follow there }

{$if (FPC_FULLVERSION >= 30300) or not defined(CPUSPARC64)}
{$push}{$Q+}
function OverflowCaught: Boolean;
var
  Most: Int64;
begin
  Most := High(Int64) - Zero;
  Result := False;
  try
    Most := Most * 2;
    CheckInt('High(Int64) * 2', Most, 0);
  except
    on EIntOverflow do
      Result := True;
  end;
end;

procedure NegatedAfterOverflow;
var
  D: Double;
  A, B: Currency;
  Step: string;
begin
  D := 1.5 + Zero;
  A := 7.5 + Zero;
  B := 2.5 + Zero;
  Step := '-D';
  try
    CheckInt('High(Int64) * 2 raises', Ord(OverflowCaught), 1);
    D := -D;
    CheckInt('-D after an overflow', Round(D * 10), -15);
    Step := '-(A / B)';
    CheckInt('High(Int64) * 2 raises again', Ord(OverflowCaught), 1);
    D := -(A / B);
    CheckInt('-(A / B) after an overflow', Round(D * 10), -30);
  except
    on E: Exception do
      CheckInt(Step + ' after an overflow raises ' + E.ClassName, 1, 0);
  end;
end;
{$pop}
{$endif}

{ the code generator leaves these additions and products out, so they have no check of their own. The negation has one }
{$push}{$Q+}
procedure LeftOut;
var
  C: Currency;
  I: LongInt;
  Step: string;

  procedure Raises(Operation: LongInt; const What: string);
  begin
    try
      case Operation of
        0: C := (-C) + LongInt(0);
        1: C := (-C) * LongInt(1);
        2: C := (-C) * Currency(0);
      end;
      Fail(What, 'a number', 'EIntOverflow');
    except
      on EIntOverflow do;
    end;
  end;

begin
  I := -5 - LongInt(Zero);
  C := I * 0.5;
  Step := '(-C) + 0';
  try
    CheckInt(Step, Scaled((-C) + LongInt(0)), 25000);
    Step := '(-C) - 0';
    CheckInt(Step, Scaled((-C) - LongInt(0)), 25000);
    Step := '1 * (-C)';
    CheckInt(Step, Scaled(LongInt(1) * (-C)), 25000);
    Step := '(-C) * 0';
    CheckInt(Step, Scaled((-C) * Currency(0)), 0);
    Step := '(-I) * Currency(0)';
    CheckInt(Step, Scaled((-I) * Currency(0)), 0);
  except
    on E: Exception do
      Fail(Step + ' of the Currency -2.5', E.ClassName, 'a number');
  end;
{$ifdef FPC_CURRENCY_IS_INT64}
  PInt64(@C)^ := Low(Int64);
  Raises(0, '-Low(Currency) + 0');
  Raises(1, '-Low(Currency) * 1');
  Raises(2, '-Low(Currency) * 0');
{$endif}
end;
{$pop}

{ a Currency is a number times 10000: 79997.5 has 24 bits or fewer, 799975000 more }
function PlusConstant(C: Currency): Currency;
begin
  Result := C + 79997.5;
end;

{ not where Currency is an Int64: 3.2.4 rounds the quotient to an amount first, and 3.3.1 calculates with a Double }
{$if not defined(FPC_CURRENCY_IS_INT64) and (defined(CPUI386) or defined(CPUX86_64))}
function QuotientTimes(A, B, C: Currency): Currency;
begin
  Result := A / B * C;
end;

function TimesTimes(A, B: Currency; N: LongInt): Currency;
begin
  Result := A * B * N;
end;
{$endif}

function TimesItself(C: Currency): Currency;
begin
  Result := C * C;
end;

function TimesConstant(C: Currency): Currency;
begin
  Result := 1.3 * C;
end;

procedure ScaledSingles;
var
  S: Single;
  C: Currency;
begin
  S := 79997.5;
  C := S;
  CheckInt('the Single 79997.5 as a Currency, times 10000', Scaled(C), 799975000);
  CheckInt('(2.5 + 79997.5) * 10000', Scaled(PlusConstant(2.5)), 800000000);
  CheckInt('the Currency 79997.5 = 79997.5', Ord(C = 79997.5), 1);
  { Before the division by 10000, this product is above 2^64. 3.2.4 does not compile it with constants, and gives
    another number where Currency is an Int64. }
{$if FPC_FULLVERSION >= 30300}
  CheckInt('500000.5 * 500000.5 * 10000', Scaled(Currency(500000.5) * Currency(500000.5)), 2500005000002500);
{$endif}
{$if (FPC_FULLVERSION >= 30300) or not defined(FPC_CURRENCY_IS_INT64)}
  CheckInt('C * C * 10000 for 500000.5', Scaled(TimesItself(500000.5)), 2500005000002500);
{$endif}
  CheckInt('-2.1705 * 1.3 * 10000', Scaled(TimesConstant(-2.1705)), -28216);
{$if not defined(FPC_CURRENCY_IS_INT64) and (defined(CPUI386) or defined(CPUX86_64))}
  CheckInt('0.0005 / 2 * 3 * 10000', Scaled(QuotientTimes(0.0005, 2, 3)), 8);
  CheckInt('-1.15 * -101.1718 * 25 * 10000', Scaled(TimesTimes(Zero - 1.15, -101.1718, Zero + 25)), 29086892);
{$endif}
end;

{ A division by a 0 that the compiler sees does what it does with variables. In WebAssembly it ends the program, as on
  MIPS under QEMU. Where Currency is no Int64, the compiler refuses 2 / 0. }
{$if (FPC_FULLVERSION >= 30300) and defined(FPC_CURRENCY_IS_INT64) and not defined(CPUWASM) and not defined(CPUMIPS)}
const
  KnownTwo = Int64(2);
  KnownMinusOne = Int64(-1);
  KnownTenThousand = Currency(10000);
  KnownMinusMoney = Currency(-1);
  KnownNoMoney = Currency(0);

function DividedByKnownZero(Index: LongInt): Currency;
begin
  case Index of
    0: Result := 2 / 0;
    1: Result := KnownMinusMoney / 0;
    2: Result := KnownTwo / (KnownMinusOne div KnownTenThousand);
    3: Result := (0 * KnownMinusMoney) / KnownNoMoney;
  end;
end;

function DividedByZero(Index: LongInt; Two, MinusOne, None: Int64;
  TenThousand, MinusMoney, NoMoney: Currency): Currency;
begin
  case Index of
    0: Result := Two / None;
    1: Result := MinusMoney / None;
    2: Result := Two / (MinusOne div TenThousand);
    3: Result := (None * MinusMoney) / NoMoney;
  end;
end;

function QuotientByZero(Index: LongInt; Known: Boolean): string;
var
  C: Currency;
begin
  try
    if Known then
      C := DividedByKnownZero(Index)
    else
      C := DividedByZero(Index, 2, -1, 0, 10000, -1, 0);
    Result := IntToStr(Scaled(C));
  except
    on E: Exception do
      Result := E.ClassName;
  end;
end;

procedure DivisionsByZero;
const
  Divisions: array[0..3] of string = ('2 / 0', 'Currency(-1) / 0', '2 / (-1 div Currency(10000))',
    '0 * Currency(-1) / Currency(0)');
var
  I: LongInt;
begin
  for I := 0 to High(Divisions) do
    if QuotientByZero(I, True) <> QuotientByZero(I, False) then
      Fail(Divisions[I] + ' as a Currency', QuotientByZero(I, True), QuotientByZero(I, False) + ' as with variables');
end;
{$else}
procedure DivisionsByZero;
begin
end;
{$endif}

{$if FPC_FULLVERSION >= 30300}
{$push}{$Q+}
function NegatedMinus1(N: Int64): Int64;
begin
  Result := -N - 1;
end;

function NegatedLongIntMinus1(N: LongInt): LongInt;
begin
  Result := LongInt(-N) - 1;
end;
{$pop}

{ -N - 1 is not N, except for the lowest N: there -N overflows }
procedure Negated;
begin
  CheckInt('-5 - 1', NegatedMinus1(5), -6);
  CheckInt('-High(Int64) - 1', NegatedMinus1(High(Int64)), Low(Int64));
  CheckInt('-(-1) - 1', NegatedLongIntMinus1(-1), 0);
  try
    CheckInt('the overflow of -Low(Int64) - 1', NegatedMinus1(Low(Int64)), 0);
    Fail('-Low(Int64) - 1', 'not reported', 'EIntOverflow');
  except
    on EIntOverflow do;
  end;
end;

function SquareOfRemainder(N: Int64): Int64;
begin
  Result := Sqr(N mod 1);
end;

function SquareOfSmallRemainder(N: SmallInt): SmallInt;
begin
  Result := Sqr(SmallInt(N mod 1));
end;

function SquareOfSum(N: Int64): Int64;
begin
  Result := Sqr((N mod 1) + 3) * 2;
end;

function AbsOfDifference(N: Int64): Int64;
begin
  Result := Abs((N mod 1) - 3) * 2;
end;

{ N mod 1 is 0 for each N, so the compiler knows these results }
procedure SquaresOfKnown;
begin
  CheckInt('Sqr(5 mod 1)', SquareOfRemainder(5), 0);
  CheckInt('Sqr(SmallInt(5 mod 1))', SquareOfSmallRemainder(5), 0);
  CheckInt('Sqr(5 mod 1 + 3) * 2', SquareOfSum(5), 18);
  CheckInt('Abs(5 mod 1 - 3) * 2', AbsOfDifference(5), 6);
end;

type
  TBelowHundred = -3000000000..100;
  TSize = 0..5000000000;
  TFarBelow = -5000000000..-1;

{$push}{$Q+}{$R+}
function FiveMoreThanTwice(A: TBelowHundred): Int64; inline;
begin
  Result := 5 + A * 2;
end;
{$pop}

{ an operator can give a number outside the range of its operands, and the comparison has to see it }
procedure OutsideRange(A: TBelowHundred; B: TSize; C: TFarBelow);
begin
  CheckInt('100 * 2 > 150', Ord(A * 2 > 150), 1);
  CheckInt('100 + 50 > 100', Ord(A + 50 > 100), 1);
  CheckInt('100 - -100 > 100', Ord(A - (-A) > 100), 1);
  CheckInt('100 xor 200 > 100', Ord(A xor 200 > 100), 1);
  CheckInt('100 or 4096 > 100', Ord(A or 4096 > 100), 1);
  CheckInt('5000000000 + 5000000000 > 5000000000', Ord(B + B > 5000000000), 1);
  CheckInt('5000000000 shl 1 > 5000000000', Ord(B shl 1 > 5000000000), 1);
  CheckInt('-5000000000 < 0', Ord(-B < 0), 1);
  CheckInt('not 5000000000 < 0', Ord(not B < 0), 1);
  CheckInt('-(-5) > 0', Ord(-C > 0), 1);
  CheckInt('Abs(-5) > 0', Ord(Abs(C) > 0), 1);
  CheckInt('the product as an Int64', A * 2, 200);
  CheckInt('5 + 100 * 2 with checks', FiveMoreThanTwice(100), 205);
end;

type
  TUpTo100 = 0..100;
  TUpTo1000 = 0..1000;
  TUpTo100000 = 0..100000;

{ not of a number without a sign is negative, in a small range too }
procedure NotOfRanges(A: TUpTo100; B: TUpTo1000; C: TUpTo100000);
begin
  CheckInt('not 100 < 0', Ord(not A < 0), 1);
  CheckInt('not 1000 < 0', Ord(not B < 0), 1);
  CheckInt('not 100000 < 0', Ord(not C < 0), 1);
end;

{$push}{$Q+}{$R+}
function ProductOfSizes(A, B: TSize): Int64; noinline;
begin
  Result := A * B;
end;

function SizeTimesThree(A: TSize): Int64;
begin
  Result := A * 3;
end;
{$pop}

{ the product of two numbers without a sign is an Int64, and its overflow is one of an Int64 }
procedure ProductsOfRanges;
begin
  CheckInt('5000000000 * 3', SizeTimesThree(5000000000), 15000000000);
  CheckInt('2000000000 * 2000000000', ProductOfSizes(2000000000, 2000000000), 4000000000000000000);
  try
    CheckInt('the overflow of 4000000000 * 4000000000', ProductOfSizes(4000000000, 4000000000), 0);
    Fail('4000000000 * 4000000000', 'not reported', 'EIntOverflow');
  except
    on EIntOverflow do;
  end;
end;

{$push}{$Q+}
const
  Lowest = Low(Int64);
  LowestPlusOne = Int64(QWord($8000000000000000) + 1);
  AllBits = Int64($FFFFFFFFFFFFFFFF);
  TypedLowestPlusOne: Int64 = Int64(QWord($8000000000000000) + 1);
  TypedAllBits: Int64 = Int64($FFFFFFFFFFFFFFFF);

function NegatedNumber(N: Int64): Int64; inline;
begin
  Result := -N;
end;

{ each operand -N overflows for the lowest number, although the result is always 0 }
function AlwaysZero(Index: LongInt; N: Int64): Int64;
begin
  case Index of
    0: Result := 0 * -N;
    1: Result := -N * 0;
    2: Result := -N mod 1;
    3: Result := -N mod -1;
    4: Result := NegatedNumber(Lowest);
  end;
end;

{ An explicit conversion keeps the bits, also with overflow checks. -Low(Int64) is an error when
  the program runs if only inlining finds it. In the source, the compiler refuses it }
procedure KnownOverflows;
const
  Names: array[0..4] of string = ('0 * -N', '-N * 0', '-N mod 1', '-N mod -1', 'an inlined -Low(Int64)');
var
  I: LongInt;
  N: Int64;
begin
  CheckInt('Int64(2^63 + 1)', Int64(QWord($8000000000000000) + 1), -High(Int64));
  CheckInt('a constant Int64(2^63 + 1)', LowestPlusOne, -High(Int64));
  CheckInt('a typed constant Int64(2^63 + 1)', TypedLowestPlusOne, -High(Int64));
  CheckInt('Int64($FFFFFFFFFFFFFFFF)', Int64($FFFFFFFFFFFFFFFF), -1);
  CheckInt('a constant Int64($FFFFFFFFFFFFFFFF)', AllBits, -1);
  CheckInt('a typed constant Int64($FFFFFFFFFFFFFFFF)', TypedAllBits, -1);
  CheckInt('-Low(Int64) - 1', -Lowest - 1, High(Int64));
  CheckInt('1 * Low(Int64)', 1 * Lowest, Lowest);
  for I := 0 to High(Names) do
    try
      N := AlwaysZero(I, Lowest);
      Fail(Names[I], IntToStr(N), 'EIntOverflow');
    except
      on EIntOverflow do;
    end;
  for I := 0 to 3 do
    CheckInt(Names[I] + ' of 5', AlwaysZero(I, 5), 0);
end;
{$pop}

function QuotientTimes(A, B: Currency; N: LongInt): Currency; inline;
begin
  Result := A / B * N;
end;

function ProductTimes(A, B: Currency; N: LongInt): Currency; inline;
begin
  Result := A * B * N;
end;

function Same(C: Currency): Currency; noinline;
begin
  Result := C;
end;

procedure CheckKnown(const What: string; Known, Unknown: Currency);
begin
  CheckInt(What + ' of known amounts', Scaled(Known), Scaled(Unknown));
end;

const
  WrittenLowest: Currency = -922337203685477.5808;

{$ifndef FPC_CURRENCY_IS_INT64}
const
  LowestAmount = Currency(-922337203685477.5808);  { -LowestAmount does not fit into a Currency }

{$endif}
{ a calculation with known amounts keeps its digits until it is stored, as it does with variables }
procedure KnownAmounts(N: LongInt);
var
  Quotient: Currency;
begin
  CheckKnown('1.35 / 118.76 * 25', QuotientTimes(1.35, 118.76, 25), QuotientTimes(Same(1.35), Same(118.76), N));
  CheckKnown('-2 / 7 * 25', QuotientTimes(-2, 7, 25), QuotientTimes(Same(-2), Same(7), N));
  CheckKnown('1.0001 / 3 * 25', QuotientTimes(1.0001, 3, 25), QuotientTimes(Same(1.0001), Same(3), N));
  CheckKnown('-1.15 * -101.1717 * 25', ProductTimes(-1.15, -101.1717, 25),
    ProductTimes(Same(-1.15), Same(-101.1717), N));
  CheckKnown('0.0003 * 0.3333 * 25', ProductTimes(0.0003, 0.3333, 25), ProductTimes(Same(0.0003), Same(0.3333), N));
  { 922337203685477.5808 is no Currency. What the compiler makes of it must not depend on the processor it runs on. }
  Quotient := -922337203685477.5808;
  CheckInt('-922337203685477.5808', Scaled(Quotient), Low(Int64));
  CheckInt('-922337203685477.5808 as a typed constant', Scaled(WrittenLowest), Low(Int64));
  Quotient := -922337203685477.5807;
  CheckInt('-922337203685477.5807', Scaled(Quotient), -High(Int64));
  Quotient := 922337203685477.5807;
  CheckInt('922337203685477.5807', Scaled(Quotient), High(Int64));
  Quotient := Currency(10000) / Low(Int64);
  CheckKnown('10000 / Low(Int64)', Quotient, 0);
{$ifndef FPC_CURRENCY_IS_INT64}
  Quotient := LowestAmount / (-LowestAmount);
  CheckKnown('LowestAmount / -LowestAmount', Quotient, -1);
{$endif}
end;

{ Abs of a Currency is calculated as a Double, which is too short for the amounts from 900719925474.0993 on }
procedure AbsOfAmounts(N: LongInt);
const
  Amounts: array[0..4] of Int64 = (-25000, 9007199254740993, -9007199254740993, -1234567890123456789, -High(Int64));
var
  A, C, P: Currency;
  Units: Int64 absolute A;
  Positive: Int64 absolute P;
  I: LongInt;
  Found, Expected: string;
begin
  for I := Low(Amounts) to High(Amounts) do
  begin
    Units := Amounts[I];
    Positive := Abs(Units);
    C := Abs(A);
    CheckInt('Abs of an amount', Scaled(C), Positive);
    C := 1 - Abs(A);
    CheckInt('1 - Abs of an amount', Scaled(C), 10000 - Positive);
    C := Abs(A) / N;
    CheckInt('Abs of an amount / 25', Scaled(C), Scaled(P / N));
    CheckInt('Abs of an amount = the amount', Ord(Abs(A) = P), 1);
    CheckInt('Trunc of Abs of an amount', Trunc(Abs(A)), Trunc(P));
    CheckInt('Round of -Abs of an amount', Round(-Abs(A)), Round(-P));
    Str(Abs(A):0:4, Found);
    Str(P:0:4, Expected);
    if Found <> Expected then
      Fail('Abs of an amount with four decimals', Found, Expected);
  end;
  C := Abs(Currency(-900719925474.0993)) * 3 + 1;
  CheckInt('Abs of a known amount * 3 + 1', Scaled(C), 27021597764232979);
  C := N / Abs(Currency(-2));
  CheckInt('25 / Abs of a known amount', Scaled(C), 125000);
  A := -3;
  C := Abs(A) * (N / Currency(2));
  CheckInt('Abs of an amount * (25 / 2)', Scaled(C), 375000);
end;

function QuotientBySingle(A: Currency; B: Single): Currency; noinline;
begin
  Result := A / B;
end;

function QuotientOfSingle(A: Single; B: Currency): Currency; noinline;
begin
  Result := A / B;
end;

{ 1.5 and 2.0 in the source are Single numbers, as are the parameters }
procedure AmountsAndSingles;

  procedure Compare(const What: string; Got, Wanted: Currency);
  begin
    if Got <> Wanted then
      Fail(What, CurrToStr(Got), CurrToStr(Wanted));
  end;

const
  CAmount = Currency(123456.78);
var
  A, B: Currency;
begin
  A := Same(123456.78);
  Compare('123456.78 / 1.5', A / 1.5, 82304.52);
  Compare('the constant 123456.78 / 1.5', CAmount / 1.5, 82304.52);
  Compare('123456.78 / the Single 1.5', QuotientBySingle(A, 1.5), 82304.52);
  A := Same(16777217.5);
  Compare('16777217.5 / 2.0', A / 2.0, 8388608.75);
  Compare('16777217.5 / the Single 2', QuotientBySingle(A, 2), 8388608.75);
  B := Same(0.0003);
  Compare('1.5 / 0.0003', 1.5 / B, 5000);
  Compare('1048576.5 / 0.0003', 1048576.5 / B, 3495255000);
  Compare('the Single 1048576.5 / 0.0003', QuotientOfSingle(1048576.5, B), 3495255000);
end;

{ A Currency with a Double, with a number of more than four decimals and in several steps. Where it is an Int64, the
  other number was rounded to four decimals first, and each product was cut off to four decimals. }
procedure AmountsAndDoubles(Small, Factor, Large: Double);
var
  A, R: Currency;
  Raised: Boolean;

  procedure Compare(const What: string; Got, Wanted: Currency);
  begin
    if Got <> Wanted then
      Fail(What, CurrToStr(Got), CurrToStr(Wanted));
  end;

begin
  A := Same(1000000);
  Compare('1000000 * the Double 0.00001', A * Small, 10);
  Compare('the Double 1.50125 * 1000000', Factor * A, 1501250);
  Compare('1000000 * 0.00001', A * 0.00001, 10);
  Compare('1.50125 * 1000000', 1.50125 * A, 1501250);
  Compare('1000000 * the Single 1.50125', A * Single(Factor), 1501250.0286);
  A := Same(1);
  Compare('(1 + the Double 0.00001) * 100000', (A + Small) * 100000, 100001);
  Compare('(1 - 0.00006) * 10000', (A - 0.00006) * 10000, 9999.4);
  Compare('1 / 0.00003', A / 0.00003, 33333.3333);
  A := Same(9.99);
  Compare('9.99 * 0.0825', A * 0.0825, 0.8242);
  Compare('9.99 * 1.055 * 1000', A * 1.055 * 1000, 10539.45);
  Compare('9.99 * 1.19 + 9.99 * 1.07', A * 1.19 + A * 1.07, 22.5774);
  A := Same(900000000000000.01);
  Compare('900000000000000.01 * 1.01 + 0.01', A * 1.01 + Same(0.01), 909000000000000.0201);
  CheckInt('Int64(the Currency 900000000000000.01)', Int64(A), 9000000000000000100);
  A := Same(0);
  CheckInt('the Currency 0 < the Double 0.00001', Ord(A < Small), 1);
  CheckInt('the Currency 0 < 0.00001', Ord(A < 0.00001), 1);
  CheckInt('the Currency 0 < the Double 1E300', Ord(A < Large), 1);
{$ifdef FPC_CURRENCY_IS_INT64}
  A := Same(19.99);
  R := A * Factor;
  CheckInt('19.99 * the Double 1.50125 is the amount that was stored', Ord(A * Factor = R), 1);
{$endif}
  CheckInt('Round of the Double 4503601774854145', Round(Large / Large * 4503601774854145), 4503601774854145);
{$push}{$Q+}
  Raised := False;
  try
    A := Same(900000000000000);
    R := A * 1.055 * 1000;
    { the x87 reports an error at its next instruction }
    A := R + 1;
  except
    on Exception do
      Raised := True;
  end;
{$pop}
  if not Raised then
    Fail('900000000000000 * 1.055 * 1000 with a check', CurrToStr(R), 'reported as an overflow');
end;

const
  TenThousand = Int64(10000);

function KindOf(N: LongInt): string; overload;
begin
  Result := 'LongInt';
end;

function KindOf(N: Int64): string; overload;
begin
  Result := 'Int64';
end;

function KindOf(N: QWord): string; overload;
begin
  Result := 'QWord';
end;

procedure CheckKind(const What, Found, Expected: string);
begin
  if Found <> Expected then
    Fail('the type of ' + What, Found, Expected);
end;

{ A calculation with an Int64 or a QWord constant has the type that it has with variables }
procedure TypesOfConstants(N: LongInt; Q: QWord);
begin
  CheckInt('(Int64(10000) + 1) * High(LongInt)', (TenThousand + 1) * N, 21476983953647);
  CheckKind('Int64(10000) + 1', KindOf(TenThousand + 1), 'Int64');
  CheckKind('-Int64(10000)', KindOf(-TenThousand), 'Int64');
  CheckKind('a QWord or (QWord(1) shl 52)', KindOf(Q or (QWord(1) shl 52)), 'QWord');
  CheckKind('a QWord + (Int64(10000) - 1)', KindOf(Q + (TenThousand - 1)), 'Int64');
  CheckKind('QWord(3) and Int64(1)', KindOf(QWord(3) and Int64(1)), 'QWord');
  CheckKind('3 of a range of Int64 + 1', KindOf(TPositive(3) + 1), 'Int64');
  CheckKind('1 + 2', KindOf(1 + 2), 'LongInt');
end;

{ Without overflow checks, a QWord constant and a negative one are calculated as two variables are }
procedure QWordWithNegative;
const
  Three = QWord(3);
  MinusOne = LongInt(-1);
  Half = QWord($8000000000000000);
begin
  CheckInt('QWord(3) + LongInt(-1)', Three + MinusOne, 2);
  CheckInt('LongInt(-1) + QWord(3)', MinusOne + Three, 2);
  CheckInt('QWord(3) - LongInt(-1)', Three - MinusOne, 4);
  CheckInt('2^63 + Low(Int64)', Half + Low(Int64), 0);
  CheckInt('-Low(Int64) + Low(Int64)', (-Low(Int64)) + Low(Int64), 0);
  CheckKind('QWord(3) + LongInt(-1)', KindOf(Three + MinusOne), 'QWord');
  CheckKind('2^63 + Low(Int64)', KindOf(Half + Low(Int64)), 'Int64');
end;

{ Each of these numbers lies in the middle of two Doubles or Singles, or so close to it that a rounded product or a
  second rounding gives the wrong one }
procedure NearestNumbers;
const
  AboveMiddle = 1.0000000000000001110223032897;
  { as a Single it is above the middle, and the Double is that middle }
  MiddleOfSingles: Double = 1.00000005960464477539062500001;

  procedure Check(const Digits: ShortString; Number: Double; Expected: Int64);
  var
    Code: LongInt;
  begin
    CheckInt(Digits, PInt64(@Number)^, Expected);
    Val(Digits, Number, Code);
    CheckInt('Val of ' + Digits, PInt64(@Number)^, Expected);
  end;

  procedure CheckSingle(const Digits: ShortString; Number: Single; Expected: LongInt);
  var
    Code: LongInt;
  begin
    CheckInt(Digits + ' as a Single', PLongInt(@Number)^, Expected);
    Val(Digits, Number, Code);
    CheckInt('Val of ' + Digits + ' as a Single', PLongInt(@Number)^, Expected);
  end;

begin
  Check('5.319372648326541e+255', 5.319372648326541e+255, $7506AC5B262CA1FF);
  Check('1.0000000000000001110223032897', AboveMiddle, $3FF0000000000001);
  Check('-1.0000000000000001110223032897', -AboveMiddle, Int64(QWord($BFF0000000000001)));
  Check('1.0000000000000003330669065604', 1.0000000000000003330669065604, $3FF0000000000001);
  Check('2.4703282292062327209e-324', 2.4703282292062327209e-324, 1);
  Check('1.7976931348623158079e308', 1.7976931348623158079e308, $7FEFFFFFFFFFFFFF);
  CheckSingle('1.00000005960464477539062500001', 1.00000005960464477539062500001, $3F800001);
  CheckSingle('1.00000017881393432617187499999', 1.00000017881393432617187499999, $3F800001);
  CheckSingle('1.00000017881393432617187500000', 1.00000017881393432617187500000, $3F800002);
  CheckSingle('7.0064923216240853547e-46', 7.0064923216240853547e-46, 1);
  CheckInt('typed constant 1.00000005960464477539062500001', PInt64(@MiddleOfSingles)^, $3FF0000010000000);
end;

{$ifdef FPC_HAS_TYPE_EXTENDED}
{ The exponents of these numbers and the offset of the smallest exponent need more than 16 bits together }
procedure LargeExtendeds;
type
  TParts = packed record
    Fraction: Int64;
    Exponent: Word;
  end;

  procedure Check(const Digits: ShortString; Fraction, Exponent: Int64);
  var
    Number: Extended;
    Code: LongInt;
  begin
    Val(Digits, Number, Code);
    CheckInt('fraction of ' + Digits, TParts(Number).Fraction, Fraction);
    CheckInt('exponent of ' + Digits, TParts(Number).Exponent, Exponent);
  end;

begin
  Check('1E4914', Int64(QWord($F814553110D0C46C)), $7FC2);
  Check('1.18973149535723176502E4932', -1, $7FFE);
  Check('-1E4931', Int64(QWord($AC23C22116CBF8A4)), $FFFB);
end;
{$endif}

{ The minus of 0 is -0, and the minus of -0 is 0. Without a unit for Doubles, a 32-bit ARM calculated 0 - D. It also has
  to change the sign of a NaN. Other processors may give another NaN there. Fast math, which -O4 turns on, ignores the
  sign of 0 }
{$push}{$optimization nofastmath}
procedure MinusOfZero(Zero, QuietNaN: Int64);
var
  D: Double;
begin
  PInt64(@D)^ := Zero;
  D := -D;
  CheckInt('minus of 0', PInt64(@D)^, Low(Int64));
  D := -D;
  CheckInt('minus of -0', PInt64(@D)^, 0);
{$ifdef CPUARM}
  PInt64(@D)^ := QuietNaN;
  D := -D;
  CheckInt('minus of a NaN', PInt64(@D)^, Int64(QWord($FFF8000000000001)));
{$endif}
end;
{$pop}

{ not for m68k, which keeps 80 bits in a register when it runs }
{$if not defined(FPC_HAS_TYPE_EXTENDED) and not defined(CPUM68K)}
function ProductOfDoubles(A, B: Double): Double;
begin
  Result := A * B;
end;

function QuotientOfDoubles(A, B: Double): Double;
begin
  Result := A / B;
end;

function Bits(D: Double): Int64;
begin
  Result := PInt64(@D)^;
end;

{ The exact product and quotient are so close to the middle of two Doubles that 80 bits round them to that middle.
  Fast math, which -O4 turns on, multiplies by 1/3 instead of dividing by 3 }
{$push}{$optimization nofastmath}
procedure DoublesNearTheMiddle;
const
  Third = Currency(700000000000000.0007) / 3;
var
  A, Known: Currency;
begin
  CheckInt('product of Double constants', Bits(Double(1.4565047791710664) * Double(7.855428479417641)),
    Bits(ProductOfDoubles(1.4565047791710664, 7.855428479417641)));
  CheckInt('quotient of Double constants', Bits(Double(0.14526637418516403) / Double(11.714575261129209)),
    Bits(QuotientOfDoubles(0.14526637418516403, 11.714575261129209)));
  A := 700000000000000.0007;
  A := A / 3;
  Known := Third;
  CheckInt('700000000000000.0007 / 3', PInt64(@Known)^, PInt64(@A)^);
end;
{$pop}
{$endif}
{$endif}

{ Constant propagation finds the quotient and the remainder, and then their minus has a number }
{$push}{$optimization constprop}
function MinusKnownQuotient: Int64;
var
  N: Int64;
begin
  N := 9;
  Result := -(N div 4);
end;

function MinusKnownRemainder: Int64;
var
  N: Int64;
begin
  N := -9;
  Result := -(N mod 4);
end;
{$pop}

procedure MinusKnown;
begin
  CheckInt('-(9 div 4) of a known Int64', MinusKnownQuotient, -2);
  CheckInt('-(-9 mod 4) of a known Int64', MinusKnownRemainder, 1);
end;

{ a division by 0 leaves an overflow behind on PowerPC, and a negation of a number with a fraction has none }
{$push}{$Q+}
procedure NegatedAfterDivision;
var
  D: Double;
  N: LongInt;
begin
  D := 1.5 + Zero;
  N := 5 + LongInt(Zero);
  { In WebAssembly it ends the program, as on MIPS under QEMU. On SPARC, QEMU loses the registers of this routine }
{$if not(defined(CPUWASM) or defined(CPUMIPS) or defined(CPUSPARC) or defined(CPUSPARC64))}
  try
    CheckInt('5 div 0', N div LongInt(Zero), -1);
  except
    on EDivByZero do;
  end;
{$endif}
  try
    D := -D;
    CheckInt('-D after a division by 0', Round(D * 10), -15);
  except
    on E: Exception do
      Fail('-D after a division by 0', E.ClassName, '-1.5');
  end;
end;
{$pop}

begin
  Narrowed;
  ConvertedToCurrency;
  Widened;
{$if (FPC_FULLVERSION >= 30300) or not defined(CPUSPARC64)}
  NegatedAfterOverflow;
{$endif}
  LeftOut;
  ScaledSingles;
  DivisionsByZero;
  MinusKnown;
  NegatedAfterDivision;
{$if FPC_FULLVERSION >= 30300}
  Loads;
  Ranges;
  Checked;
  Constants;
  Conversions;
  Ones;
  KnownDifferences;
  Negated;
  SquaresOfKnown;
  NotOfRanges(100, 1000, 100000);
  OutsideRange(100, 5000000000, -5);
  ProductsOfRanges;
  KnownOverflows;
  KnownAmounts(25);
  TypesOfConstants(High(LongInt), 1);
  QWordWithNegative;
  NearestNumbers;
{$ifdef FPC_HAS_TYPE_EXTENDED}
  LargeExtendeds;
{$endif}
  MinusOfZero(0, $7FF8000000000001);
{$if not defined(FPC_HAS_TYPE_EXTENDED) and not defined(CPUM68K)}
  DoublesNearTheMiddle;
{$endif}
  AmountsAndSingles;
  AmountsAndDoubles(0.00001, 1.50125, 1E300);
  AbsOfAmounts(25);
{$ifdef FPC_CURRENCY_IS_INT64}
  Currencies;
{$endif}
{$endif}
  Shifts;
  if Failures > 0 then
    Halt(1);
  WriteLn('arith ok');
end.
