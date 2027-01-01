{ %OPT=-O4 }
{ smoke-crossvalue.pas: the smoke row <target>:crossvalue (SMOKE_CROSSVALUE in toolchain.conf). Programs that a
  generator had written gave other results with optimization on SPARC, MIPS, PowerPC, RISC-V and m68k: the optimizer
  removed or moved an instruction that was still needed, a number kept bits that its type does not have, or a routine
  wrote over the registers it had saved (issue #239). On PowerPC, an operation with two constants did not compile
  (issue #254). A Currency from an inlined function was 10000 times too large, or did not compile (issue #261).
  On SPARC64, Low(LongInt) div -1 was no LongInt (issue #294). Each routine here is the shortest one that was found for
  a fault.
  Prints "crossvalue ok", or each wrong value and exits with 1. }
{$mode objfpc}{$Q-,R-}{$inline on}
program crossvalue;

type
  PAddress = ^Pointer;

var
  Failures: LongInt;
  Sink: Double;
  Rounded: Single;

procedure CheckInt(const What: string; Got, Wanted: Int64);
begin
  if Got = Wanted then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What, ' is ', Got, ', not ', Wanted);
end;

procedure CheckNumber(const What: string; Got, Wanted: Double);
begin
  if Got = Wanted then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What, ' is ', Got, ', not ', Wanted);
end;

procedure CheckSingle(Got: Single; Wanted: Double);
begin
  CheckNumber('a single from a double', Got, Wanted);
end;

{ SPARC64: a product of two signed numbers kept bits above its 32 }
procedure SignedProduct(K: LongInt);
var
  A, B: LongInt;
begin
  A := LongInt(K * 13152 + 58);
  B := 66 * A;
  if K > 5 then
    Inc(K);
  CheckInt('a product', B, -1971449356);
  CheckInt('a parameter', K, 62053);
end;

{ SPARC64: a negative number became a longword with a sign }
procedure ToLongWord(K: LongInt);
var
  Small: ShortInt;
  Middle: SmallInt;
  Large: LongWord;
begin
  Small := ShortInt(K * 73088 + 701);
  Large := LongWord(K * 4197 + 629);
  Large := LongWord(Small);
  CheckInt('a longword from a shortint', Large, 4294967229);
  Middle := SmallInt(K * 3 - 1);
  Large := LongWord(Middle);
  CheckInt('a longword from a smallint', Large, 4294941915);
end;

{ PowerPC64: a negated longword kept the bits above its 32 }
procedure NegatedLongWord(K: LongInt);
var
  C: LongWord;
begin
  C := LongWord(K * 39776 + 133);
  C := LongWord(0 - C);
  if K = 0 then
    Sink := K;
  CheckInt('a negated longword', C, 3410786459);
end;

{ SPARC: a single was moved to a register that is the second half of a double in use }
procedure HalfOfDouble(B: Double);
var
  S0, S3, S5: Single;
  D6: Double;
begin
  S0 := B - Single(5.75);
  S3 := B + Single(8.0);
  S5 := B - Single(9.75);
  D6 := B * Double(8.125);
  S0 := S3 / (Abs(S5) + Single(1));
  D6 := Double(0.5);
  CheckSingle(S0, 0.5625);
end;

{ MIPS: only one of two equal operands was replaced }
procedure EqualOperands(A: Single; K: LongInt);
var
  I, L: LongInt;
  Q: Int64;
  W: Word;
  S: Single;
begin
  S := A * Single(0.25);
  L := LongInt(K * 63157 + 55);
  Q := Int64(K * 62736 + 939);
  W := Word(K * 46078 + 962);
  L := Trunc(S);
  for I := 1 to 3 do
  begin
  end;
  W := Word(W - W);
  CheckInt('a number', Q, -408912309);
  CheckInt('a number minus itself', W, 0);
end;

{ PowerPC: a double was stored as a single without rounding }
procedure RoundedStore(A, B: Double);
begin
  Rounded := A / B;
  CheckNumber('a rounded single', Rounded, 5592405.0 / 8388608.0 + 1.0 / 16777216.0);
end;

{ PowerPC: internal error 2019050941 }
procedure TwoShifts(K: LongInt);
var
  A, B: LongInt;
begin
  B := LongInt(K * 23086 + 5);
  A := LongInt(LongInt(B shr 3) shr 4);
  CheckInt('two shifts', A, 33553530);
end;

procedure TwoLongShifts(K: LongInt);
var
  A, B: LongInt;
begin
  B := LongInt(K * 23086 + 5);
  A := LongInt(LongInt(B shr 24) shr 23);
  if A <> 0 then
    CheckInt('two long shifts', 1, 0);
end;

{ RISC-V: a routine kept numbers in the place where it had saved registers of its caller }
function Pass(X: Double): Double;
begin
  Sink := X;
  Result := X;
end;

function ManyNumbers(X: Double): Double;
var
  A, B, C, D, E, F, G, H, I, J, K, L, M, N, O, P: Double;
begin
  A := X + 1; B := X + 2; C := X + 3; D := X + 4; E := X + 5; F := X + 6; G := X + 7; H := X + 8;
  I := X + 9; J := X + 10; K := X + 11; L := X + 12; M := X + 13; N := X + 14; O := X + 15; P := X + 16;
  Result := Pass(X);
  Result := Result + A + 2 * B + 3 * C + 4 * D + 5 * E + 6 * F + 7 * G + 8 * H;
  Result := Pass(Result);
  Result := Result + 9 * I + 10 * J + 11 * K + 12 * L + 13 * M + 14 * N + 15 * O + 16 * P;
end;

procedure SavedRegisters(X: Double);
var
  A, B, C, D, E, F, G, H, I, J, K, L: Double;
begin
  A := X * 2; B := X * 3; C := X * 4; D := X * 5; E := X * 6; F := X * 7;
  G := X * 8; H := X * 9; I := X * 10; J := X * 11; K := X * 12; L := X * 13;
  CheckNumber('a sum', ManyNumbers(X), 1633);
  CheckNumber('a number kept over a call', A + B + C + D + E + F + G + H + I + J + K + L, 90);
end;

{ m68k: Trunc and Round of a number that the optimizer knows gave code that did not assemble }
procedure ConstantTrunc(K: LongInt);
var
  A, B: LongInt;
  S: Single;
begin
  S := Single(3.75);
  S := Abs(-S);
  A := Trunc(S);
  B := Round(S);
  if A <> K then
    CheckInt('Trunc of a known number', 1, 0);
  if B <> K + 1 then
    CheckInt('Round of a known number', 1, 0);
end;

{ MIPS: a pointer stored at its own address }
procedure OwnAddress(P: Pointer);
var
  Q: PAddress;
begin
  Q := PAddress(P);
  Q^ := Q;
end;

{ SPARC64: the remainder of two longwords kept bits above its 32. SPARC and SPARC64: without overflow checks, a
  remainder depended on the overflow flag of an earlier comparison }
procedure Remainders(A, B: LongWord; High, Low, C, D: LongInt; Q, R: Int64);
var
  L: LongWord;
  M: LongInt;
  N: Int64;
begin
  L := A mod B;
  CheckInt('a remainder of longwords', L, 1000000000);
  M := 0;
  if High > Low then
    M := C mod D;
  CheckInt('a remainder after a comparison', M, 2);
  N := 0;
  if High > Low then
    N := Q mod R;
  CheckInt('a long remainder after a comparison', N, 2);
end;

{ PowerPC64: the product with a number that has all bits set }
procedure ProductWithAllBits(X: QWord);
begin
  X := X * High(QWord);
  CheckInt('a product with High(QWord)', Int64(X), -3);
end;

{ PowerPC: inlined with constants, an operation that overflows has two of them. 3.2.4 refuses it as an overflow }
{$if FPC_FULLVERSION >= 30301}
function Minus(A, B: QWord): QWord; inline;
begin
  Result := A - B;
end;

function Plus(A, B: LongInt): LongInt; inline;
begin
  Result := A + B;
end;

function Times(A, B: Int64): Int64; inline;
begin
  Result := A * B;
end;

function TimesQWord(A, B: QWord): QWord; inline;
begin
  Result := A * B;
end;
{$endif}

{ All processors with Currency as a 64-bit integer, WebAssembly included, but AArch64: a Currency from an inlined
  function }
function Price: Currency; inline;
begin
  Result := 12.3456;
end;

function Half(X: Currency): Currency; inline;
begin
  Result := X / 2;
end;

procedure CheckMoney(const What: string; Got: Currency; Wanted: Int64);
begin
  CheckInt(What + ' times 10000', PInt64(@Got)^, Wanted);
end;

procedure InlinedCurrency(Count: LongInt; Large: Int64; Part: Double; Value: Currency);
var
  Money: Currency;
  Number: Double;
begin
  Money := Price * 16;
  CheckMoney('a Currency times a constant', Money, 1975296);
  Money := 3 * Price + Price * Count;
  CheckMoney('a Currency times an integer', Money, 1234560);
{$push}{$Q+}
  Money := Price * Large;
  CheckMoney('a checked product', Money, 1111104);
{$pop}
  Money := -Price;
  CheckMoney('a negated Currency', Money, -123456);
  Money := -(Price * 2);
  CheckMoney('a negated product', Money, -246912);
  Money := Price / 2;
  CheckMoney('half a Currency', Money, 61728);
  Money := Price / Count;
  CheckMoney('a quotient', Money, 17637);
  Money := Half(Value) * 2;
  CheckMoney('a product with a parameter', Money, 123456);
  Money := Abs(Price);
  CheckMoney('the absolute value', Money, 123456);
  Money := Price * Part;
  CheckMoney('a product with a Double', Money, 154320);
  Number := Price;
  CheckInt('a Double times 10000', Round(Number * 10000), 123456);
  CheckInt('Trunc', Trunc(Price), 12);
  CheckInt('a comparison', Ord(Price / 2 > Value), 0);
end;

var
  Place: Pointer;

{$if defined(CPU64) and not defined(CPUX86_64)}
{ SPARC64: a LongInt from a known quotient had 2147483648 in its register. With variables, sdiv gives 2147483647.
  x86_64 and most 32-bit processors raise an exception instead }
{$push}{$Q+}
{ 3.2.4 has no noinline, and inlines only what asks for it }
function KnownLongIntQuotient: LongInt; {$if FPC_FULLVERSION >= 30300}noinline;{$endif}
var
  A, B: LongInt;
begin
  A := Low(LongInt);
  B := -1;
  Result := A div B;
end;

function CheckedQuotient(A, B: LongInt): Int64; inline;
begin
  Result := A div B;
end;
{$pop}

function LongIntQuotient(A, B: LongInt): LongInt; {$if FPC_FULLVERSION >= 30300}noinline;{$endif}
begin
  Result := LongInt(A div B);
end;

procedure LowestQuotient(A, B: LongInt);
begin
  CheckInt('the known quotient Low(LongInt) div -1', KnownLongIntQuotient, Low(LongInt));
  CheckInt('LongInt(Low(LongInt) div -1)', LongIntQuotient(A, B), Low(LongInt));
  CheckInt('LongInt of an inlined Low(LongInt) div -1', LongInt(CheckedQuotient(Low(LongInt), -1)), Low(LongInt));
end;
{$endif}

begin
  SignedProduct(62052);
  ToLongWord(-73996);
  NegatedLongWord(22229);
  HalfOfDouble(-1.25);
  EqualOperands(-2.25, -6518);
  RoundedStore(2.0, 3.0);
  TwoShifts(-5);
  TwoLongShifts(-5);
  SavedRegisters(1.0);
  ConstantTrunc(3);
  Remainders(4000000000, 3000000000, High(LongInt), Low(LongInt), 17, 5, 17, 5);
  ProductWithAllBits(3);
  Place := nil;
  OwnAddress(@Place);
  CheckInt('a pointer at its own address', Ord(Place = @Place), 1);
  InlinedCurrency(7, 9, 1.25, 12.3456);
{$if defined(CPU64) and not defined(CPUX86_64)}
  LowestQuotient(Low(LongInt), -1);
{$endif}
{$if FPC_FULLVERSION >= 30301}
  CheckInt('a difference of two constants', Int64(Minus(0, QWord(18446744071562067968))), 2147483648);
  CheckInt('a sum of two constants', Plus(2147483647, 2), -2147483647);
  CheckInt('a product of two constants', Times(4611686018427387905, 6), -9223372036854775802);
  CheckInt('a product of two constants', Int64(TimesQWord(High(QWord), 3)), -3);
{$endif}
  if Failures > 0 then
    Halt(1);
  WriteLn('crossvalue ok');
end.
