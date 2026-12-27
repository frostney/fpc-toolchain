{ %OPT=-O3 }
{ smoke-elemreg.pas: the smoke row <target>:elemreg (SMOKE_ELEMREG in toolchain.conf). Writes to and reads from arrays
  that fit into a register, alone and as fields of records. From -O2 the compiler keeps such a record in a register. It
  then wrote an element of one register's size to a copy in memory, so the record kept its old value. From -O3 it
  keeps the fields of a record in registers inside a loop, and did the same with small arrays of any integer type.
  Prints "elemreg ok". }
{$mode objfpc}{$h+}
program smokeelemreg;

var
  Failures: LongInt;

type
  generic TArrays<T> = class
  type
    TOne = array[0..0] of T;
    TTwo = array[0..1] of T;
    TRecOne = record A: array[0..0] of T; end;
    TRecFive = record A: array[5..5] of T; end;
    TRecTwo = record A: array[0..1] of T; end;
    TRecBefore = record X: T; A: array[0..0] of T; end;
    TRecAfter = record A: array[0..0] of T; X: T; end;
    TRecRec = record R: TRecOne; end;
    TElement = record V: T; end;
    TRecElement = record A: array[0..0] of TElement; end;
    TArrElement = array[0..0] of TElement;
    TArrRec = array[0..0] of TRecOne;
    TRecArrArr = record A: array[0..0] of TOne; end;
    TRecPacked = packed record A: array[0..0] of T; end;
    TRecVariant = record case Boolean of False: (A: array[0..0] of T); True: (N: PtrInt); end;
  class procedure Check(const What: string; const Got, Wanted: T);
  class procedure Locals(const What: string; const X, Y: T);
  class function Give(const X: T): TRecOne;
  class procedure Take(const What: string; R: TRecOne; const X, Y: T);
  class procedure Test(const What: string; const X, Y: T);
  end;

class procedure TArrays.Check(const What: string; const Got, Wanted: T);
begin
  if Got = Wanted then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What);
end;

class procedure TArrays.Locals(const What: string; const X, Y: T);
var
  One: TOne;
  Two: TTwo;
  RecOne, Copied: TRecOne;
  RecFive: TRecFive;
  RecTwo: TRecTwo;
  RecBefore: TRecBefore;
  RecAfter: TRecAfter;
  RecRec: TRecRec;
  RecElement: TRecElement;
  ArrElement: TArrElement;
  ArrRec: TArrRec;
  RecArrArr: TRecArrArr;
  RecPacked: TRecPacked;
  RecVariant: TRecVariant;
begin
  One[0] := X;
  Check(What + ', array', One[0], X);
  Two[0] := X;
  Two[1] := Y;
  Check(What + ', first of two', Two[0], X);
  Check(What + ', second of two', Two[1], Y);
  RecOne.A[0] := X;
  Check(What + ', record', RecOne.A[0], X);
  Copied := RecOne;
  Check(What + ', copied record', Copied.A[0], X);
  RecFive.A[5] := X;
  Check(What + ', index 5', RecFive.A[5], X);
  RecTwo.A[0] := X;
  RecTwo.A[1] := Y;
  Check(What + ', record, first of two', RecTwo.A[0], X);
  Check(What + ', record, second of two', RecTwo.A[1], Y);
  RecBefore.X := X;
  RecBefore.A[0] := Y;
  Check(What + ', field before', RecBefore.X, X);
  Check(What + ', after a field', RecBefore.A[0], Y);
  RecAfter.A[0] := X;
  RecAfter.X := Y;
  Check(What + ', before a field', RecAfter.A[0], X);
  Check(What + ', field after', RecAfter.X, Y);
  RecRec.R.A[0] := X;
  Check(What + ', record in a record', RecRec.R.A[0], X);
  RecElement.A[0].V := X;
  Check(What + ', record of records', RecElement.A[0].V, X);
  ArrElement[0].V := X;
  Check(What + ', array of records', ArrElement[0].V, X);
  ArrRec[0].A[0] := X;
  Check(What + ', array of records of arrays', ArrRec[0].A[0], X);
  RecArrArr.A[0][0] := X;
  Check(What + ', array of arrays', RecArrArr.A[0][0], X);
  RecPacked.A[0] := X;
  Check(What + ', packed record', RecPacked.A[0], X);
  RecVariant.A[0] := X;
  Check(What + ', variant', RecVariant.A[0], X);
end;

class function TArrays.Give(const X: T): TRecOne;
begin
  Result.A[0] := X;
end;

class procedure TArrays.Take(const What: string; R: TRecOne; const X, Y: T);
begin
  Check(What + ', parameter', R.A[0], X);
  R.A[0] := Y;
  Check(What + ', changed parameter', R.A[0], Y);
end;

class procedure TArrays.Test(const What: string; const X, Y: T);
begin
  Locals(What, X, Y);
  Take(What, Give(X), X, Y);
end;

type
  TBytes = record N: Int64; A: array[0..7] of Byte; end;
  TNumbers = record N: LongInt; A: array[0..1] of LongInt; end;
  TWords = record N: LongInt; A: array[0..3] of Word; end;
  TBytesInside = record N: LongInt; R: record A: array[0..3] of Byte; end; end;
  TWide = 0..$1FFFFFFFFFFFFFFF;

procedure CheckLoop(const What: string; Got, Wanted: LongInt);
begin
  if Got = Wanted then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What, ' in a loop: ', Got, ' instead of ', Wanted);
end;

{ the loops change an element and another field of the same record }
procedure Loops(Count, Index: LongInt);
var
  Bytes: TBytes;
  Numbers: TNumbers;
  Words: TWords;
  Inside: TBytesInside;
  Total: LongInt;
begin
  Bytes.N := 0;
  Bytes.A[0] := 0;
  Bytes.A[Index] := 0;
  Bytes.A[7] := 5;
  while Bytes.N < Count do begin
    Bytes.A[0] := Bytes.A[0] + 1;
    Bytes.A[Index] := Bytes.A[Index] + 2;
    Bytes.N := Bytes.N + 1;
  end;
  CheckLoop('a byte', Bytes.A[0], Count);
  CheckLoop('a byte at a variable index', Bytes.A[Index], 2 * Count);
  CheckLoop('another byte', Bytes.A[7], 5);
  Numbers.N := 0;
  Numbers.A[1] := 0;
  while Numbers.N < Count do begin
    Numbers.A[1] := Numbers.A[1] + 3;
    Numbers.N := Numbers.N + 1;
  end;
  CheckLoop('a LongInt', Numbers.A[1], 3 * Count);
  Words.N := 0;
  Words.A[2] := 0;
  repeat
    Inc(Words.A[2]);
    Inc(Words.N);
  until Words.N >= Count;
  CheckLoop('a Word', Words.A[2], Count);
  Inside.N := 0;
  Inside.R.A[1] := 0;
  while Inside.N < Count do begin
    Inside.R.A[1] := Inside.R.A[1] + 1;
    Inside.N := Inside.N + 1;
  end;
  CheckLoop('a byte in an inner record', Inside.R.A[1], Count);
  Total := 0;
  Bytes.N := 0;
  Bytes.A[0] := 9;
  while Bytes.N < Count do begin
    Total := Total + Bytes.A[0];
    Bytes.N := Bytes.N + 1;
  end;
  CheckLoop('a read byte', Total, 9 * Count);
end;

{ the element has the size of a register, but not all of its bits belong to the array }
procedure PackedBits(X: Int64);
var
  Wide: bitpacked array[0..0] of TWide;
begin
  Wide[0] := X;
  if Wide[0] = X then
    Exit;
  Inc(Failures);
  WriteLn('wrong: bitpacked array');
end;

begin
  Loops(10, 2);
  PackedBits($123456789ABCDEF);
  specialize TArrays<Byte>.Test('Byte', 200, 7);
  specialize TArrays<Word>.Test('Word', 60000, 7);
  specialize TArrays<LongInt>.Test('LongInt', -70000, 7);
  specialize TArrays<Int64>.Test('Int64', -5000000000, 7);
  specialize TArrays<Single>.Test('Single', 2.5, 7);
  specialize TArrays<Double>.Test('Double', -0.75, 7);
  specialize TArrays<Pointer>.Test('Pointer', @Failures, nil);
  specialize TArrays<TClass>.Test('TClass', TObject, nil);
  if Failures = 0 then
    WriteLn('elemreg ok')
  else
    Halt(1);
end.
