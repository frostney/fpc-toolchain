{ %OPT=-O2 }
{ smoke-bitfirst.pas: the smoke row <target>:bitfirst (SMOKE_BITFIRST in toolchain.conf). Two conditions in a row test
  bits of the same number, and the first one is for "not 0". Then the second jump can never branch, but on x86 the
  peephole optimizer removed the first one from -O2 on. It did so, too, when the first jump goes past an assembler
  block (patch 0351, issue #245). Prints "bitfirst ok", or the wrong results and exits with 1. }
{$mode objfpc}
{$goto on}
{$Q-}
{$R-}
program bitfirst;

var
  Failed: Boolean = False;

function AnyByte(N: Byte): LongInt; noinline;
begin
  if N = 0 then
  begin
    if (N and 8) = 0 then
      Result := 1
    else
      Result := 2;
  end
  else
    Result := 3;
end;

function AnyWord(N: Word): LongInt; noinline;
begin
  if N = 0 then
  begin
    if (N and $4001) = 0 then
      Result := 1
    else
      Result := 2;
  end
  else
    Result := 3;
end;

function AnyLongInt(N: LongInt): LongInt; noinline;
begin
  if N = 0 then
  begin
    if (N and $7FFFFFFF) = 0 then
      Result := 1
    else
      Result := 2;
  end
  else
    Result := 3;
end;

function PastAssembler(N: LongInt): LongInt; noinline;
label
  Done;
begin
  Result := 1;
  if (N and $FF) <> 0 then
    Exit;
  if (N and 8) <> 0 then
    goto Done;
  Result := 3;
  asm
    nop
  end;
  Exit;
Done:
  Result := 2;
end;

procedure Check(const Name: string; N, Found, Expected: LongInt);
begin
  if Found = Expected then
    Exit;
  WriteLn('wrong: ', Name, ' of ', N, ' gives ', Found, ', not ', Expected);
  Failed := True;
end;

procedure CheckAll(N: LongInt);
var
  Expected: LongInt;
begin
  if N = 0 then
    Expected := 1
  else
    Expected := 3;
  Check('AnyByte', N, AnyByte(N), Expected);
  Check('AnyWord', N, AnyWord(N), Expected);
  Check('AnyLongInt', N, AnyLongInt(N), Expected);
  Check('PastAssembler', N, PastAssembler(N), 4 - Expected);
end;

begin
  CheckAll(0);
  CheckAll(1);
  CheckAll(8);
  CheckAll(9);
  if Failed then
    Halt(1);
  WriteLn('bitfirst ok');
end.
