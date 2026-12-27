{ smoke-onefield.pas: the smoke row <target>:onefield (SMOKE_ONEFIELD in toolchain.conf). wasm32 passes and returns a
  record with one value as that value. With a one-element array of floating-point numbers in the record the compiler
  gave its caller and the function different types, and the module did not load (patch 0300, issue #161). Passes and
  returns such records, and others that stay in memory, directly and through a function pointer. Prints
  "onefield ok". }
{$mode objfpc}{$h+}
program onefield;

type
  TDouble = record A: Double; end;
  TSingle = record A: Single; end;
  TTwo = record A, B: Single; end;
  TArrDouble = record A: array[0..0] of Double; end;
  TArrSingle = record A: array[0..0] of Single; end;
  TArrInt64 = record A: array[0..0] of Int64; end;
  TArrByte = record A: array[0..0] of Byte; end;
  TArrCurrency = record A: array[0..0] of Currency; end;
  TArrClass = record A: array[0..0] of TClass; end;
  TArrRecDouble = record A: array[0..0] of TDouble; end;
  TArrRecSingle = record A: array[5..5] of TSingle; end;
  TArrRecTwo = record A: array[0..0] of TTwo; end;
  TArrArr = record A: array[0..0] of array[2..2] of Double; end;
  TArrTwo = record A: array[0..0] of array[Boolean] of Single; end;
  TTwoElements = record A: array[0..1] of Single; end;
  TInner = record A: TArrDouble; end;
  TDeep = record A: array[0..0] of TInner; end;
  TVariantRec = record case Byte of 0: (A: Double); 1: (B: Int64); end;
  TVariantArr = record case Byte of 0: (A: array[0..0] of Double); 1: (B: array[0..0] of Single); end;
  TArrText = record A: array[0..0] of string; end;
  TDynamic = record A: array of Double; end;
  TPlainArr = array[0..0] of Double;

  generic TTest<T> = class
  type
    TCall = function(X: LongInt; V: T; const W: T; Y: LongInt): T;
    class function Call(X: LongInt; V: T; const W: T; Y: LongInt): T; static;
    class function Unset: T; static;
    class procedure Test(const Name: string); static;
  end;

var
  Product, Tests, Failures: LongInt;

class function TTest.Call(X: LongInt; V: T; const W: T; Y: LongInt): T;
begin
  Product := X * Y;
  if X = 3 then
    Result := V
  else
    Result := W;
end;

{ never sets its result, for which the compiler gives a zero of the right type }
class function TTest.Unset: T;
begin
  Product := 7;
end;

class procedure TTest.Test(const Name: string);
var
  A, B, C: T;
  Pointed: TCall;
  I: LongInt;
begin
  FillChar(A, SizeOf(T), 0);
  FillChar(B, SizeOf(T), 0);
  if not IsManagedType(T) then
    for I := 0 to SizeOf(T) - 1 do
    begin
      PByte(@A)[I] := I + 1;
      PByte(@B)[I] := 40 + I;
    end;
  Inc(Tests);
  C := Call(3, A, B, 4);
  if (Product <> 12) or (CompareByte(C, A, SizeOf(T)) <> 0) then
  begin
    Inc(Failures);
    WriteLn(Name, ': wrong');
  end;
  Pointed := @Call;
  C := Pointed(4, A, B, 4);
  if (Product <> 16) or (CompareByte(C, B, SizeOf(T)) <> 0) then
  begin
    Inc(Failures);
    WriteLn(Name, ': wrong through a function pointer');
  end;
  Unset;
  if Product <> 7 then
  begin
    Inc(Failures);
    WriteLn(Name, ': a function without a result did not run');
  end;
end;

begin
  specialize TTest<TDouble>.Test('Double');
  specialize TTest<TSingle>.Test('Single');
  specialize TTest<TTwo>.Test('two Singles');
  specialize TTest<TArrDouble>.Test('array of a Double');
  specialize TTest<TArrSingle>.Test('array of a Single');
  specialize TTest<TArrInt64>.Test('array of an Int64');
  specialize TTest<TArrByte>.Test('array of a Byte');
  specialize TTest<TArrCurrency>.Test('array of a Currency');
  specialize TTest<TArrClass>.Test('array of a class');
  specialize TTest<TArrRecDouble>.Test('array of a record of a Double');
  specialize TTest<TArrRecSingle>.Test('array of a record of a Single');
  specialize TTest<TArrRecTwo>.Test('array of a record of two Singles');
  specialize TTest<TArrArr>.Test('array of an array of a Double');
  specialize TTest<TArrTwo>.Test('array of an array of two Singles');
  specialize TTest<TTwoElements>.Test('array of two Singles');
  specialize TTest<TInner>.Test('record of a record of an array of a Double');
  specialize TTest<TDeep>.Test('array of such a record');
  specialize TTest<TVariantRec>.Test('variant record');
  specialize TTest<TVariantArr>.Test('variant record of arrays');
  specialize TTest<TArrText>.Test('array of a string');
  specialize TTest<TDynamic>.Test('dynamic array');
  specialize TTest<TPlainArr>.Test('array that is no record');
  if Failures <> 0 then
    Halt(1);
  WriteLn('onefield ok, ', Tests, ' types');
end.
