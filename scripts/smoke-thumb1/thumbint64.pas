{ thumbint64.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). Calculations with 64-bit
  numbers in Thumb code for processors before Thumb-2 (issue #259): the carry of an addition or a subtraction (patch
  0386), a negation (patch 0385), a "not" of a 64-bit boolean (patch 0383), the product of two values without a sign
  that is used as an Int64 (patch 0381), and an operation of a value with itself (patch 0382). Prints "thumbint64 ok",
  or the wrong numbers and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program thumbint64;

var
  Bad: LongInt = 0;

procedure Check(const What: ShortString; Got, Want: Int64);
begin
  if Got <> Want then
  begin
    WriteLn(What, ' gives ', Got, ', not ', Want);
    Inc(Bad);
  end;
end;

{ the variables don't all fit into registers, so values are loaded between the two halves of the additions }
function Mixed(P0: QWord; P1: LongInt): Int64; noinline;
var
  L0: ShortInt;
  L1, L2: Int64;
  L3: QWord;
  I: LongInt;
begin
  L0 := P0;
  L1 := P0;
  L2 := P0;
  L3 := P1;
  for I := 1 to 4 do
  begin
    L3 := L1 and L2 or -Int64(P1);
    P0 := P1 xor QWord(L3 + L0) shr 30;
  end;
  Result := P0 * 3 xor Int64(P1) * 5 xor Int64(L0) * 7 xor L1 * 9 xor L2 * 11 xor L3 * 13;
end;

{ from -O3 on, the scheduler changes the order of the instructions of both sums }
function SumAndShift(A: Int64): Int64; noinline;
var
  L: Int64;
begin
  L := A;
  L := L + A or L shr 33;
  Result := A * 3 xor L * 5;
end;

function Plus(A: Int64): Int64; noinline;
begin
  Result := A - Int64($100000001);
end;

function PlusLarge(A: Int64): Int64; noinline;
begin
  Result := A + Int64($7FFFFF80000001);
end;

function PlusNegative(A: Int64): Int64; noinline;
begin
  Result := A + Int64(-4294967295);
end;

function MinusLarge(A: Int64): Int64; noinline;
begin
  Result := A - Int64($7FFFFF80000001);
end;

function Negated(A: Int64): Int64; noinline;
begin
  A := -A;
  Result := A;
end;

function IsBelow(A: LongWord; B: LongInt): Boolean; noinline;
begin
  Result := A * Int64(A) < B;
end;

function SameTwice(A: Byte): Int64; noinline;
var
  L: QWord;
  I: LongInt;
begin
  L := A;
  for I := 1 to 3 do
  begin
    A := not L;
    A := A and A;
  end;
  Result := A;
end;

{ B is still needed after the "not", so the result has other registers }
function IsFalse(B: Boolean64; out Kept: Boolean64): Boolean64; noinline;
begin
  Result := not B;
  Kept := B;
end;

var
  Kept: Boolean64;
begin
  Check('a sum in a loop', Mixed(128, -1985229329), -22265397060);
  Check('a sum and a shift', SumAndShift(-65536), 196603);
  Check('a difference', Plus(5000000000), 705032703);
  Check('a large sum', PlusLarge($FFFFFFFF), $80000080000000);
  Check('a sum with a negative number', PlusNegative(1), -4294967294);
  Check('a large difference', MinusLarge($80000000000000), $7FFFFFFF);
  Check('a negation', Negated(1), -1);
  Check('the negation of 2 to the power of 32', Negated($100000000), -$100000000);
  Check('63 * 63 < -1', Ord(IsBelow(63, -1)), 0);
  Check('63 * 63 < 4000', Ord(IsBelow(63, 4000)), 1);
  Check('a value and itself', SameTwice($EF), $10);
  Check('not True', Ord(IsFalse(True, Kept)), 0);
  Check('not False', Ord(IsFalse(False, Kept)), 1);
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbint64 ok');
end.
