{ %OPT=-O1 }
{ smoke-bitjump.pas: the smoke row <target>:bitjump (SMOKE_BITJUMP in toolchain.conf). Two conditions in a row test bits
  of the same number and lead to different places. On x86, the peephole optimizer joined the two tests also when only
  the second one was for "not 0", and then the second place was reached where the first one was right (patch 0351,
  issue #245). Prints "bitjump ok", or the wrong results and exits with 1. }
{$mode objfpc}
{$Q-}
{$R-}
program bitjump;

var
  Failed: Boolean = False;

function BitThenAny(N: LongInt): LongInt; noinline;
begin
  if (N and 8) <> 0 then
    Exit(1);
  if N <> 0 then
    Exit(2);
  Result := 3;
end;

function AnyThenBit(N: LongInt): LongInt; noinline;
begin
  if N <> 0 then
    Exit(1);
  if (N and 8) <> 0 then
    Exit(2);
  Result := 3;
end;

function BitThenBit(N: LongInt): LongInt; noinline;
begin
  if (N and 8) <> 0 then
    Exit(1);
  if (N and 4) <> 0 then
    Exit(2);
  Result := 3;
end;

function BothToOnePlace(N: LongInt): LongInt; noinline;
begin
  if ((N and 8) <> 0) or (N <> 0) then
    Exit(1);
  Result := 3;
end;

function Nested(N, A, B: LongInt): LongInt; noinline;
begin
  Result := 1;
  if (N and $8000000) = 0 then
  begin
    if (N <> 0) or (A < B) then
    begin
    end;
    Result := 2;
  end;
end;

function InsideByte(N: Byte; A: LongInt): LongInt; noinline;
begin
  if (N and 8) = 0 then
  begin
    if N = 0 then
      Result := A
    else
      Result := 1;
  end
  else
    Result := 3;
end;

function InsideWord(N: Word; A: LongInt): LongInt; noinline;
begin
  if (N and $100) = 0 then
  begin
    if N = 0 then
      Result := A
    else
      Result := 1;
  end
  else
    Result := 3;
end;

function InsideLongInt(N, A: LongInt): LongInt; noinline;
begin
  if (N and $7FFFFFFF) = 0 then
  begin
    if N = 0 then
      Result := A
    else
      Result := 1;
  end
  else
    Result := 3;
end;

function InsideQWord(N: QWord; A: LongInt): LongInt; noinline;
begin
  if (N and 1) = 0 then
  begin
    if N <> 0 then
      Result := 1
    else
      Result := A;
  end
  else
    Result := 3;
end;

procedure Check(const Name: string; Found, Expected: LongInt);
begin
  if Found = Expected then
    Exit;
  WriteLn('wrong: ', Name, ' gives ', Found, ', not ', Expected);
  Failed := True;
end;

begin
  Check('BitThenAny of 8', BitThenAny(8), 1);
  Check('BitThenAny of 1', BitThenAny(1), 2);
  Check('BitThenAny of 0', BitThenAny(0), 3);
  Check('AnyThenBit of 8', AnyThenBit(8), 1);
  Check('AnyThenBit of 1', AnyThenBit(1), 1);
  Check('AnyThenBit of 0', AnyThenBit(0), 3);
  Check('BitThenBit of 12', BitThenBit(12), 1);
  Check('BitThenBit of 4', BitThenBit(4), 2);
  Check('BitThenBit of 1', BitThenBit(1), 3);
  Check('BothToOnePlace of 1', BothToOnePlace(1), 1);
  Check('BothToOnePlace of 0', BothToOnePlace(0), 3);
  Check('Nested of -1', Nested(-1, 5, 4), 1);
  Check('Nested of 1', Nested(1, 5, 4), 2);
  Check('Nested of 0', Nested(0, 5, 4), 2);
  Check('InsideByte of 8', InsideByte(8, 5), 3);
  Check('InsideByte of 1', InsideByte(1, 5), 1);
  Check('InsideByte of 0', InsideByte(0, 5), 5);
  Check('InsideWord of 256', InsideWord(256, 5), 3);
  Check('InsideWord of 1', InsideWord(1, 5), 1);
  Check('InsideWord of 0', InsideWord(0, 5), 5);
  Check('InsideLongInt of 1', InsideLongInt(1, 5), 3);
  Check('InsideLongInt of the lowest', InsideLongInt(Low(LongInt), 5), 1);
  Check('InsideLongInt of 0', InsideLongInt(0, 5), 5);
  Check('InsideQWord of 1', InsideQWord(1, 5), 3);
  Check('InsideQWord of 2^32', InsideQWord(QWord(1) shl 32, 5), 1);
  Check('InsideQWord of 0', InsideQWord(0, 5), 5);
  if Failed then
    Halt(1);
  WriteLn('bitjump ok');
end.
