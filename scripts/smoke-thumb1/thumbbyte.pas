{ thumbbyte.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). A byte that is stored and
  then read again compiles as Thumb code for processors before ARMv6. The compiler wrote an "and" with a constant
  there, which they don't have, and the assembler stopped (patch 0374, issue #259). Prints "thumbbyte ok", or the wrong
  numbers and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program thumbbyte;

type
  TPair = record
    A, B: Byte;
    C: Word;
  end;
  PPair = ^TPair;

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

function StoreByte(P: PPair; N: LongInt): LongInt; noinline;
begin
  P^.A := Byte(N);
  Result := P^.A;
end;

function StoreWord(P: PPair; N: LongInt): LongInt; noinline;
begin
  P^.C := Word(N);
  Result := P^.C;
end;

function StoreText(var S: ShortString; N: LongInt): LongInt; noinline;
begin
  SetLength(S, N);
  S[0] := Chr(N);
  Result := Length(S);
end;

var
  Pair: TPair;
  S: ShortString;
begin
  Check('a byte', StoreByte(@Pair, $1234), $34);
  Check('a word', StoreWord(@Pair, $123456), $3456);
  Check('the length of a string', StoreText(S, 7), 7);
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbbyte ok');
end.
