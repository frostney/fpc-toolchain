{ smoke-fpargs.pas: the smoke row <target>:fpargs (SMOKE_FPARGS in toolchain.conf). The ABIs of 64-bit RISC-V and
  LoongArch pass a floating-point number in an integer register when all eight floating-point registers for arguments
  are used, and a record of two values, one of them a floating-point number, as these two values. The compiler did
  neither in every case, and stopped with an internal error at a record of one Double after eight others (issue #171).
  Calls each function through a type that has the same registers in another form. Prints "fpargs ok". }
{$mode objfpc}
program fpargs;

type
  TOne = record A: Double; end;
  TOneSingle = record A: Single; end;
  TTwo = record A, B: Single; end;
  TPair = array[0..1] of Single;
  TNested = record A: TPair; end;
  TSingleDouble = record A: Single; B: Double; end;
  TSingleNumber = record A: Single; B: LongInt; end;
  TNumberSingle = record A: Int64; B: Single; end;
  TThree = record A, B, C: Single; end;

  TNineDoubles = function(A, B, C, D, E, F, G, H, I: Double; J: Single): Int64; cdecl;
  TRecords = function(A, B, C, D, E, F, G, H: Double; I: TOne; J: TOneSingle): Int64; cdecl;
  TTwoLate = function(A, B, C, D, E, F, G: Double; I: TTwo; J: TSingleNumber): Int64; cdecl;
  TTwoCall = function(A: TTwo; B: TNested; C: TSingleNumber; D: TNumberSingle): Int64; cdecl;
  TPadded = function(A: TSingleDouble; B: Single): Int64; cdecl;
  TStacked = function(A, B, C, D, E, F, G, H: Double; I, J, K, L, M, N, O, P: Int64; Q: TOne; R: Double): Int64; cdecl;
  TThreeCall = function(A: TThree; B: Double): Int64; cdecl;
  TSingleResult = function(A: Double): Single; cdecl;

var
  Failures: LongInt;

procedure Check(const What: string; Got, Want: Int64);
begin
  if Got = Want then
    Exit;
  Inc(Failures);
  WriteLn(What, ': got ', Got, ' instead of ', Want);
end;

function Bits(X: Double): Int64;
begin
  Result := PInt64(@X)^;
end;

function BitsOf(X: Single): LongInt;
begin
  Result := PLongInt(@X)^;
end;

function Late(A, B, C, D, E, F, G, H: Double; I: Int64; J: LongInt): Int64; cdecl;
begin
  Result := Ord(I = Bits(9)) + 2 * Ord(J = BitsOf(10)) + 4 * Ord(H = 8);
end;

{ the upper half of the register of a LongInt in a record has no defined value }
function LateTwo(A, B, C, D, E, F, G: Double; I: Int64; J: Single; K: Int64): Int64; cdecl;
var
  Two: TTwo absolute I;
begin
  Result := Ord(Two.A = 1) + 2 * Ord(Two.B = 2) + 4 * Ord(J = 3) + 8 * Ord(LongInt(K) = -4);
end;

function Split(A, B, C, D, E: Single; F, G: Int64; H: Single): Int64; cdecl;
begin
  Result := Ord((A = 1) and (B = 2)) + 2 * Ord((C = 3) and (D = 4)) + 4 * Ord((E = 5) and (LongInt(F) = -6)) +
    8 * Ord((G = -7) and (H = 8));
end;

function Padded(A: Single; B: Double; C: Single): Int64; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord(B = 2) + 4 * Ord(C = 3);
end;

function Stacked(A, B, C, D, E, F, G, H: Double; I, J, K, L, M, N, O, P, Q, R: Int64): Int64; cdecl;
begin
  Result := Ord(P = 8) + 2 * Ord(Q = Bits(9)) + 4 * Ord(R = Bits(10));
end;

function Three(A, B: Int64; C: Double): Int64; cdecl;
var
  Firsts: TTwo absolute A;
begin
  Result := Ord((Firsts.A = 1) and (Firsts.B = 2)) + 2 * Ord(LongInt(B) = BitsOf(3)) + 4 * Ord(C = 4);
end;

function Give(A: Double): TSingleDouble; cdecl;
begin
  Result.A := A + 1;
  Result.B := A + 2;
end;

{ the same types on both sides, as compiled code calls them }
function Plain(A, B, C, D, E, F, G, H: Double; I: TOne; J: TTwo; K: TSingleDouble; L: TNumberSingle): TSingleDouble;
begin
  Result := K;
  Check('a plain function', Ord(I.A = 9) + 2 * Ord((J.A = 1) and (J.B = 2)) + 4 * Ord((K.A = 3) and (K.B = 4)) +
    8 * Ord((L.A = -7) and (L.B = 8)), 15);
end;

var
  One: TOne = (A: 9);
  OneSingle: TOneSingle = (A: 10);
  Two: TTwo = (A: 1; B: 2);
  Nested: TNested = (A: (3, 4));
  SingleNumber: TSingleNumber = (A: 5; B: -6);
  LateNumber: TSingleNumber = (A: 3; B: -4);
  NumberSingle: TNumberSingle = (A: -7; B: 8);
  SingleDouble: TSingleDouble = (A: 1; B: 2);
  Other: TSingleDouble = (A: 3; B: 4);
  Singles: TThree = (A: 1; B: 2; C: 3);
begin
  Check('the ninth number', TNineDoubles(@Late)(1, 2, 3, 4, 5, 6, 7, 8, 9, 10), 7);
  Check('a record after eight numbers', TRecords(@Late)(1, 2, 3, 4, 5, 6, 7, 8, One, OneSingle), 7);
  Check('two values and one register', TTwoLate(@LateTwo)(1, 2, 3, 4, 5, 6, 7, Two, LateNumber), 15);
  Check('records of two values', TTwoCall(@Split)(Two, Nested, SingleNumber, NumberSingle), 15);
  Check('a record with padding', TPadded(@Padded)(SingleDouble, 3), 7);
  Check('numbers on the stack', TStacked(@Stacked)(1, 2, 3, 4, 5, 6, 7, 8, 1, 2, 3, 4, 5, 6, 7, 8, One, 10), 7);
  Check('a record of three values', TThreeCall(@Three)(Singles, 4), 7);
  Check('a result with padding', Trunc(TSingleResult(@Give)(5)), 6);
  SingleDouble := Plain(1, 2, 3, 4, 5, 6, 7, 8, One, Two, Other, NumberSingle);
  Check('a plain result', Ord((SingleDouble.A = 3) and (SingleDouble.B = 4)), 1);
  if Failures = 0 then
    WriteLn('fpargs ok')
  else
    Halt(1);
end.
