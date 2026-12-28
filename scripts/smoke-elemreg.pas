{ %OPT=-O3 }
{ smoke-elemreg.pas: the smoke row <target>:elemreg (SMOKE_ELEMREG in toolchain.conf). Writes to and reads from arrays
  that fit into a register, alone and as fields of records. From -O2 the compiler keeps such a record in a register. It
  then wrote an element of one register's size to a copy in memory, so the record kept its old value. From -O3 it
  keeps the fields of a record in registers inside a loop, and did the same with small arrays of any integer type.
  Fields that belong into no register, such as objects, short strings and records of three bytes, were lost as well.
  So were writes to a part of a field through a typecast.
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

type
  TThree = packed record R, G, B: Byte; end;
  TThreeBefore = record C: TThree; N: LongInt; end;
  TThreeAfter = record N: Byte; C: TThree; end;
  TPlain = object N, M: SmallInt; end;
  TObjRec = record O: TPlain; end;
  TObjLoop = record N: LongInt; O: TObjRec; end;
  TShort = record S: string[3]; end;
  TShortLoop = record N: LongInt; R: TShort; end;
  TThreeLoop = record N: LongInt; X: TThreeAfter; end;

procedure CheckPart(const What: string; Got, Wanted: LongInt);
begin
  if Got = Wanted then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What, ': ', Got, ' instead of ', Wanted);
end;

function GiveObject(N, M: LongInt): TObjRec;
begin
  Result.O.N := N;
  Result.O.M := M;
end;

function TakeObject(R: TObjRec): LongInt;
begin
  Inc(R.O.N);
  R.O.M := R.O.M + 2;
  Result := R.O.N * 1000 + R.O.M;
end;

function TakeThree(R: TThreeBefore): LongInt;
begin
  R.C.G := 7;
  Inc(R.N);
  Result := R.C.R * 1000 + R.C.G * 100 + R.C.B * 10 + R.N;
end;

{ fields that belong into no integer register, in a record of a register's size }
procedure Parts(X: LongInt);
var
  Before: TThreeBefore;
  After: TThreeAfter;
  Obj: TObjRec;
  Short: TShort;
begin
  Before.C.R := X;
  Before.C.G := 2;
  Before.C.B := 3;
  Before.N := 4;
  CheckPart('three bytes before a number', Before.C.R * 1000 + Before.C.G * 100 + Before.C.B * 10 + Before.N,
    X * 1000 + 234);
  CheckPart('parameter with three bytes', TakeThree(Before), X * 1000 + 735);
  After.N := X;
  After.C.R := 2;
  After.C.G := 3;
  After.C.B := 4;
  CheckPart('three bytes after a number', After.N * 1000 + After.C.R * 100 + After.C.G * 10 + After.C.B,
    X * 1000 + 234);
  Obj.O.N := X;
  Obj.O.M := X + 1;
  CheckPart('object', Obj.O.N * 1000 + Obj.O.M, X * 1001 + 1);
  Obj := GiveObject(X, X + 1);
  Inc(Obj.O.N, 5);
  CheckPart('result with an object', Obj.O.N * 1000 + Obj.O.M, X * 1001 + 5001);
  CheckPart('parameter with an object', TakeObject(Obj), X * 1001 + 6003);
  Short.S := 'xyz';
  Short.S[2] := Char(X);
  CheckPart('short string', Ord(Short.S[2]) * 1000 + Ord(Short.S[1]), X * 1000 + Ord('x'));
end;

procedure PartLoops(Count: LongInt);
var
  Obj: TObjLoop;
  Short: TShortLoop;
  Three: TThreeLoop;
begin
  Obj.N := 0;
  Obj.O.O.N := 0;
  Obj.O.O.M := 7;
  while Obj.N < Count do begin
    Obj.O.O.N := Obj.O.O.N + 1;
    Inc(Obj.N);
  end;
  CheckLoop('an object', Obj.O.O.N, Count);
  Short.N := 0;
  Short.R.S := 'abc';
  while Short.N < Count do begin
    Short.R.S[1] := Char(65 + Short.N);
    Inc(Short.N);
  end;
  CheckLoop('a short string', Ord(Short.R.S[1]), 64 + Count);
  Three.N := 0;
  Three.X.N := 1;
  Three.X.C.R := 0;
  while Three.N < Count do begin
    Inc(Three.X.C.R);
    Three.X.N := Three.X.C.R;
    Inc(Three.N);
  end;
  CheckLoop('three bytes', Three.X.C.R * 100 + Three.X.N, Count * 101);
end;

type
  TPoint = object X, Y: SmallInt; end;

{ a field that is used through a typecast: the loop must not change a copy of it, nor read a part that is out of date }
procedure CastLoops(Count, Index: LongInt);
type
  TFour = array[0..3] of Byte;
  TEight = array[0..7] of Byte;
  TText = string[3];
var
  Four: record I, N: LongInt; end;
  Eight: record Q: Int64; N: LongInt; end;
  Real: record D: Double; N: LongInt; end;
  Text: record I, N: LongInt; end;
  Point: record I, N: LongInt; end;
  Sign: record S: SmallInt; N: LongInt; end;
  Reads: record I, N, Sum: LongInt; end;
begin
  Four.I := 0;
  Four.N := 0;
  while Four.N < Count do begin
    TFour(Four.I)[1] := Four.N;
    Inc(Four.N);
  end;
  CheckLoop('a cast to four bytes', TFour(Four.I)[1], Count - 1);
  Eight.Q := 0;
  Eight.N := 0;
  repeat
    TEight(Eight.Q)[Index] := Eight.N;
    Inc(Eight.N);
  until Eight.N >= Count;
  CheckLoop('a cast to eight bytes', TEight(Eight.Q)[Index], Count - 1);
  Real.D := 0;
  Real.N := 0;
  while Real.N < Count do begin
    TEight(Real.D)[Index] := Real.N;
    Inc(Real.N);
  end;
  CheckLoop('a cast of a Double', TEight(Real.D)[Index], Count - 1);
  Text.I := 0;
  Text.N := 0;
  while Text.N < Count do begin
    TText(Text.I)[1] := Char(Text.N);
    Inc(Text.N);
  end;
  CheckLoop('a cast to a short string', Ord(TText(Text.I)[1]), Count - 1);
  Point.I := 0;
  Point.N := 0;
  while Point.N < Count do begin
    TPoint(Point.I).Y := Point.N;
    Inc(Point.N);
  end;
  CheckLoop('a cast to an object', TPoint(Point.I).Y, Count - 1);
  Sign.S := 0;
  Sign.N := 0;
  while Sign.N < Count do begin
    Word(Sign.S) := 65535 - Sign.N;
    Inc(Sign.N);
  end;
  CheckLoop('a cast to another sign', Sign.S, -Count);
  Reads.I := 0;
  Reads.N := 0;
  Reads.Sum := 0;
  while Reads.N < Count do begin
    Reads.Sum := Reads.Sum + Ord(TText(Reads.I)[1]) + TFour(Reads.I)[Index and 3];
    Reads.I := Reads.I + $01010101;
    Inc(Reads.N);
  end;
  CheckLoop('reads through a cast', Reads.Sum, Count * (Count - 1));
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
  Parts(6);
  PartLoops(10);
  CastLoops(10, 2);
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
