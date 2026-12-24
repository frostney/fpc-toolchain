{ %OPT=-O3 }
{ smoke-mul32to64.pas: the smoke row <target>:mul32to64 (SMOKE_MUL32TO64 in toolchain.conf), compiled with the options
  of its first line. Where the CPU multiplies 32 by 32 bits to 64, a 64-bit product and the 32-bit product of the same
  operands compared equal, so CSE (from -O2) and loop strength reduction (from -O3) used one for the other: a wrong
  value, or a program that did not compile (patch 0169, issue 77). On i386 and ARM the 64-bit product of a loop counter
  also started from a 32-bit multiply (checks 11 to 18, patch 0170, issue 78). On 64-bit CPUs a loop whose first
  product wraps did not compile (check 23, patch 0170, issue 81; 19 to 22 are other constant start values). Prints
  "mul32to64 ok". }
{$mode objfpc}
program mul32to64;

const
  Big = 100000;

type
  TBytes = array of Byte;

procedure Check(AActual, AExpected: Int64; ACode: Integer);
begin
  if AActual <> AExpected then
    begin
      WriteLn('mul32to64 FAIL: ', ACode, ', got ', AActual, ', expected ', AExpected);
      Halt(ACode);
    end;
end;

function Same(AValue: LongInt): LongInt; noinline;
begin
  Result := AValue;
end;

function WideFirst(A, B: LongInt): Int64; noinline;
begin
  Result := Int64(A) * B + LongInt(A * B);
end;

function NarrowFirst(A, B: LongInt): Int64; noinline;
begin
  Result := LongInt(A * B) + Int64(A) * B;
end;

function UnsignedWideFirst(A, B: LongWord): QWord; noinline;
begin
  Result := QWord(A) * B + LongWord(A * B);
end;

function UnsignedNarrowFirst(A, B: LongWord): QWord; noinline;
begin
  Result := LongWord(A * B) + QWord(A) * B;
end;

{ the index is a 64-bit product, the parameter a 32-bit one }
function IndexFirst(const ABytes: TBytes): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to Length(ABytes) div 6 - 1 do
    Result := Result + ABytes[I * 6] + Same(I * 6 + 2);
end;

function IndexLast(const ABytes: TBytes): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to Length(ABytes) div 6 - 1 do
    Result := Result + Same(I * 6 + 2) + ABytes[I * 6];
end;

function LoopNarrowFirst(AFirst, ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := AFirst to ALast do
    Result := Result + Same(LongInt(I * Big)) + Int64(I) * Big;
end;

function LoopWideFirst(AFirst, ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := AFirst to ALast do
    Result := Result + Int64(I) * Big + Same(LongInt(I * Big));
end;

function UnsignedLoopNarrowFirst(AFirst, ALast: LongWord): Int64; noinline;
var
  I: LongWord;
begin
  Result := 0;
  for I := AFirst to ALast do
    Result := Result + LongWord(Same(LongInt(I * Big))) + Int64(QWord(I) * Big);
end;

function UnsignedLoopWideFirst(AFirst, ALast: LongWord): Int64; noinline;
var
  I: LongWord;
begin
  Result := 0;
  for I := AFirst to ALast do
    Result := Result + Int64(QWord(I) * Big) + LongWord(Same(LongInt(I * Big)));
end;

{ a continue makes strength reduction step the product before the body, so it
  starts from the counter's first value plus or minus one }
function LoopDown(AFirst, ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := AFirst downto ALast do
    begin
      if Same(I) = 0 then
        continue;
      Result := Result + Int64(I) * Big;
    end;
end;

function LoopUp(AFirst, ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := AFirst to ALast do
    begin
      if Same(I) = 0 then
        continue;
      Result := Result + Int64(I) * Big;
    end;
end;

{ the compiler computes the first product of a loop that starts at a constant;
  it wraps like the products in the loop }
function ConstantStart(ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := -5 to ALast do
    Result := Result + Int64(QWord(I) * 7);
end;

function ConstantStartUp(ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := -5 to ALast do
    begin
      if Same(I) = 2 then
        continue;
      Result := Result + Int64(QWord(I) * 7);
    end;
end;

function ConstantStartDown(ALast: LongInt): Int64; noinline;
var
  I: LongInt;
begin
  Result := 0;
  for I := -5 downto ALast do
    begin
      if Same(I) = 2 then
        continue;
      Result := Result + Int64(QWord(I) * 7);
    end;
end;

function UnsignedConstantStartUp(ALast: LongWord): Int64; noinline;
var
  I: LongWord;
begin
  Result := 0;
  for I := 0 to ALast do
    begin
      if Same(I) = 2 then
        continue;
      Result := Result + Int64(QWord(I) * 7);
    end;
end;

function WrappingStart(ALast: SizeUInt): Int64; noinline;
var
  I: SizeUInt;
begin
  Result := 0;
  for I := 2 to ALast do
    Result := Result + Int64(I * QWord(10000000000000000000));
end;

var
  Bytes: TBytes;
  I: LongInt;
begin
  Check(WideFirst(Big, Big), 11410065408, 1);
  Check(NarrowFirst(Big, Big), 11410065408, 2);
  Check(UnsignedWideFirst(Big, Big), 11410065408, 3);
  Check(WideFirst(-7, 6), -84, 4);
  Check(NarrowFirst(-7, 6), -84, 5);
  SetLength(Bytes, 24);
  for I := 0 to High(Bytes) do
    Bytes[I] := I;
  Check(IndexFirst(Bytes), 80, 6);
  Check(IndexLast(Bytes), 80, 7);
  Check(LoopNarrowFirst(-7, -6), -2600000, 8);
  Check(LoopWideFirst(-7, -6), -2600000, 9);
  Check(UnsignedNarrowFirst(Big, Big), 11410065408, 10);
  Check(LoopNarrowFirst(Big, Big), 11410065408, 11);
  Check(LoopWideFirst(Big, Big), 11410065408, 12);
  Check(UnsignedLoopNarrowFirst(Big, Big), 11410065408, 13);
  Check(UnsignedLoopWideFirst(Big, Big), 11410065408, 14);
  Check(LoopDown(Big, Big - 1), 19999900000, 15);
  Check(LoopUp(Big, Big + 1), 20000100000, 16);
  Check(LoopDown(High(LongInt), High(LongInt)), 214748364700000, 17);
  Check(LoopUp(Low(LongInt), Low(LongInt)), -214748364800000, 18);
  Check(ConstantStart(10), 280, 19);
  Check(ConstantStartUp(10), 266, 20);
  Check(ConstantStartDown(-7), -126, 21);
  Check(UnsignedConstantStartUp(10), 371, 22);
  Check(WrappingStart(5), -7573952589676412928, 23);
  WriteLn('mul32to64 ok');
end.
