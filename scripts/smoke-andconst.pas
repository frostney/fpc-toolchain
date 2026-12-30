{ %OPT=-O2 }
{ smoke-andconst.pas: the smoke row <target>:andconst (SMOKE_ANDCONST in toolchain.conf). A number loses bits by "and"
  with a constant, and then by another "and" with more bits, or it is compared. On x86_64, the peephole optimizer joined
  a 32-bit "and" with a 64-bit one and kept the upper half that the first one clears. It also took the 64-bit constant
  -2147483648 for a power of two, so that one of its bits was enough for "equal" (patch 0350). On i386 too, it removed
  an "and" between two shifts whose bits the first shift had cleared already (patch 0353; issue #244 for both). Prints
  "andconst ok", or the wrong numbers and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program andconst;

const
  Number = Int64($1234567890ABCDEF);
  Upper33 = Int64($FFFFFFFF80000000);

var
  Failed: Boolean = False;

function CutLongWord(Q: QWord): QWord; noinline;
begin
  Result := QWord(LongWord(Q) and LongWord($FFFFFFF8)) and QWord(-16);
end;

function CutMore(N: Int64): Int64; noinline;
begin
  Result := Int64(LongWord(N) and LongWord($F0F0F0F0)) and Int64(-4096);
end;

function CutLongInt(N: Int64): Int64; noinline;
begin
  Result := Int64(LongInt(N) and LongInt(-8)) and Int64(-16);
end;

function CutSmall(N: Int64): Int64; noinline;
begin
  Result := Int64(LongWord(N) and LongWord($FFFF)) and Int64($FF0);
end;

function CutWord(N: LongWord): LongWord; noinline;
begin
  Result := LongWord(Word(N) and Word($FFF0)) and LongWord($FFFFFF00);
end;

function CutLowWord(N: LongWord): LongWord; noinline;
var
  Value: LongWord;
begin
  Value := N;
  PWord(@Value)^ := PWord(@Value)^ and $FFF0;
  Result := Value and LongWord($FFFFFF00);
end;

function UpperAllSet(N: Int64): Boolean; noinline;
begin
  Result := (N and Upper33) = Upper33;
end;

function UpperNotAllSet(N: Int64): Boolean; noinline;
begin
  Result := (N and Upper33) <> Upper33;
end;

function SignSet(N: LongInt): Boolean; noinline;
begin
  Result := (N and Low(LongInt)) = Low(LongInt);
end;

function Bit10Set(N: Int64): Boolean; noinline;
begin
  Result := (N and 1024) = 1024;
end;

function ShiftedOut(Q: QWord): QWord; noinline;
begin
  Result := QWord((Q shl 23) and 15) shl 8;
end;

function ShiftedOutLongWord(N: LongWord): LongWord; noinline;
begin
  Result := LongWord(LongWord(N shl 17) and 3) shl 10;
end;

function PartlyShiftedOut(Q: QWord): QWord; noinline;
begin
  Result := QWord((Q shl 3) and 15) shl 8;
end;

procedure Check(const Name: String; Found, Expected: Int64);
begin
  if Found = Expected then
    Exit;
  WriteLn('wrong: ', Name, ' gives $', HexStr(Found, 16), ', not $', HexStr(Expected, 16));
  Failed := True;
end;

begin
  Check('CutLongWord', Int64(CutLongWord(QWord(Number))), $90ABCDE0);
  Check('CutMore', CutMore(Number), $90A0C000);
  Check('CutLongInt', CutLongInt(Number), Int64($FFFFFFFF90ABCDE0));
  Check('CutSmall', CutSmall(Number), $DE0);
  Check('CutWord', CutWord($90ABCDEF), $CD00);
  Check('CutLowWord', CutLowWord($90ABCDEF), $90ABCD00);
  Check('UpperAllSet of all', Ord(UpperAllSet(-1)), 1);
  Check('UpperAllSet of its bits', Ord(UpperAllSet(Upper33)), 1);
  Check('UpperAllSet of bit 31', Ord(UpperAllSet($80000000)), 0);
  Check('UpperAllSet of bits 32 to 35', Ord(UpperAllSet($F00000000)), 0);
  Check('UpperNotAllSet of bit 31', Ord(UpperNotAllSet($80000000)), 1);
  Check('UpperNotAllSet of all', Ord(UpperNotAllSet(-1)), 0);
  Check('SignSet of -5', Ord(SignSet(-5)), 1);
  Check('SignSet of 5', Ord(SignSet(5)), 0);
  Check('Bit10Set of 1024', Ord(Bit10Set(1024)), 1);
  Check('Bit10Set of 5', Ord(Bit10Set(5)), 0);
  Check('ShiftedOut', Int64(ShiftedOut(QWord(Number))), 0);
  Check('ShiftedOutLongWord', ShiftedOutLongWord($90ABCDEF), 0);
  Check('PartlyShiftedOut', Int64(PartlyShiftedOut(QWord(Number))), $800);
  if Failed then
    Halt(1);
  WriteLn('andconst ok');
end.
