{ %OPT=-O3 }
{ smoke-peephole.pas: the smoke row <target>:peephole (SMOKE_PEEPHOLE in toolchain.conf), compiled with the options
  of its first line. The peephole optimizers changed an instruction although a later one read its register, its flags or
  the extension it made (checks 1, 2, 5, 7 to 10, 33 and 34 on x86, patches 0188, 0190 and 0191, issues 102 and 103;
  checks 10, 13 to 23, 29, 35, 37 and 38 on AArch64 and ARM, patches 0193 and 0194, issue 105; checks 30 and 31 on
  AArch64, patch 0199, issue 110), or although an adc read its carry (checks 3 and 4 on i386, patch 0189, issue 102). A
  64-bit shift by 32 was done in 32 bits (checks 11 and 12 on x86, patch 0192, issue 104). A 64-bit product by -1 was a
  32-bit negation, or an internal error (checks 24 and 25, patch 0195, issue 106), and "0 - A" of a QWord had no
  overflow check (check 26, patch 0196, issue 107). AArch64 compared "A and constant" with 0 as if the 0 were always
  on the right and the result never negative (checks 27 and 28, patch 0197, issue 108), and did "not" of a ShortInt as
  for a byte (check 6, patch 0198, issue 109). Known values that do not fit, and a known divisor of 0, stopped the
  compiler, although the code never runs (checks 32, 36 and 39, patches 0196 and 0200, issue 111). A shift was merged
  with an addition that uses the shifted value twice, with a shift that only runs under a condition and with a scaled
  address that did not scale a constant added in between, and a sign extension went although the operation behind it
  uses the extended value twice (checks 40 to 45 on x86, patch 0220, issue 128). A bit test of a field read through
  a register whose load was removed (checks 46 and 47 on i386, check 48 on x86_64, patch 0233, issue 148). A longword
  that is assigned to a 64-bit variable under a condition cleared the variable's upper half when the condition was false
  (checks 49 to 53 on x86_64, 52 on Windows only, patch 0322, issue 199). A variable was read as a constant that it only
  gets under a condition (check 54 on x86, patch 0324, issue 202). A constant that one branch assigns became the value
  of another variable (check 55 on x86_64, patch 0332, issue 207). A branch read through a pointer that the other branch
  sets to nil, which ends the program with a run-time error (checks 56 and 57 on x86_64, patch 0335, issue 214). Prints
  "peephole ok". }
{$mode objfpc}{$inline on}{$R-}{$Q-}
program peephole;

uses
  SysUtils;

type
  PInt64 = ^Int64;
  PLongInt = ^LongInt;
  PLongWord = ^LongWord;
  PShortInt = ^ShortInt;
  PSmallInt = ^SmallInt;
  PWord = ^Word;
  TLink = QWord;
  PNode = ^TNode;
  TNode = record
    Values: array[0..5] of LongInt;
    Link: TLink;
    Size: QWord;
    Next: PNode;
    Other: PNode;
    Flags: Byte;
    W: LongInt;
  end;

const
  AddressMask = TLink($0000FFFFFFFFFFFF);
  NoLink = TLink($FFFA000000000000);

var
  Doubled, Total: Int64;
  High32: LongWord;
  Count: Word;
  Flags: SmallInt;
  Bytes: array[0..3] of ShortInt;
  Words: array[0..3] of Word;
  Small: array[0..3] of SmallInt;
  Longs: array[0..3] of LongInt;
  Cards: array[0..3] of LongWord;
  Wide: array[0..3] of Int64;
  NodeA, NodeB, NodeC: TNode;
  I: LongInt;
  Failures: Integer;

procedure Check(AActual, AExpected: Int64; ACode: Integer);
begin
  if AActual <> AExpected then
    begin
      WriteLn('peephole FAIL: ', ACode, ', got ', AActual, ', expected ', AExpected);
      Inc(Failures);
    end;
end;

procedure LoadedAgain(A: LongInt; P: PWord); noinline;
var
  T: Int64;
begin
  T := 1;
  Flags := 1;
  A := Flags;
  A := Flags;
  Dec(Count, T);
  Wide[A and 3] := 1;
  P^ := T;
end;

procedure RepeatedOr(P: PWord; Q: PInt64); noinline;
var
  T: Byte;
  I: LongInt;
begin
  T := 1;
  for I := 2 to 4 do
    begin
      T := T or Flags or P^;
      Q^ := Byte(T shl 6);
    end;
end;

function Low32(A: Int64; B: LongWord): LongWord; noinline;
var
  Q: Int64;
begin
  Q := A + 1;
  Result := LongWord(Q) + B;
  High32 := Q shr 32;
end;

function LowWord(P: PWord): LongInt; noinline;
var
  B: SmallInt;
begin
  B := -1;
  P^ := 1;
  Result := Word(B);
end;

function NotShort(V: ShortInt): Int64; noinline;
begin
  V := -1 - V;
  Result := SmallInt(V);
end;

function StoreAndLoad(A: Int64; P: PLongWord): Int64; noinline;
begin
  P^ := A - 15;
  Result := P^;
end;

function ShiftedByte(A: ShortInt): LongWord; noinline;
var
  U: Byte;
begin
  U := A;
  U := (U shl 6) shr 2;
  Result := U;
end;

function Twice(B: LongWord): LongWord; noinline;
var
  U: LongWord;
begin
  U := B shl 3;
  Result := U + U;
end;

function XorSelf(A: QWord; B: Byte; P: PLongInt): LongWord; noinline;
var
  T: Int64;
  U: ShortInt;
begin
  T := 1;
  U := B - 31;
  P^ := 1;
  Longs[A and 3] := T;
  Result := B xor U;
end;

procedure HighLong(var A: LongWord); noinline;
begin
  A := LongWord(QWord(A) shr 32);
end;

procedure HighByte(var A: Byte); noinline;
begin
  A := Byte(QWord(A) shr 32);
end;

function MaskSign(B: ShortInt): LongInt; noinline;
begin
  Result := 65535 and B;
end;

function Above(B: LongInt): LongInt; noinline;
begin
  Result := Ord(B > Int64(B));
end;

function DoubleWord(D: Word): Int64; noinline;
begin
  Result := D + D;
end;

function DoubleLong(A: LongWord): Int64; noinline;
var
  T: LongWord;
begin
  T := A;
  Doubled := T + T;
  Result := A;
end;

procedure SumOfBytes(A: Byte; B: ShortInt; Q: PWord); noinline;
begin
  Words[A and 3] := (A + A) + (B + Q^);
end;

procedure StoreThree(A: LongWord; P, Q: PLongWord); noinline;
begin
  Q[1] := 1;
  P^ := 1;
  Q^ := A;
end;

procedure DropBits(Q: PSmallInt); noinline;
begin
  Q[1] := (Count shr 6) shl 3;
end;

procedure SumOfSquares(A: LongInt; Q: PLongInt); noinline;
var
  V: LongInt;
begin
  V := A;
  Longs[1] := (A * V) + (A * V);
  Inc(Q^, V);
end;

function HighOfWord(A: LongInt; B: SmallInt; C: LongWord; D: Int64; P: PShortInt): ShortInt; noinline;
begin
  D := High32;
  P^ := QWord(B shr 5) shr 32;
  Result := 1;
end;

function LoadTwice(A: SmallInt; Q: PWord): ShortInt; noinline;
begin
  Q^ := 1;
  A := Q[1];
  A := Q[1];
  Result := A shr 5;
end;

function Negate(A: LongInt): Int64; noinline;
var
  B: LongInt;
begin
  B := -1;
  Result := Int64(A) * B;
end;

function BitBelowZero(A: LongInt): LongInt; noinline;
begin
  Result := Ord(0 > (A and 16));
end;

function MaskAboveZero(A: LongInt): LongInt; noinline;
begin
  Result := Ord((A and -16) > 0);
end;

function LoadStored(A, B, C, D: Int64; P, Q: PInt64): Int64; noinline;
var
  T, U, V: Int64;
  I: LongInt;
begin
  T := 1;
  U := 1;
  V := 1;
  Q^ := 1;
  Total := 1;
  B := (U + V) - (V * T);
  P^ := B;
  Wide[1] := T + Total;
  Inc(Q[1], U);
  Inc(V, D);
  V := T;
  C := 1;
  Result := B * (128 + P^);
end;

function MaskAndLoad(A: LongWord; B: ShortInt): SmallInt; noinline;
var
  V: SmallInt;
begin
  A := 16 and A;
  Bytes[2] := 127 xor Bytes[2];
  V := A;
  B := Bytes[1];
  Result := B;
end;

function HighOrLow(A, B: LongWord; P, Q: PLongWord): LongWord; noinline;
var
  T, U, V: LongWord;
begin
  U := 1;
  Q[1] := Ord(U > Q[1]) - P^;
  V := 1;
  Result := (QWord(Q[1]) shr 32) or (65535 xor Q[1]);
end;

procedure InRange(B: QWord; Q: PInt64); noinline;
var
  T: QWord;
begin
  T := B;
  if T < 63 then
    Q^ := Ord(5 < Int64(T));
end;

function ZeroProduct(A: LongInt; P, Q: PLongInt): LongInt; noinline;
var
  T, U, W: LongInt;
begin
  W := 0;
  T := P^;
  U := W + (W * Q[1]);
  Result := T * U;
end;

{$push}{$Q+}
function NegateChecked(A: QWord): QWord; noinline;
begin
  Result := QWord(0) - A;
end;

function NotRun(Run: Boolean): QWord; noinline;
var
  T, A: QWord;
begin
  Result := 7;
  T := 0;
  A := 3;
  if Run then
    Result := T - A;
end;
{$pop}

{$push}{$R+}
function NotStored(Run: Boolean): Byte; noinline;
var
  T: LongInt;
begin
  Result := 7;
  T := 300;
  if Run then
    Result := T;
end;

procedure StoreDown(P: PLongInt; A, B: LongInt); noinline;
begin
  P[0] := A;
  P[-1] := B;
end;

function NotDivided(Run: Boolean; X: LongInt): LongInt; noinline;
var
  D: LongInt;
begin
  Result := 7;
  D := 0;
  if Run then
    Result := X div D;
end;
{$pop}

function Pass(X: LongInt): LongInt; noinline;
begin
  Result := X;
end;

function Quadruple(X: LongInt): LongInt; noinline;
var
  V: LongInt;
begin
  V := Pass(X);
  V := V shl 1;
  V := V + V;
  if Pass(V) = 1 then
    V := Pass(V);
  Result := V;
end;

function TimesSix(X: LongInt): LongInt; noinline;
var
  V: LongInt;
begin
  V := X;
  if Pass(X) = 0 then
    V := 1;
  V := V * 2;
  V := V * 3;
  if Pass(V) = 1 then
    V := Pass(V);
  Result := V;
end;

function ScaledAdd(X: LongInt): LongInt; noinline;
var
  V: LongInt;
begin
  V := Pass(X);
  V := V shl 1;
  V := V + 5;
  V := V * 4 + 3;
  if Pass(V) = 1 then
    V := Pass(V);
  Result := V;
end;

function NodeOf(L: TLink): PNode; inline;
begin
  Result := PNode(PtrUInt(L and AddressMask));
end;

function SlowSize(P: PNode): LongInt; noinline;
begin
  Result := -P^.W;
end;

function SizeOfNode(P: PNode): LongInt; inline;
begin
  if (NodeOf(P^.Link)^.Flags and $E0) = 0 then
    Exit(LongInt(P^.Size));
  Result := SlowSize(P);
end;

function LinkedSize(P: PNode; N: LongInt): LongInt; noinline;
var
  V0, V1, V2: LongInt;
  L: Int64;
  T: TLink;
begin
  T := P^.Link;
  V0 := P^.Values[0] xor N;
  V1 := P^.Values[4];
  V2 := P^.Values[5];
  L := SizeOfNode(NodeOf(T));
  Result := V0 + V1 + V2 + LongInt(L);
end;

function Adjusted(P: PNode; N: LongInt): LongInt; noinline;
var
  V0, V1, V2, V3, V4: LongInt;
  T: TLink;
begin
  T := P^.Link;
  V0 := P^.Values[0];
  V1 := P^.Values[1];
  V2 := P^.Values[4];
  V3 := P^.Values[5];
  V4 := P^.Values[1] + N;
  if T = NoLink then
    V4 := V1
  else if V0 < SizeOfNode(NodeOf(T)) then
    Inc(V4, V3);
  Result := V0 + V2 + V4;
end;

function CountPlain(P, Q: PNode; N: LongInt): LongInt; noinline;
var
  V0, V1, V2, V3, V4, V5, V6: LongInt;
  X, Y: PNode;
  L: Int64;
  T: TLink;
begin
  T := P^.Link;
  L := 0;
  X := P;
  Y := X;
  V0 := P^.Values[0];
  V1 := P^.Values[1];
  V2 := P^.Values[2];
  V3 := P^.Values[3];
  V4 := P^.Values[4];
  V5 := P^.Values[5] xor N;
  V6 := P^.Values[0];
  while N > 0 do
    begin
      X := P^.Next;
      Y := P^.Other;
      Y := X;
      if (Y^.Flags and $E0) = 0 then
        Inc(V1, V2);
      L := SizeOfNode(NodeOf(P^.Link));
      Dec(N);
    end;
  Result := V0 + V3 + V4 + V5 + V6 + LongInt(T);
end;

function LinkTo(P: PNode): TLink;
begin
  Result := TLink($FFFB000000000000) or TLink(PtrUInt(P));
end;

function ShiftIf(X, Y, Z: LongInt): LongInt; noinline;
var
  V, W: LongInt;
begin
  V := Pass(X);
  W := Pass(Y);
  Z := Pass(Z);
  V := V shr 1;
  if W > Z then
    V := V shr 3;
  if Pass(V) = 1 then
    V := Pass(W + Z);
  Result := V;
end;

{$push}{$optimization nolevel3}
function XorItself(X: Int64): Int64; noinline;
var
  V: LongInt;
begin
  V := LongInt(X);
  V := LongInt(V * 1);
  V := LongInt(V xor V);
  Result := Int64(V) + X;
end;
{$pop}

var
  B: Byte;
  L: LongWord;
  P: ShortInt;
  Raised: Boolean;
  W: Word;

function Found(AIndex: Int64; out AValue: LongWord): Boolean; noinline;
begin
  AValue := 7;
  Result := AIndex > 5;
end;

function KeepOrFound(AIndex, AStart: Int64): Int64; noinline;
var
  Value: LongWord;
begin
  Result := AStart;
  if Found(AIndex, Value) then
    Result := Value;
end;

function KeepOrStacked(A, B: LongInt; AStart, C, D, E, F: Int64; AValue: LongWord): Int64; noinline;
begin
  if A < B then
    AStart := AValue;
  Result := AStart;
end;

function WideOrSmall(AIndex: Int64; P: PInt64): Int64; noinline;
var
  First, Value: LongWord;
  Big: Int64;
begin
  Found(AIndex, First);
  Found(AIndex, Value);
  Move(P^, Big, SizeOf(Big));
  Result := First;
  if Result < AIndex then
    Result := Big
  else
    Result := Value;
end;

function KeepOrGlobal(A, B: LongInt; AStart: Int64): Int64; noinline;
begin
  if A < B then
    AStart := High32;
  Result := AStart;
end;

procedure Collect(AValue: Int64); noinline;
begin
  Total := Total * 100 + AValue;
end;

function KeepOrKnown(A, B: LongInt; AStart, AOther: Int64): Int64; noinline;
var
  Value: LongWord;
begin
  Value := 7;
  if B = 3 then
    Value := Value;
  if A > 1 then
  begin
    AOther := Value;
    AStart := AOther;
  end;
  Collect(Value);
  Inc(Total, AOther);
  Result := AStart;
end;

procedure KeepOrFour(A: LongInt; X: Int64); noinline;
begin
  if A > 1 then
    X := 4;
  if A > 1 then
    X := 4;
  Collect(X);
  Collect(X);
end;

procedure Toggle(var AValue: LongWord); noinline;
begin
  AValue := AValue xor 5;
end;

procedure ZeroInBranch(A: LongInt; G: LongWord); noinline;
var
  Q0, Q2, Q3: Int64;
  L0, L1, L2, M: LongWord;
  S0: LongInt;
begin
  M := G;
  Toggle(M);
  Q3 := 3;
  L0 := LongWord(A);
  S0 := A;
  L1 := 5;
  L2 := 5;
  if A = 1 then
    Q0 := LongWord(0)
  else
  begin
    Q2 := L0;
    Q3 := LongWord(0);
    L0 := G;
    Q0 := M;
    L2 := M;
  end;
  Collect(Q3);
end;

procedure OtherPointer(P: PInt64; A, B: Int64); noinline;
var
  X: Int64;
begin
  if P^ = 5 then
  begin
    X := A;
    P := nil;
  end
  else
  begin
    X := P^;
    P := PInt64(PtrUInt(B));
  end;
  Collect(X + Int64(PtrUInt(P)));
end;

begin
  Count := 40;
  LoadedAgain(100, @W);
  Check(Wide[1] + W, 2, 1);
  Flags := 84;
  W := 110;
  RepeatedOr(@W, @Total);
  Check(Total, 192, 2);
  Check(Low32($1FFFFFFFF, 3), 3, 3);
  Check(High32, 2, 4);
  Check(LowWord(@W), 65535, 5);
  Check(NotShort(1), -2, 6);
  Check(StoreAndLoad(0, @L), 4294967281, 7);
  Check(ShiftedByte(30), 224, 8);
  Check(Twice(3), 48, 9);
  Check(XorSelf(100, 30, @Longs[2]), 4294967265, 10);
  L := 217;
  HighLong(L);
  Check(L, 0, 11);
  B := 217;
  HighByte(B);
  Check(B, 0, 12);
  Check(MaskSign(-8), 65528, 13);
  Check(Above(3), 0, 14);
  Check(DoubleWord(3), 6, 15);
  Check(DoubleLong(3), 3, 16);
  Check(Doubled, 6, 17);
  Words[1] := 31;
  SumOfBytes(3, 100, @Words[1]);
  Check(Words[3], 137, 18);
  StoreThree(0, @Cards[1], @Cards[1]);
  Check(Cards[1], 0, 19);
  Count := 114;
  DropBits(@Small[1]);
  Check(Small[2], 8, 20);
  SumOfSquares(30, @Longs[1]);
  Check(Longs[1], 1830, 21);
  P := 5;
  High32 := 91;
  HighOfWord(0, 0, 100, 3, @P);
  Check(P, 0, 22);
  Words[2] := 57;
  Check(LoadTwice(0, @Words[1]), 1, 23);
  Check(Negate(Low(LongInt)), 2147483648, 24);
  Check(Negate(5), -5, 25);
  Raised := False;
  try
    NegateChecked(3);
  except
    on EIntOverflow do
      Raised := True;
  end;
  Check(Ord(Raised), 1, 26);
  Check(BitBelowZero(16), 0, 27);
  Check(MaskAboveZero(-83), 0, 28);
  Check(LoadStored(7, 100, 100, 7, @Wide[3], @Wide[1]), 129, 29);
  Bytes[1] := 9;
  Bytes[2] := 64;
  Check(MaskAndLoad(100, 3), 9, 30);
  Check(Bytes[2], 63, 31);
  Check(NotRun(False), 7, 32);
  Cards[1] := 12;
  Cards[2] := 9;
  Check(HighOrLow(100, 0, @Cards[1], @Cards[1]), 4294901771, 33);
  Total := 9;
  InRange(7, @Total);
  Check(Total, 1, 34);
  Longs[1] := 31;
  Longs[2] := 105;
  Check(ZeroProduct(100, @Longs[1], @Longs[1]), 0, 35);
  Check(NotStored(False), 7, 36);
  StoreDown(@Longs[2], 11, 22);
  Check(Longs[1], 22, 37);
  Check(Longs[2], 11, 38);
  Check(NotDivided(False, 5), 7, 39);
  Check(Quadruple(10), 40, 40);
  Check(TimesSix(10), 60, 41);
  Check(ShiftIf(1600, 1, 5), 800, 42);
  Check(ShiftIf(1600, 5, 1), 100, 43);
  Check(XorItself(7), 7, 44);
  Check(ScaledAdd(10), 103, 45);
  NodeA := Default(TNode);
  for I := 0 to 5 do
    NodeA.Values[I] := 3 * I + 1;
  NodeB := NodeA;
  NodeC := NodeA;
  NodeA.Next := @NodeB;
  NodeA.Other := @NodeC;
  NodeA.Link := LinkTo(@NodeB);
  NodeB.Link := LinkTo(@NodeC);
  NodeB.Size := 9;
  NodeC.Link := LinkTo(@NodeA);
  Check(LinkedSize(@NodeA, 2), 41, 46);
  Check(Adjusted(@NodeA, 2), 36, 47);
  Check(LongInt(CountPlain(@NodeA, @NodeC, 2) - LongInt(NodeA.Link)), 43, 48);
  Wide[1] := -1;
  High32 := 7;
  Check(KeepOrFound(1, -1), -1, 49);
  Check(KeepOrStacked(2, 1, -1, 0, 0, 0, 0, 7), -1, 50);
  Check(WideOrSmall(9, @Wide[1]), -1, 51);
  Check(KeepOrGlobal(2, 1, -1), -1, 52);
  Check(KeepOrKnown(0, 5, -1, 1), -1, 53);
  Total := 0;
  KeepOrFour(0, 9);
  Check(Total, 909, 54);
  Total := 0;
  ZeroInBranch(7, 9);
  Check(Total, 0, 55);
  Total := 0;
  Wide[0] := 5;
  OtherPointer(@Wide[0], 1, 2);
  Check(Total, 1, 56);
  Total := 0;
  Wide[0] := 7;
  OtherPointer(@Wide[0], 1, 2);
  Check(Total, 9, 57);
  if Failures > 0 then
    Halt(1);
  WriteLn('peephole ok');
end.
