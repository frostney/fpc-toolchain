{ %OPT=-O2 }
{ smoke-zeroext.pas: the smoke row <target>:zeroext (SMOKE_ZEROEXT in toolchain.conf). A number that is cut to 8 or 16
  bits keeps its value when the next instruction stores another one. On MIPS the optimizer removed the cut and stored
  the wrong register (issue #182). Prints "zeroext ok". }
{$mode objfpc}{$h+}{$r-}{$q-}
program zeroext;

type
  TSmall = record A: Byte; end;
  TWide = record A: Word; end;

  TStore = class
    Key, Value: TSmall;
    WideKey, WideValue: TWide;
    B1, B2: Byte;
    W1, W2: Word;
    procedure SetRecords(const AKey: TSmall; AIndex: LongInt; AValue: TSmall);
    procedure SetWide(const AKey: TWide; AIndex: LongInt; AValue: TWide);
    procedure SetBytes(A, B: LongInt);
    procedure SetWords(A, B: LongInt);
  end;

var
  Failures: LongInt = 0;

procedure TStore.SetRecords(const AKey: TSmall; AIndex: LongInt; AValue: TSmall);
begin
  Key := AKey;
  B1 := AIndex;
  Value := AValue;
end;

procedure TStore.SetWide(const AKey: TWide; AIndex: LongInt; AValue: TWide);
begin
  WideKey := AKey;
  B1 := AIndex;
  WideValue := AValue;
end;

procedure TStore.SetBytes(A, B: LongInt);
var
  First, Second: Byte;
begin
  First := A;
  Second := B;
  B2 := Second;
  B1 := First;
  Inc(W1, First + Second);
end;

procedure TStore.SetWords(A, B: LongInt);
var
  First, Second: Word;
begin
  First := A;
  Second := B;
  W2 := Second;
  W1 := First;
  Inc(B1, First + Second);
end;

procedure Check(const AName: String; AIs, AExpected: LongInt);
begin
  if AIs <> AExpected then
  begin
    WriteLn('wrong: ', AName, ' is ', AIs, ' instead of ', AExpected);
    Inc(Failures);
  end;
end;

var
  Store: TStore;
  Key, Value: TSmall;
  WideKey, WideValue: TWide;
begin
  Store := TStore.Create;
  Key.A := 5;
  Value.A := 9;
  Store.SetRecords(Key, 7, Value);
  Check('Key', Store.Key.A, 5);
  Check('Index', Store.B1, 7);
  Check('Value', Store.Value.A, 9);
  WideKey.A := $1234;
  WideValue.A := $5678;
  Store.SetWide(WideKey, 8, WideValue);
  Check('WideKey', Store.WideKey.A, $1234);
  Check('Index', Store.B1, 8);
  Check('WideValue', Store.WideValue.A, $5678);
  Store.SetBytes($10203, $40506);
  Check('B1', Store.B1, 3);
  Check('B2', Store.B2, 6);
  Check('sum of bytes', Store.W1, 9);
  Store.B1 := 0;
  Store.SetWords($10203, $40506);
  Check('W1', Store.W1, $203);
  Check('W2', Store.W2, $506);
  Check('sum of words', Store.B1, 9);
  Store.Free;
  if Failures <> 0 then
    Halt(1);
  WriteLn('zeroext ok');
end.
