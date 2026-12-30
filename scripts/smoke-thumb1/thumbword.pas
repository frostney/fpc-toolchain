{ thumbword.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). A ShortInt that becomes a
  Word compiles as Thumb code and keeps its value. From ARMv6 on, the compiler wrote "sxtb16", which the processors of
  the M profile don't have, and the assembler stopped (patch 0375, issue #259). Prints "thumbword ok", or the wrong
  numbers and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program thumbword;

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

function ToWord(X: ShortInt): Word; noinline;
begin
  Result := Word(X);
end;

function ToSmall(X: ShortInt): SmallInt; noinline;
begin
  Result := X;
end;

function ToLong(X: ShortInt): LongInt; noinline;
begin
  Result := X;
end;

function Above(X: ShortInt): Boolean; noinline;
var
  W: Word;
begin
  W := Word(X);
  Result := W > 65530;
end;

begin
  Check('-3 as Word', ToWord(-3), 65533);
  Check('5 as Word', ToWord(5), 5);
  Check('-3 as SmallInt', ToSmall(-3), -3);
  Check('-3 as LongInt', ToLong(-3), -3);
  Check('-3 as Word above 65530', Ord(Above(-3)), 1);
  Check('-30 as Word above 65530', Ord(Above(-30)), 0);
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbword ok');
end.
