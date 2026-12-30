{ %OPT=-O2 }
{ smoke-shland.pas: the smoke row <target>:shland (SMOKE_SHLAND in toolchain.conf). A number is shifted to the left and
  then "and" with a constant clears some of its bits. The x86 peephole optimizer removes an "and" that clears only bits
  which the shift has cleared already. For a 64-bit shift by 31 it computed these bits wrongly and removed one that was
  needed. After a shift by 31, 32 or 63 it could give the "and" a constant that the instruction cannot take, and the
  program did not compile (patch 0349, issue #243). Prints "shland ok", or the wrong numbers and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program shland;

const
  Keep7 = not Int64(7);

var
  Failed: Boolean = False;

function Bit31(Q: QWord): QWord; noinline;
begin
  Result := (Q shl 31) and QWord($80000000);
end;

function Low32(Q: QWord): QWord; noinline;
begin
  Result := (Q shl 31) and QWord($FFFFFFFF);
end;

function Signed31(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 31) and Int64($80000000);
end;

function Clear31(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 31) and Keep7;
end;

function Clear30(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 30) and Keep7;
end;

function Clear32(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 32) and Keep7;
end;

function Clear40(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 40) and Keep7;
end;

function Clear63(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 63) and Keep7;
end;

function Bit40(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 40) and (Int64(1) shl 40);
end;

{ this "and" clears only bits that are 0 already, so it can go }
function Same40(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 40) and -(Int64(1) shl 40);
end;

function Upper40(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 40) and -(Int64(1) shl 42);
end;

function Upper31(N: Int64): Int64; noinline;
begin
  Result := Int64(N shl 31) and -(Int64(1) shl 31);
end;

function Small30(N: LongInt): LongInt; noinline;
begin
  Result := LongInt(N shl 30) and LongInt(not 7);
end;

function Small31(N: LongWord): LongWord; noinline;
begin
  Result := LongWord(N shl 31) and LongWord($80000000);
end;

function Small4(N: LongWord): LongWord; noinline;
begin
  Result := LongWord(N shl 4) and LongWord($30);
end;

procedure Check(const Name: String; Found, Expected: Int64);
begin
  if Found = Expected then
    Exit;
  WriteLn('wrong: ', Name, ' gives ', Found, ', not ', Expected);
  Failed := True;
end;

begin
  Check('Bit31', Int64(Bit31(7)), 2147483648);
  Check('Low32', Int64(Low32(7)), 2147483648);
  Check('Signed31', Signed31(7), 2147483648);
  Check('Clear31', Clear31(7), 15032385536);
  Check('Clear30', Clear30(7), 7516192768);
  Check('Clear32', Clear32(7), 30064771072);
  Check('Clear40', Clear40(7), 7696581394432);
  Check('Clear63', Clear63(7), Low(Int64));
  Check('Bit40', Bit40(7), 1099511627776);
  Check('Same40', Same40(7), 7696581394432);
  Check('Upper40', Upper40(7), 4398046511104);
  Check('Upper31', Upper31(-7), -15032385536);
  Check('Small30', Small30(7), -1073741824);
  Check('Small31', Small31(7), 2147483648);
  Check('Small4', Small4(7), 48);
  if Failed then
    Halt(1);
  WriteLn('shland ok');
end.
