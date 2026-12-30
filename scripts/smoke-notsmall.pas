{ %OPT=-O2 }
{ smoke-notsmall.pas: the smoke row <target>:notsmall (SMOKE_NOTSMALL in toolchain.conf). The complement of a number of
  8 or 16 bits stays in that size when it is compared, converted or shifted. WebAssembly has no such instruction, and
  the compiler did not cut the result of the "xor" that it uses instead (patch 0354, issue #247). Prints
  "notsmall ok", or the wrong numbers and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program notsmall;

var
  Failed: Boolean = False;

function AboveByte(N: LongInt): Boolean; noinline;
var
  Value, Other: Byte;
begin
  Value := Byte(N);
  Other := Byte(not Value);
  Result := Other > 250;
end;

function WidenByte(N: LongInt): Int64; noinline;
var
  Value, Other: Byte;
begin
  Value := Byte(N);
  Other := not Value;
  Result := Other;
end;

function HalfByte(N: LongInt): LongInt; noinline;
var
  Value, Other: Byte;
begin
  Value := Byte(N);
  Other := not Value;
  Result := Other shr 1;
end;

function WidenShortInt(N: LongInt): Int64; noinline;
var
  Value, Other: ShortInt;
begin
  Value := ShortInt(N);
  Other := not Value;
  Result := Other;
end;

function AboveWord(N: LongInt): Boolean; noinline;
var
  Value, Other: Word;
begin
  Value := Word(N);
  Other := Word(not Value);
  Result := Other > 65530;
end;

function WidenWord(N: LongInt): Int64; noinline;
var
  Value, Other: Word;
begin
  Value := Word(N);
  Other := not Value;
  Result := Other;
end;

function WidenSmallInt(N: LongInt): Int64; noinline;
var
  Value, Other: SmallInt;
begin
  Value := SmallInt(N);
  Other := not Value;
  Result := Other;
end;

function NotOfBoolean(N: LongInt): LongInt; noinline;
var
  Value, Other: Boolean;
begin
  Value := N > 5;
  Other := not Value;
  Result := Ord(Other);
end;

procedure Check(const Name: string; Found, Expected: Int64);
begin
  if Found = Expected then
    Exit;
  WriteLn('wrong: ', Name, ' gives ', Found, ', not ', Expected);
  Failed := True;
end;

begin
  Check('AboveByte', Ord(AboveByte(25)), 0);
  Check('AboveByte of 1', Ord(AboveByte(1)), 1);
  Check('WidenByte', WidenByte(25), 230);
  Check('HalfByte', HalfByte(25), 115);
  Check('WidenShortInt', WidenShortInt(25), -26);
  Check('WidenShortInt of -128', WidenShortInt(-128), 127);
  Check('AboveWord', Ord(AboveWord(25)), 0);
  Check('AboveWord of 1', Ord(AboveWord(1)), 1);
  Check('WidenWord', WidenWord(25), 65510);
  Check('WidenSmallInt', WidenSmallInt(25), -26);
  Check('NotOfBoolean', NotOfBoolean(6), 0);
  if Failed then
    Halt(1);
  WriteLn('notsmall ok');
end.
