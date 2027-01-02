{ %OPT=-O2 }
{ smoke-fputype.pas: the smoke row <target>:fputype (SMOKE_FPUTYPE in toolchain.conf). {$FPUTYPE} in a program that
  calculates in software, as arm-linux does by default. The compiler then mixed the two: it stopped with an internal
  error, or gave the minus of a Single an instruction that does not exist (patch 0448, issue #345). The directive now
  only tells the assembler which instructions the source may use, and the calculations stay in software.
  Prints "fputype ok", or each wrong result and exits with 1. }
{$mode objfpc}
{$FPUTYPE FPV4_SP_D16}
program fputype;

uses
  Math;

{ the unit that $FPUTYPE names is for assembler code such as this }
function AddInUnit(A, B: Single): Single; assembler; nostackframe;
asm
  vmov s0, r0
  vmov s1, r1
  vadd.f32 s0, s0, s1
  vmov r0, s0
end;

type
  TPair = record S: Single; D: Double; end;

var
  Pair: TPair;
  List: array[0..3] of Double;
  Wrong: Boolean = False;

procedure Check(const What: string; D: Double; Expected: QWord);
var
  Found: QWord absolute D;
begin
  if Found = Expected then Exit;
  WriteLn('wrong: ', What, ' is ', HexStr(Int64(Found), 16), ', not ', HexStr(Int64(Expected), 16));
  Wrong := True;
end;

procedure CheckS(const What: string; S: Single; Expected: LongWord);
var
  Found: LongWord absolute S;
begin
  if Found = Expected then Exit;
  WriteLn('wrong: ', What, ' is ', HexStr(Found, 8), ', not ', HexStr(Expected, 8));
  Wrong := True;
end;

procedure CheckThat(const What: string; Right: Boolean);
begin
  if Right then Exit;
  WriteLn('wrong: ', What);
  Wrong := True;
end;

{ NaN is neither less than a number nor equal to one }
function OrderS(A, B: Single): LongInt;
begin
  Result := Ord(A < B) + 2 * Ord(A <= B) + 4 * Ord(A = B) + 8 * Ord(A >= B) + 16 * Ord(A > B) + 32 * Ord(A <> B);
  if A < B then Inc(Result, 64);
  if A <= B then Inc(Result, 128);
end;
function NaNS: Single;
var
  Bits: LongWord absolute Result;
begin
  Bits := $7FC00000;
end;

function Widen(S: Single): Double; begin Result := S; end;
function Narrow(D: Double): Single; begin Result := D; end;
function WidenField(const P: TPair): Double; begin Result := P.S; end;
procedure NarrowField(var P: TPair); begin P.S := P.D; end;
function ConstOne: Double; begin Result := 1.0; end;
function ConstTenth: Double; begin Result := 0.1; end;
function ConstSum(D: Double): Double; begin Result := D + 2.5; end;
function ConstSingle: Single; begin Result := 1.0; end;
function Sum(A, B: Double): Double; begin Result := A + B; end;
function Diff(A, B: Double): Double; begin Result := A - B; end;
function Prod(A, B: Double): Double; begin Result := A * B; end;
function Quot(A, B: Double): Double; begin Result := A / B; end;
function MixedSum(A: Double; B: Single): Double; begin Result := A + B; end;
function MixedQuot(A: Single; B: Double): Single; begin Result := A / B; end;
function ProdSum(A, B, C: Double): Double; begin Result := A * B + C; end;
function ProdDiff(A, B, C: Double): Double; begin Result := C - A * B; end;
function SqrSum(A, C: Double): Double; begin Result := Sqr(A) + C; end;
function ProdSumS(A, B, C: Single): Single; begin Result := A * B + C; end;
function Less(A, B: Double): Boolean; begin Result := A < B; end;
function LessEq(A, B: Double): Boolean; begin Result := A <= B; end;
function Equal(A, B: Double): Boolean; begin Result := A = B; end;
function Differ(A, B: Double): Boolean; begin Result := A <> B; end;
function Neg(D: Double): Double; begin Result := -D; end;
function Posi(D: Double): Double; begin Result := Abs(D); end;
function Square(D: Double): Double; begin Result := Sqr(D); end;
function TimesSelf(D: Double): Double; begin Result := D * D; end;
function SquareS(S: Single): Single; begin Result := Sqr(S); end;
function TimesSelfS(S: Single): Single; begin Result := S * S; end;
function PosiS(S: Single): Single; begin Result := Abs(S); end;
function RootS(S: Single): Single; begin Result := Sqrt(S); end;
function Root(D: Double): Double; begin Result := Sqrt(D); end;
function FromInt(I: LongInt): Double; begin Result := I; end;
function FromCard(C: LongWord): Double; begin Result := C; end;
function FromInt64(I: Int64): Double; begin Result := I; end;
function FromQWord(Q: QWord): Double; begin Result := Q; end;
function FromByte(B: Byte): Double; begin Result := B; end;
function SingleFromInt(I: LongInt): Single; begin Result := I; end;
function SingleFromCard(C: LongWord): Single; begin Result := C; end;
function SingleFromInt64(I: Int64): Single; begin Result := I; end;
function ToInt(D: Double): Int64; begin Result := Trunc(D); end;
function ToRound(D: Double): Int64; begin Result := Round(D); end;
function Part(D: Double): Double; begin Result := Frac(D) + Int(D) * 2; end;
function Many(A, B, C, D, E, F, G, H, I, J: Double): Double;
begin
  Result := ((A + B) * (C - D) + (E * F - G)) * (H + I) - J;
end;
function Loop(N: LongInt): Double;
var I: LongInt; X: Double; S: Single;
begin
  X := 1; S := 0.5;
  for I := 1 to N do
  begin
    X := X * S + I; S := X / (I + X);
    List[I and 3] := List[I and 3] + S - X;
  end;
  Result := X + List[2];
end;

begin
  Check('widen', Widen(1.1), $3FF19999A0000000);
  Check('widen zero', Widen(0.0), $0000000000000000);
  CheckS('narrow', Narrow(1.1), $3F8CCCCD);
  CheckS('narrow tiny', Narrow(1e-42), $000002CA);
  CheckS('narrow big', Narrow(1e30), $7149F2CA);
  Pair.S := 3.3;
  Pair.D := WidenField(Pair);
  Check('field', Pair.D, $400A666660000000);
  Pair.D := Pair.D * 3;
  NarrowField(Pair);
  CheckS('field s', Pair.S, $411E6666);
  Check('one', ConstOne, $3FF0000000000000);
  Check('tenth', ConstTenth, $3FB999999999999A);
  Check('c sum', ConstSum(1.25), $400E000000000000);
  CheckS('one s', ConstSingle, $3F800000);
  Check('sum', Sum(0.1, 0.2), $3FD3333333333334);
  Check('diff', Diff(0.1, 0.3), $BFC9999999999999);
  Check('prod', Prod(0.1, 0.7), $3FB1EB851EB851EB);
  Check('quot', Quot(0.1, 0.7), $3FC2492492492493);
  Check('mixed', MixedSum(0.1, 0.7), $3FE9999993333333);
  CheckS('mixed q', MixedQuot(0.7, 0.3), $40155555);
  Check('fma', ProdSum(0.1, 0.7, 0.2), $3FD147AE147AE148);
  Check('fms', ProdDiff(0.1, 0.7, 0.2), $3FC0A3D70A3D70A4);
  Check('sqr+', SqrSum(0.1, 0.2), $3FCAE147AE147AE2);
  CheckS('fma s', ProdSumS(1.5, 2.5, 0.25), $40800000);
  CheckThat('comparisons', Less(0.1, 0.2) and not Less(0.2, 0.1) and LessEq(0.1, 0.1) and Equal(0.1, 0.1) and
    not Differ(0.1, 0.1) and Less(-0.1, 0.1));
  Check('neg', Neg(0.1), $BFB999999999999A);
  Check('neg 0', Neg(0), $8000000000000000);
  Check('abs', Posi(-0.1), $3FB999999999999A);
  Check('sqr', Square(0.1), $3F847AE147AE147C);
  Check('sqrt', Root(0.1), $3FD43D136248490F);
  Check('sqrt 2', Root(2), $3FF6A09E667F3BCD);
  Check('x*x', TimesSelf(0.1), $3F847AE147AE147C);
  Check('abs 0', Posi(-0.0), $0000000000000000);
  Check('abs -0', Posi(Neg(0)), $0000000000000000);
  CheckS('sqr s', SquareS(1.1), $3F9AE148);
  CheckS('x*x s', TimesSelfS(1.1), $3F9AE148);
  CheckS('abs s', PosiS(-1.1), $3F8CCCCD);
  CheckS('sqrt s', RootS(2), $3FB504F3);
  Check('int', FromInt(-123456789), $C19D6F3454000000);
  Check('card', FromCard(4123456789), $41EEB8DEA2A00000);
  Check('int64', FromInt64(-1234567890123456789), $C3B12210F47DE981);
  Check('qword', FromQWord(QWord(12345678901234567890)), $43E56A95319D63E1);
  Check('byte', FromByte(200), $4069000000000000);
  CheckS('int s', SingleFromInt(-123456789), $CCEB79A3);
  CheckS('card s', SingleFromCard(4123456789), $4F75C6F5);
  CheckS('int64 s', SingleFromInt64(-1234567890123456789), $DD891088);
  CheckThat('whole numbers', (ToInt(-123456789.9) = -123456789) and (ToRound(2.5) = 2) and (ToRound(-3.5) = -4));
  CheckThat('order', (OrderS(1, 2) = 227) and (OrderS(2, 2) = 142) and (OrderS(2, 1) = 56));
  { a comparison with NaN is an invalid operation, which would raise an exception }
  SetExceptionMask(GetExceptionMask + [exInvalidOp]);
  CheckThat('NaN', (OrderS(NaNS, 1) = 32) and (OrderS(1, NaNS) = 32) and (OrderS(NaNS, NaNS) = 32));
  Check('part', Part(3.75), $401B000000000000);
  Check('many', Many(1.1, 2.2, 3.3, 4.4, 5.5, 6.6, 7.7, 8.8, 9.9, 10.1), $407C8D6C8B439580);
  Check('loop', Loop(50), $C093B1461F29EF4C);
  CheckS('in the unit', AddInUnit(1.25, 2.5), $40700000);
  if Wrong then Halt(1);
  WriteLn('fputype ok');
end.
