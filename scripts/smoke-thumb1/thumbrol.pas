{ thumbrol.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). A rotation to the left goes
  to the left in Thumb code for processors before Thumb-2, which only have a rotation to the right (patch 0371, issue
  #259). Prints "thumbrol ok", or the wrong numbers and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program thumbrol;

var
  Bad: LongInt = 0;

procedure Check(const What: ShortString; Got, Want: LongWord);
begin
  if Got <> Want then
  begin
    WriteLn(What, ' gives ', HexStr(Got, 8), ', not ', HexStr(Want, 8));
    Inc(Bad);
  end;
end;

function Left(X: LongWord; N: Byte): LongWord; noinline;
begin
  Result := RolDWord(X, N);
end;

function LeftBy5(X: LongWord): LongWord; noinline;
begin
  Result := RolDWord(X, 5);
end;

function Right(X: LongWord; N: Byte): LongWord; noinline;
begin
  Result := RorDWord(X, N);
end;

function RightBy5(X: LongWord): LongWord; noinline;
begin
  Result := RorDWord(X, 5);
end;

function LeftByte(X, N: Byte): Byte; noinline;
begin
  Result := RolByte(X, N);
end;

function LeftWord(X: Word; N: Byte): Word; noinline;
begin
  Result := RolWord(X, N);
end;

function RightWord(X: Word; N: Byte): Word; noinline;
begin
  Result := RorWord(X, N);
end;

const
  Value = $81234567;
var
  I: LongInt;
  Number: ShortString;
begin
  for I := 0 to 31 do
  begin
    Str(I, Number);
    Check('left by ' + Number, Left(Value, I), LongWord((QWord(Value) shl I) or (QWord(Value) shr (32 - I))));
    Check('right by ' + Number, Right(Value, I), LongWord((QWord(Value) shl (32 - I)) or (QWord(Value) shr I)));
  end;
  Check('left by the constant 5', LeftBy5(Value), $2468ACF0);
  Check('right by the constant 5', RightBy5(Value), $3C091A2B);
  Check('a Byte to the left', LeftByte($81, 1), 3);
  Check('a Word to the left', LeftWord($8001, 4), $18);
  Check('a Word to the right', RightWord($8001, 4), $1800);
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbrol ok');
end.
