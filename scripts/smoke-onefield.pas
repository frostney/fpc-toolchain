{ %OPT=-O2 }
{ smoke-onefield.pas: the smoke row <target>:onefield (SMOKE_ONEFIELD in toolchain.conf). wasm32 passes and returns a
  record with one value as that value. With a one-element array of floating-point numbers in the record the compiler
  gave its caller and the function different types, and the module did not load (patch 0300, issue #161). The same
  happened with a record of one short string, set, object or method pointer of 8 bytes (patch 0306, issue #169). On
  AArch64 the assembler refused what the compiler wrote for a record of a one-element array at -O2 (patch 0305, issue
  #168). Passes and returns such records, and others that stay in memory, directly and through a function pointer.
  Prints "onefield ok". }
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
  TPlainText = array[0..0] of string;
  TLoose = packed record A: Byte; B: Int64; C: array[0..6] of Byte; end;
  { 8 bytes that are no number, and the same with 4 bytes }
  TShort7 = record A: string[7]; end;
  TShort3 = record A: string[3]; end;
  TArrShort7 = record A: array[0..0] of string[7]; end;
{$push}{$packset 1}
  TSet8 = record A: set of 0..63; end;
  TSet4 = record A: set of 0..31; end;
{$pop}
  TObject8 = object A, B: LongInt; end;
  TObject4 = object A: LongInt; end;
  TRecObject8 = record A: TObject8; end;
  TRecObject4 = record A: TObject4; end;
  TMethodPointer = record A: procedure of object; end;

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

procedure PassLoose(A, B, C, D, E, F, G, H: Int64; Small: Byte; Loose: TLoose; Last: Byte); cdecl;
begin
  if (Small <> 7) or (Loose.A <> 1) or (Loose.B <> 2) or (Loose.C[6] <> 3) or (Last <> 8) then
  begin
    Inc(Failures);
    WriteLn('packed record on the stack: wrong');
  end;
end;

function PassText(Text: TPlainText; const Other: TPlainText): TPlainText; cdecl;
begin
  Result[0] := Text[0] + Other[0];
  Text[0] := '';
end;

{ with local variables, whose alignment the compiler knows }
procedure TestOthers;
var
  Loose: TLoose;
  Text, Other: TPlainText;
begin
  Loose.A := 1;
  Loose.B := 2;
  Loose.C[6] := 3;
  PassLoose(1, 2, 3, 4, 5, 6, 7, 8, 7, Loose, 8);
  Text[0] := 'on';
  UniqueString(Text[0]);
  Other[0] := 'e';
  Other := PassText(Text, Other);
  if (Other[0] <> 'one') or (Text[0] <> 'on') then
  begin
    Inc(Failures);
    WriteLn('array of a string, cdecl: wrong');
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
  specialize TTest<TShort7>.Test('short string of 8 bytes');
  specialize TTest<TShort3>.Test('short string of 4 bytes');
  specialize TTest<TArrShort7>.Test('array of a short string of 8 bytes');
  specialize TTest<TSet8>.Test('set of 8 bytes');
  specialize TTest<TSet4>.Test('set of 4 bytes');
  specialize TTest<TRecObject8>.Test('object of 8 bytes');
  specialize TTest<TRecObject4>.Test('object of 4 bytes');
  specialize TTest<TMethodPointer>.Test('method pointer');
  TestOthers;
  if Failures <> 0 then
    Halt(1);
  WriteLn('onefield ok, ', Tests, ' types');
end.
