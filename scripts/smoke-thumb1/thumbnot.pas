{ thumbnot.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). The complement of a number
  of 8 or 16 bits stays in that size in Thumb code for processors before Thumb-2 (patch 0370, issue #259). Prints
  "thumbnot ok", or the wrong numbers and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program thumbnot;

var
  Bad: LongInt = 0;

procedure Check(const What: ShortString; Got, Want: LongInt);
begin
  if Got <> Want then
  begin
    WriteLn(What, ' gives ', Got, ', not ', Want);
    Inc(Bad);
  end;
end;

function NotByte(X: Byte): LongInt; noinline;
var
  B: Byte;
begin
  B := not X;
  Result := B;
end;

function NotWord(X: Word): LongInt; noinline;
var
  W: Word;
begin
  W := not X;
  Result := W;
end;

function NotShort(X: ShortInt): LongInt; noinline;
var
  S: ShortInt;
begin
  S := not X;
  Result := S;
end;

function NotSmall(X: SmallInt): LongInt; noinline;
var
  S: SmallInt;
begin
  S := not X;
  Result := S;
end;

function NotLong(X: LongInt): LongInt; noinline;
begin
  Result := not X;
end;

begin
  Check('not Byte', NotByte(5), 250);
  Check('not Word', NotWord(5), 65530);
  Check('not ShortInt', NotShort(5), -6);
  Check('not SmallInt', NotSmall(5), -6);
  Check('not LongInt', NotLong(5), -6);
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbnot ok');
end.
