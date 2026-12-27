{ smoke-classvar.pas: the smoke row <target>:classvar (SMOKE_CLASSVAR in toolchain.conf). A class variable is no part of
  the memory of its record, so a record with one is passed like the same record without it. The compiler took it for a
  field and used other registers, or the stack (issue #185). Prints "classvar ok". }
{$mode objfpc}
{$modeswitch advancedrecords}
program classvartest;

type
  TOne = record A: LongInt; end;
  TOneWith = record A: LongInt; class var Count: LongInt; end;
  TNumbers = record A, B: LongInt; end;
  TNumbersWith = record A, B: LongInt; class var Count: LongInt; end;
  TDoubles = record A, B: Double; end;
  TDoublesWith = record A, B: Double; class var Count: LongInt; end;

  TNumbersCall = function(A: LongInt; B: TNumbersWith; C: LongInt): LongInt; cdecl;
  TDoublesCall = function(A: LongInt; B: TDoublesWith; C: LongInt): LongInt; cdecl;
  TOneResult = function(A: LongInt): TOne; cdecl;
  TNumbersResult = function(A: LongInt): TNumbers; cdecl;
  TDoublesResult = function(A: LongInt): TDoubles; cdecl;

var
  Failures: LongInt;

procedure Check(const What: string; Got, Want: LongInt);
begin
  if Got = Want then
    Exit;
  Inc(Failures);
  WriteLn(What, ': got ', Got, ' instead of ', Want);
end;

function GetNumbers(A: LongInt; B: TNumbers; C: LongInt): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord((B.A = 2) and (B.B = 3)) + 4 * Ord(C = 4);
end;

function GetDoubles(A: LongInt; B: TDoubles; C: LongInt): LongInt; cdecl;
begin
  Result := Ord(A = 1) + 2 * Ord((B.A = 2) and (B.B = 3)) + 4 * Ord(C = 4);
end;

function GiveOne(A: LongInt): TOneWith; cdecl;
begin
  Result.A := A;
end;

function GiveNumbers(A: LongInt): TNumbersWith; cdecl;
begin
  Result.A := A;
  Result.B := A + 1;
end;

function GiveDoubles(A: LongInt): TDoublesWith; cdecl;
begin
  Result.A := A;
  Result.B := A + 1;
end;

var
  Numbers: TNumbersWith;
  Doubles: TDoublesWith;
  NumbersResult: TNumbers;
  DoublesResult: TDoubles;
begin
  Numbers.A := 2;
  Numbers.B := 3;
  Doubles.A := 2;
  Doubles.B := 3;
  Check('a record of two numbers', TNumbersCall(@GetNumbers)(1, Numbers, 4), 7);
  Check('a record of two Doubles', TDoublesCall(@GetDoubles)(1, Doubles, 4), 7);
  Check('a result of one number', TOneResult(@GiveOne)(5).A, 5);
  NumbersResult := TNumbersResult(@GiveNumbers)(5);
  Check('a result of two numbers', NumbersResult.A + 10 * NumbersResult.B, 65);
  DoublesResult := TDoublesResult(@GiveDoubles)(5);
  Check('a result of two Doubles', Trunc(DoublesResult.A + 10 * DoublesResult.B), 65);
  if Failures = 0 then
    WriteLn('classvar ok')
  else
    Halt(1);
end.
