{ %OPT=-O3 }
{ smoke-variantrec.pas: the smoke row <target>:variantrec (SMOKE_VARIANTREC in toolchain.conf). A program calls routines
  of a unit that take and return records with variants, and uses such records in loops. The compiler forgot in the
  stored unit that a record has variants. So the program passed some of them in other registers than the unit expected,
  and from -O3 a loop kept the fields of a local record apart, although they share their memory.
  Prints "variantrec ok". }
{$mode objfpc}
program smokevariantrec;

uses
  variantrecunit;

var
  Failures: LongInt;

procedure Check(const What: string; Returned: Boolean; Number: Double);
begin
  if Returned and (First = 7) and (Second = Number) and (Third = 9) then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What);
end;

{ writes one variant and reads the other one; the types have to come from the unit }
function SumOfWords(Count: LongInt): Int64;
var
  Words: TWords;
  I: LongInt;
begin
  Result := 0;
  Words.Whole := 0;
  I := 0;
  while I < Count do
  begin
    Words.Whole := Int64(I) * 4294967297;
    Result := Result + Words.Low + Words.High;
    Inc(I);
  end;
end;

function BitsOfNumbers(Count: LongInt): Int64;
var
  Mixed: TMixed;
  I: LongInt;
begin
  Result := 0;
  Mixed.Whole := 0;
  I := 0;
  while I < Count do
  begin
    Mixed.Number := I;
    Result := Result + Mixed.Whole shr 32;
    Inc(I);
  end;
end;

procedure CheckLoop(const What: string; Got, Want: Int64);
begin
  if Got = Want then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What, ': ', Got, ' instead of ', Want);
end;

var
  EmptyOne: TEmptyOne;
  EmptySingle: TEmptySingle;
  SameTwice: TSameTwice;
  Singles: TSingles;
  Mixed: TMixed;
  Kind: TKind;
  KindSingle: TKindSingle;
  Outer: TOuter;
begin
  EmptyOne.Number := 8;
  EmptyOne := PassEmptyOne(7, EmptyOne, 9);
  Check('an empty variant and a Double', EmptyOne.Number = 9, 8);
  EmptySingle.Number := 8;
  EmptySingle := PassEmptySingle(7, EmptySingle, 9);
  Check('an empty variant and a Single', EmptySingle.Number = 9, 8);
  SameTwice.Number := 8;
  SameTwice := PassSameTwice(7, SameTwice, 9);
  Check('two variants with a Double', SameTwice.Number = 9, 8);
  Singles.A := 3;
  Singles.B := 4;
  Singles := PassSingles(7, Singles, 9);
  Check('two variants with two Singles', (Singles.A = 4) and (Singles.B = 5), 43);
  Mixed.Number := 8;
  Mixed := PassMixed(7, Mixed, 9);
  Check('a Double or an Int64', Mixed.Number = 9, 8);
  Kind.Kind := 2;
  Kind.Number := 3;
  Kind := PassKind(7, Kind, 9);
  Check('a selector and a Double', (Kind.Kind = 3) and (Kind.Number = 4), 23);
  KindSingle.Kind := 2;
  KindSingle.Number := 3;
  KindSingle := PassKindSingle(7, KindSingle, 9);
  Check('a selector and a Single', (KindSingle.Kind = 3) and (KindSingle.Number = 4), 23);
  Outer.Inner.Number := 8;
  Outer := PassOuter(7, Outer, 9);
  Check('a record with variants in a record', Outer.Inner.Number = 9, 8);
  EmptyOne.Number := 8;
  EmptyOne := CdeclEmptyOne(7, EmptyOne, 9);
  Check('cdecl, an empty variant and a Double', EmptyOne.Number = 9, 8);
  EmptySingle.Number := 8;
  EmptySingle := CdeclEmptySingle(7, EmptySingle, 9);
  Check('cdecl, an empty variant and a Single', EmptySingle.Number = 9, 8);
  Singles.A := 3;
  Singles.B := 4;
  Singles := CdeclSingles(7, Singles, 9);
  Check('cdecl, two variants with two Singles', (Singles.A = 4) and (Singles.B = 5), 43);
  Kind.Kind := 2;
  Kind.Number := 3;
  Kind := CdeclKind(7, Kind, 9);
  Check('cdecl, a selector and a Double', (Kind.Kind = 3) and (Kind.Number = 4), 23);
  CheckLoop('a loop with a number and its halves', SumOfWords(10), 90);
  { $3FF00000 + $40000000 }
  CheckLoop('a loop with a Double and its bits', BitsOfNumbers(3), 2146435072);
  if Failures <> 0 then
    Halt(1);
  WriteLn('variantrec ok');
end.
