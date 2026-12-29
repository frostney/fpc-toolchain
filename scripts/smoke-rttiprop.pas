{ smoke-rttiprop.pas: the smoke row <target>:rttiprop (SMOKE_RTTIPROP in toolchain.conf). What the Rtti unit still
  passed wrong after patch 0298 (issue #163): the value of a property whose write method takes it as const, the
  accessors of indexed properties that are virtual or mix fields and methods, a Currency with more than 15 digits,
  open arrays and untyped parameters of callbacks, and values of another type that a callback stores. Prints
  "rttiprop ok". }
{$mode objfpc}{$h+}
program rttiprop;

{$if FPC_FULLVERSION >= 30301}
  {$define Extended_Rtti} { 3.2.4 has it only for published properties, and sets no records }
  {$rtti explicit methods([vcPrivate,vcPublic,vcPublished]) properties([vcPublic,vcPublished])}
{$endif}
{$if not defined(CPUX86_64) or defined(WIN64) or defined(FFI_MANAGER)}
  {$define Can_Invoke} { on x86_64 Linux and macOS the Rtti unit has no Invoke of its own }
{$endif}
{$ifndef CPUWASM32}
  {$define Callbacks} { wasm32 cannot make a routine at run time, but has the thunks of TVirtualInterface }
{$endif}
{$if defined(CPUMIPS) or defined(CPUPOWERPC) or defined(CPUPOWERPC64) or defined(CPUSPARC64)}
  {$define NoVirtual} { the Rtti unit has no TVirtualInterface there }
{$endif}
{$if not (defined(WIN64) and (FPC_FULLVERSION < 30301))}
  {$define Exceptions} { 3.2.4 has no unwind information for such a routine on 64-bit Windows }
{$endif}

uses
  SysUtils, {$ifdef Extended_Rtti}Variants,{$endif} TypInfo, Rtti {$ifdef FFI_MANAGER}, ffi.manager{$endif};

type
{$ifdef Extended_Rtti}
  TRec1 = record A: Byte; end;
  TRec2 = record A: Word; end;
  TRec4 = record A: LongInt; end;
  TRec8 = record A, B: LongInt; end;
  TRec12 = record A, B, C: LongInt; end;
  TRec24 = record A, B, C: Int64; end;
  TRecDouble = record A: Double; end;
  TRecExtended = record A: Extended; end;
  TRecTexts = record A, B: AnsiString; end;
  TArr4 = array[0..3] of Byte;

  generic TProps<T> = class
  private
    FValue, FKey: T;
    FIndex: LongInt;
    class var FShared: T;
    function GetValue: T;
    procedure SetConst(const Value: T);
    procedure SetValue(Value: T);
    function GetIndexed(Index: LongInt): T;
    procedure SetIndexedConst(Index: LongInt; const Value: T);
    procedure SetIndexed(Index: LongInt; Value: T);
    function GetKeyed(const Key: T; Index: LongInt): T;
    procedure SetKeyedConst(const Key: T; Index: LongInt; const Value: T);
    procedure SetKeyed(const Key: T; Index: LongInt; Value: T);
    function GetConstRef(constref Index: LongInt): T;
    procedure SetConstRef(constref Index: LongInt; const Value: T);
    class function GetShared: T; static;
    class procedure SetShared(const Value: T); static;
  protected
    function GetVirtual(Index: LongInt): T; virtual;
    procedure SetVirtual(Index: LongInt; const Value: T); virtual;
    procedure SetMixed(const Value: T); virtual;
  public
    property Plain: T read GetValue write SetValue;
    property PlainConst: T read GetValue write SetConst;
    property Mixed: T read FValue write SetMixed;
    property Indexed: T index 7 read GetIndexed write SetIndexed;
    property IndexedConst: T index 8 read GetIndexed write SetIndexedConst;
    property Keyed[Key: T; Index: LongInt]: T read GetKeyed write SetKeyed;
    property KeyedConst[Key: T; Index: LongInt]: T read GetKeyed write SetKeyedConst;
    property Virtuals[Index: LongInt]: T read GetVirtual write SetVirtual;
    property HalfRead[Index: LongInt]: T read GetVirtual write SetIndexed;
    property HalfWritten[Index: LongInt]: T read GetIndexed write SetVirtual;
    property ByAddress[constref Index: LongInt]: T read GetConstRef write SetConstRef;
{$push}{$varpropsetter on} { the write method can take the index in another way than the property }
    property ByEither[constref Index: LongInt]: T read GetConstRef write SetIndexed;
{$pop}
    class property Shared: T read GetShared write SetShared;
    class procedure Test(const Name: string; const Value, Other: T);
  end;

  generic TDerived<T> = class(specialize TProps<T>)
  protected
    function GetVirtual(Index: LongInt): T; override;
    procedure SetVirtual(Index: LongInt; const Value: T); override;
    procedure SetMixed(const Value: T); override;
  end;
{$endif}

  TName = string[10];
  TSeven = string[7]; { as large as a pointer on 64-bit processors }
  TColor = (Red, Green, Blue);
  TIntPointer = ^LongInt;
  TOwnInt = type NativeInt;
  TOwnMoney = type Currency;
  { what a callback writes to; the byte behind a name shows a write that is too long }
  TOthers = record
    A: Int64;
    B: Double;
    C: string;
    D: Single;
    E: UnicodeString;
    F: Currency;
    G: Byte;
    Nil_, Any: Pointer;
    Name: TName;
    Behind: array[0..299] of Byte;
    Long: ShortString;
    Raw: RawByteString;
    Color: TColor;
    Truth: LongBool;
    Address: TIntPointer;
    Own: TOwnInt;
    Money: TOwnMoney;
    Small: Boolean;
    Letter: AnsiChar;
    Wide: WideChar;
  end;

{$push}{$m+}
  TMoney = class
  private
    FAmount: Currency;
    function GetAmount: Currency;
    procedure SetAmount(Value: Currency);
    function GetIndexed(Index: LongInt): Currency;
    procedure SetIndexed(Index: LongInt; const Value: Currency);
  published
    property Field: Currency read FAmount write FAmount;
    property OnlyRead: Currency read FAmount;
    property OnlyWritten: Currency write FAmount;
    property Method: Currency read GetAmount write SetAmount;
    property Indexed: Currency index 3 read GetIndexed write SetIndexed;
  end;

  IVirtual = interface
    ['{5D3C1B46-6E0C-4B7E-9A39-0B6C1C9B7A12}']
    function All(var Any; const Numbers: array of LongInt; var Words: array of Word; Number: LongInt;
      var Changed: LongInt; const Texts: array of string; out Results: array of LongInt): LongInt;
    procedure Doubles(const Numbers: array of Double);
    procedure Untyped(const Any; var Written; var Left);
    procedure Other(var A: Int64; var B: Double; var C: string; var D: Single; var E: UnicodeString; var F: Currency;
      var G: Byte; var Nil_, Any; var Name: TName; var Long: ShortString; var Raw: RawByteString; var Color: TColor;
      var Truth: LongBool; var Address: TIntPointer; var Own: TOwnInt; var Money: TOwnMoney;
      var Small: Boolean; var Letter: AnsiChar; var Wide: WideChar);
    procedure Names(var Names: array of TName; const Texts: array of ShortString);
    function Wide: UnicodeString;
    procedure TooSmall(var A: string);
{$ifdef Extended_Rtti}
    procedure Variants(var Seven: TSeven; var Truth: LongBool; var Letter: WideChar; var Number: Byte;
      var Money: Currency; var Text: string; var Real: Double);
{$endif}
  end;
{$pop}

  TAll = function(var Any; const Numbers: array of LongInt; var Words: array of Word; Number: LongInt;
    var Changed: LongInt; const Texts: array of string; out Results: array of LongInt): LongInt;
  TOther = procedure(var A: Int64; var B: Double; var C: string; var D: Single; var E: UnicodeString; var F: Currency;
    var G: Byte; var Nil_, Any; var Name: TName; var Long: ShortString; var Raw: RawByteString; var Color: TColor;
    var Truth: LongBool; var Address: TIntPointer; var Own: TOwnInt; var Money: TOwnMoney;
    var Small: Boolean; var Letter: AnsiChar; var Wide: WideChar);
  TDoubleResult = function: Double;
  TWideResult = function: UnicodeString;
{$ifdef Extended_Rtti}
  TVariantResult = function: Variant;
  TVariants = procedure(var Seven: TSeven; var Truth: LongBool; var Letter: WideChar; var Number: Byte;
    var Money: Currency; var Text: string; var Real: Double);
{$endif}
  TTooSmall = procedure(var A: string);

  TAnswer = class
    procedure CheckAll(const Args: TValueArray; First: LongInt; out aResult: TValue);
    procedure SetOther(const Args: TValueArray; First: LongInt);
{$ifdef Extended_Rtti}
    procedure SetVariants(const Args: TValueArray; First: LongInt);
{$endif}
    procedure GoAll(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
{$ifdef Callbacks}
    procedure GoOther(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
{$endif}
    procedure GoMethod(aMethod: TRttiMethod; const aArgs: TValueArray; out aResult: TValue);
  end;

const
  { times 10000; the last digits get lost in a Double, and those of the last two when an Extended is divided by 10000 }
  Amounts: array[0..6] of Int64 = (High(Int64), -High(Int64), 9007199254740993, High(Int64) - 2, 1234567890123456789,
    9223372036854775795, 9223372036854775787);

  { of 7 amounts and two more properties, a virtual interface, 12 types of properties, and functions made at run time }
  ExpectedChecks = 7 * 9 + 2 {$ifdef Extended_Rtti} + 12 * 46 {$endif}
    {$ifndef NoVirtual} + 46 {$ifdef Extended_Rtti} + 7 {$endif} {$ifdef Exceptions} + 2 {$endif} {$endif}
    {$ifdef Callbacks} + 15 + 23 {$ifdef Extended_Rtti} + 8 {$endif} {$ifdef Exceptions} + 2 {$endif} {$endif};

var
  Answer: TAnswer;
  Context: TRttiContext;
  What: string;
  Checks, Failures: LongInt;
  Pointed: LongInt;

procedure Check(Right: Boolean; const Which: string);
begin
  Inc(Checks);
  if Right then
    Exit;
  Inc(Failures);
  WriteLn(What, ': wrong ', Which);
end;

procedure Crashed(E: TObject);
begin
  Inc(Failures);
  Write(What, ': ', E.ClassName);
  if E is Exception then
    Write(' ', Exception(E).Message);
  WriteLn;
end;

{$ifdef Extended_Rtti}
function TProps.GetValue: T;
begin
  Result := FValue;
end;

procedure TProps.SetConst(const Value: T);
begin
  FValue := Value;
end;

procedure TProps.SetValue(Value: T);
begin
  FValue := Value;
end;

function TProps.GetIndexed(Index: LongInt): T;
begin
  FIndex := -Index;
  Result := FValue;
end;

procedure TProps.SetIndexedConst(Index: LongInt; const Value: T);
begin
  FIndex := Index;
  FValue := Value;
end;

procedure TProps.SetIndexed(Index: LongInt; Value: T);
begin
  FIndex := Index;
  FValue := Value;
end;

function TProps.GetKeyed(const Key: T; Index: LongInt): T;
begin
  FKey := Key;
  FIndex := -Index;
  Result := FValue;
end;

procedure TProps.SetKeyedConst(const Key: T; Index: LongInt; const Value: T);
begin
  FKey := Key;
  FIndex := Index;
  FValue := Value;
end;

procedure TProps.SetKeyed(const Key: T; Index: LongInt; Value: T);
begin
  FKey := Key;
  FIndex := Index;
  FValue := Value;
end;

function TProps.GetConstRef(constref Index: LongInt): T;
begin
  FIndex := -Index - 1000;
  Result := FValue;
end;

procedure TProps.SetConstRef(constref Index: LongInt; const Value: T);
begin
  FIndex := Index + 1000;
  FValue := Value;
end;

class function TProps.GetShared: T;
begin
  Result := FShared;
end;

class procedure TProps.SetShared(const Value: T);
begin
  FShared := Value;
end;

function TProps.GetVirtual(Index: LongInt): T;
begin
  FIndex := -Index;
  Result := FValue;
end;

procedure TProps.SetVirtual(Index: LongInt; const Value: T);
begin
  FIndex := Index;
  FValue := Value;
end;

procedure TProps.SetMixed(const Value: T);
begin
  FIndex := 1;
  FValue := Value;
end;

function TDerived.GetVirtual(Index: LongInt): T;
begin
  FIndex := -Index - 100;
  Result := FValue;
end;

procedure TDerived.SetVirtual(Index: LongInt; const Value: T);
begin
  FIndex := Index + 100;
  FValue := Value;
end;

procedure TDerived.SetMixed(const Value: T);
begin
  FIndex := 2;
  FValue := Value;
end;

class procedure TProps.Test(const Name: string; const Value, Other: T);
var
  Props: specialize TProps<T>;
  First, Second: TValue;
  Which: string;
  Read: T;

  function Same(const One, Another: T): Boolean;
  begin
    Result := CompareByte(One, Another, SizeOf(T)) = 0;
  end;

begin
  Props := specialize TDerived<T>.Create;
  TValue.Make(@Value, TypeInfo(T), First);
  TValue.Make(@Other, TypeInfo(T), Second);
  for Which in specialize TArray<string>.Create('Plain', 'PlainConst', 'Mixed', 'Indexed', 'IndexedConst') do
  try
    What := 'property ' + Which + ' of a ' + Name;
    FillChar(Props.FValue, SizeOf(T), 0);
    Props.FIndex := 0;
    with Context.GetType(Props.ClassInfo).GetProperty(Which) do
    begin
      SetValue(Props, First);
      Check(Same(Props.FValue, Value), 'value written');
      case Which of
        'Mixed': Check(Props.FIndex = 2, 'write method');
        'Indexed': Check(Props.FIndex = 7, 'index');
        'IndexedConst': Check(Props.FIndex = 8, 'index');
      end;
      Read := Other;
      GetValue(Props).ExtractRawData(@Read);
      Check(Same(Read, Value), 'value read');
    end;
  except
    on E: TObject do
      Crashed(E);
  end;
  for Which in specialize TArray<string>.Create('Keyed', 'KeyedConst') do
  try
    What := 'property ' + Which + ' of a ' + Name;
    FillChar(Props.FValue, SizeOf(T), 0);
    FillChar(Props.FKey, SizeOf(T), 0);
    with Context.GetType(Props.ClassInfo).GetIndexedProperty(Which) do
    begin
      SetValue(Props, [Second, 5], First);
      Check(Same(Props.FValue, Value), 'value written');
      Check(Same(Props.FKey, Other), 'key of the write method');
      Check(Props.FIndex = 5, 'second key of the write method');
      FillChar(Props.FKey, SizeOf(T), 0);
      Read := Other;
      GetValue(Props, [Second, 6]).ExtractRawData(@Read);
      Check(Same(Read, Value), 'value read');
      Check(Same(Props.FKey, Other) and (Props.FIndex = -6), 'keys of the read method');
    end;
  except
    on E: TObject do
      Crashed(E);
  end;
  for Which in specialize TArray<string>.Create('Virtuals', 'HalfRead', 'HalfWritten', 'ByAddress', 'ByEither') do
  try
    What := 'property ' + Which + ' of a ' + Name;
    { the base class: the methods are those of the instance's class }
    with Context.GetType(TypeInfo(specialize TProps<T>)).GetIndexedProperty(Which) do
    begin
      FillChar(Props.FValue, SizeOf(T), 0);
      SetValue(Props, [5], First);
      Check(Same(Props.FValue, Value), 'value written');
      case Which of
        'HalfRead', 'ByEither': Check(Props.FIndex = 5, 'write method');
        'ByAddress': Check(Props.FIndex = 1005, 'write method');
        else Check(Props.FIndex = 105, 'write method');
      end;
      Read := Other;
      GetValue(Props, [6]).ExtractRawData(@Read);
      Check(Same(Read, Value), 'value read');
      case Which of
        'HalfWritten': Check(Props.FIndex = -6, 'read method');
        'ByAddress', 'ByEither': Check(Props.FIndex = -1006, 'read method');
        else Check(Props.FIndex = -106, 'read method');
      end;
    end;
  except
    on E: TObject do
      Crashed(E);
  end;
  try
    What := 'class property of a ' + Name;
    FillChar(FShared, SizeOf(T), 0);
    with Context.GetType(TypeInfo(specialize TProps<T>)).GetProperty('Shared') do
    begin
      SetValue(nil, First);
      Check(Same(FShared, Value), 'value written');
      Read := Other;
      GetValue(nil).ExtractRawData(@Read);
      Check(Same(Read, Value), 'value read');
    end;
    What := 'write method of the property HalfRead of a ' + Name;
    with Context.GetType(TypeInfo(specialize TProps<T>)).GetIndexedProperty('HalfRead') do
      Check(WriteMethod.Name = 'SetIndexed', 'name');
  except
    on E: TObject do
      Crashed(E);
  end;
  Props.Free;
end;

procedure TestProperties;
const
  Bytes: array[0..23] of Byte = (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24);
  Reversed: array[0..23] of Byte = (24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3,
    2, 1);
var
  One, Two: TRecDouble;
  Long, Longer: TRecExtended;
  Texts, Others: TRecTexts;
begin
  specialize TProps<TRec1>.Test('record of 1 byte', TRec1((@Bytes[0])^), TRec1((@Bytes[12])^));
  specialize TProps<TRec2>.Test('record of 2 bytes', TRec2((@Bytes[0])^), TRec2((@Bytes[12])^));
  specialize TProps<TRec4>.Test('record of 4 bytes', TRec4((@Bytes[0])^), TRec4((@Bytes[12])^));
  specialize TProps<TRec8>.Test('record of 8 bytes', TRec8((@Bytes[0])^), TRec8((@Bytes[12])^));
  specialize TProps<TRec12>.Test('record of 12 bytes', TRec12((@Bytes[0])^), TRec12((@Bytes[12])^));
  One.A := 1.5;
  Two.A := 2.5;
  specialize TProps<TRecDouble>.Test('record of a Double', One, Two);
  specialize TProps<TRec24>.Test('record of 24 bytes', TRec24((@Bytes[0])^), TRec24(Reversed));
  Long := Default(TRecExtended);
  Longer := Default(TRecExtended);
  Long.A := 1.5;
  Longer.A := 2.5;
  specialize TProps<TRecExtended>.Test('record of an Extended', Long, Longer);
  Texts.A := 'text ' + IntToStr(1);
  Texts.B := 'text ' + IntToStr(2);
  Others.A := 'text ' + IntToStr(3);
  Others.B := 'text ' + IntToStr(4);
  specialize TProps<TRecTexts>.Test('record of 2 strings', Texts, Others);
  specialize TProps<TArr4>.Test('array of 4 bytes', TArr4((@Bytes[0])^), TArr4((@Bytes[12])^));
  specialize TProps<LongInt>.Test('LongInt', 3, 4);
  specialize TProps<Double>.Test('Double', 1.5, 2.5);
end;
{$endif}

function TMoney.GetAmount: Currency;
begin
  Result := FAmount;
end;

procedure TMoney.SetAmount(Value: Currency);
begin
  FAmount := Value;
end;

function TMoney.GetIndexed(Index: LongInt): Currency;
begin
  Result := 0;
  if Index = 3 then
    Result := FAmount;
end;

procedure TMoney.SetIndexed(Index: LongInt; const Value: Currency);
begin
  if Index = 3 then
    FAmount := Value;
end;

function Amount(Index: LongInt): Currency;
begin
  Result := PCurrency(@Amounts[Index])^;
end;

procedure TestMoney;
var
  I: LongInt;
  Money: TMoney;
  Which: string;
  Args: TValueArray;
begin
  Money := TMoney.Create;
  for I := 0 to High(Amounts) do
  try
    What := 'a Currency of ' + IntToStr(Amounts[I]) + '/10000';
    Args := nil;
{$ifdef Can_Invoke}
    SetLength(Args, 1);
    Args[0] := I;
    Check(Invoke(CodePointer(@Amount), Args, ccReg, TypeInfo(Currency), True, False).AsCurrency = Amount(I),
      'result of Invoke');
{$else}
    Inc(Checks);
{$endif}
    for Which in specialize TArray<string>.Create('Field', 'Method', 'Indexed') do
      with Context.GetType(TMoney).GetProperty(Which) do
      begin
        Money.FAmount := Amount(I);
        Check(GetValue(Money).AsCurrency = Amount(I), 'value read by ' + Which);
        Money.FAmount := 0;
        SetValue(Money, Amount(I));
        Check(Money.FAmount = Amount(I), 'value written by ' + Which);
      end;
    with Context.GetType(TMoney).GetProperty('Method') do
    begin
      SetValue(Money, 5);
      Check(Money.FAmount = 5, 'value written for an integer');
      SetValue(Money, Double(1.5));
      Check(Money.FAmount = 1.5, 'value written for a Double');
    end;
  except
    on E: TObject do
      Crashed(E);
  end;
  What := 'a Currency property that can be read or written only';
  try
    Context.GetType(TMoney).GetProperty('OnlyRead').SetValue(Money, Amount(0));
    Check(False, 'write access: no exception');
  except
    on E: TObject do
      Check(E is EPropertyError, 'exception of the write access');
  end;
  try
    Context.GetType(TMoney).GetProperty('OnlyWritten').GetValue(Money);
    Check(False, 'read access: no exception');
  except
    on E: TObject do
      Check(E is EPropertyError, 'exception of the read access');
  end;
  Money.Free;
end;

{ an untyped parameter is the address of the variable }
function AddressIn(const Value: TValue): Pointer;
begin
  Result := PPointer(Value.GetReferenceToRawData)^;
end;

{ stores values of other types than the parameters have }
procedure TAnswer.SetOther(const Args: TValueArray; First: LongInt);
var
  Empty: TObject;
  Long: ShortString;
  Name: TName;
  Text: UTF8String;
  Address: Pointer;
  Amount: Currency;
begin
  Empty := nil;
  Long := StringOfChar('x', 50);
  Name := 'name';
  { a literal would be converted to UTF-8 }
  SetLength(Text, 2);
  Text[1] := #$C3;
  Text[2] := #$A9;
  Address := @Pointed;
  Amount := PCurrency(@Amounts[0])^;
  Args[First] := LongInt(-7);
  Args[First + 1] := Single(1.5);
  Args[First + 2] := TValue.specialize From<UnicodeString>('wide');
  Args[First + 3] := Double(2.5);
  Args[First + 4] := string('narrow');
  Args[First + 5] := Double(3.25);
  Args[First + 6] := LongInt(200);
  { of an untyped parameter: a nil and a value }
  Args[First + 7] := TValue.specialize From<TObject>(Empty);
  PPointer(Args[First + 8].GetReferenceToRawData)^ := @Checks;
  Args[First + 9] := TValue.specialize From<ShortString>(Long);
  Args[First + 10] := TValue.specialize From<TName>(Name);
  Args[First + 11] := TValue.specialize From<UTF8String>(Text);
  Args[First + 12] := LongInt(2);
  Args[First + 13] := True;
  TValue.Make(@Address, TypeInfo(Pointer), Args[First + 14]);
  Args[First + 15] := TValue.specialize From<Int64>(-9);
  Args[First + 16] := Amount;
  Args[First + 17] := TValue.specialize From<LongBool>(True);
  Args[First + 18] := TValue.specialize From<WideChar>(#$20AC);
  Args[First + 19] := TValue.specialize From<AnsiChar>('x');
end;

procedure TestOther(Call: TOther; const Virtual: IVirtual);
var
  V: TOthers;
  I: LongInt;
  Euro: WideChar;
  Letter: AnsiChar;
begin
  V := Default(TOthers);
  V.C := 'text ' + IntToStr(1);
  V.E := UnicodeString(V.C);
  V.Raw := V.C;
  V.Nil_ := @V;
  V.Any := @V;
  FillChar(V.Behind, SizeOf(V.Behind), 9);
  if Assigned(Call) then
    Call(V.A, V.B, V.C, V.D, V.E, V.F, V.G, V.Nil_, V.Any, V.Name, V.Long, V.Raw, V.Color, V.Truth, V.Address, V.Own,
      V.Money, V.Small, V.Letter, V.Wide)
  else
    Virtual.Other(V.A, V.B, V.C, V.D, V.E, V.F, V.G, V.Nil_, V.Any, V.Name, V.Long, V.Raw, V.Color, V.Truth, V.Address,
      V.Own, V.Money, V.Small, V.Letter, V.Wide);
  Check(V.A = -7, 'Int64');
  Check(V.B = 1.5, 'Double');
  Check(V.C = 'wide', 'string');
  Check(V.D = 2.5, 'Single');
  Check(V.E = 'narrow', 'UnicodeString');
  Check(V.F = 3.25, 'Currency');
  Check(V.G = 200, 'Byte');
  Check(V.Nil_ = nil, 'nil in an untyped parameter');
  Check(V.Any = @Checks, 'value in an untyped parameter');
  Check(V.Name = 'xxxxxxxxxx', 'string[10]');
  for I := 0 to High(V.Behind) do
    if V.Behind[I] <> 9 then
      V.Behind[0] := 0;
  Check(V.Behind[0] = 9, 'bytes behind the string[10]');
  Check(V.Long = 'name', 'ShortString');
  Check((Length(V.Raw) = 2) and (V.Raw[1] = #$C3) and (V.Raw[2] = #$A9), 'RawByteString');
  Check(V.Color = Blue, 'enumeration');
  Check(V.Truth, 'LongBool');
  Check(V.Address = @Pointed, 'typed pointer');
  Check(V.Own = -9, 'distinct integer type');
  Check(V.Money = PCurrency(@Amounts[0])^, 'distinct Currency type');
  Check(Ord(V.Small) = 1, 'Boolean');
  { without a string manager for the system's characters it is a question mark }
  Euro := #$20AC;
  Letter := Euro;
  Check(V.Letter = Letter, 'AnsiChar');
  Check(V.Wide = 'x', 'WideChar');
end;

{$ifdef Extended_Rtti}
{ stores Variants }
procedure TAnswer.SetVariants(const Args: TValueArray; First: LongInt);

  function Give(const Value: Variant): TValue;
  begin
    Result := TValue.specialize From<Variant>(Value);
  end;

begin
  Args[First] := Give('variant');
  Args[First + 1] := Give(True);
  Args[First + 2] := Give('x');
  Args[First + 3] := Give(200);
  Args[First + 4] := Give(1.5);
  Args[First + 5] := Give(UnicodeString('text'));
  Args[First + 6] := Give(5);
end;

procedure TestVariants(Call: TVariants; const Virtual: IVirtual);
var
  Seven: TSeven;
  Truth: LongBool;
  Letter: WideChar;
  Number: Byte;
  Money: Currency;
  Text: string;
  Real: Double;
begin
  Seven := '';
  Truth := False;
  Letter := 'a';
  Number := 0;
  Money := 0;
  Text := 'text ' + IntToStr(1);
  Real := 0;
  if Assigned(Call) then
    Call(Seven, Truth, Letter, Number, Money, Text, Real)
  else
    Virtual.Variants(Seven, Truth, Letter, Number, Money, Text, Real);
  Check(Seven = 'variant', 'string[7] from a Variant');
  Check(LongInt(Truth) = -1, 'LongBool from a Variant');
  Check(Letter = 'x', 'WideChar from a Variant');
  Check(Number = 200, 'Byte from a Variant');
  Check(Money = 1.5, 'Currency from a Variant');
  Check(Text = 'text', 'string from a Variant');
  Check(Real = 5, 'Double from a Variant');
end;
{$endif}

procedure TAnswer.CheckAll(const Args: TValueArray; First: LongInt; out aResult: TValue);
var
  I: LongInt;
  Any: PLongInt;
begin
  Any := AddressIn(Args[First]);
  Check(Any^ = 1000, 'untyped parameter');
  Any^ := 2000;
  Check(Args[First + 1].GetArrayLength = 3, 'length of an array');
  for I := 0 to 2 do
    Check(Args[First + 1].GetArrayElement(I).AsInteger = 10 + I, 'element of an array');
  Check((Args[First + 2].GetArrayLength = 2) and (Args[First + 2].GetArrayElement(1).AsOrdinal = 21), 'array of Word');
  Args[First + 2].SetArrayElement(1, TValue.specialize From<Word>(99));
  Check((Args[First + 3].AsInteger = 31) and (Args[First + 4].AsInteger = 41), 'numbers after the arrays');
  Args[First + 4] := 42;
  Check((Args[First + 5].GetArrayLength = 2) and (Args[First + 5].GetArrayElement(0).AsString = 'text 1') and
    (Args[First + 5].GetArrayElement(1).AsString = 'text 2'), 'array of string');
  Check(Args[First + 6].GetArrayLength = 1, 'length of an out array');
  Args[First + 6].SetArrayElement(0, 61);
  aResult := 77;
end;

procedure TAnswer.GoAll(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
begin
  CheckAll(aArgs, 0, aResult);
end;

procedure TAnswer.GoMethod(aMethod: TRttiMethod; const aArgs: TValueArray; out aResult: TValue);
var
  Count: LongInt;
  Text: ShortString;
  Short: TValue;
begin
  case aMethod.Name of
    'All':
      CheckAll(aArgs, 1, aResult);
    'Doubles':
      begin
        Count := aArgs[1].GetArrayLength;
        Check((Count = 0) or ((Count = 2) and (aArgs[1].GetArrayElement(1).AsExtended = 1.5)), 'array of Double');
      end;
    'Other':
      SetOther(aArgs, 1);
    'Names':
      begin
        Check((aArgs[1].GetArrayLength = 2) and (aArgs[1].GetArrayElement(1).AsString = 'second'),
          'array of string[10]');
        Check((aArgs[2].GetArrayLength = 2) and (aArgs[2].GetArrayElement(1).AsString = 'text 2'),
          'array of ShortString');
        aArgs[1].SetArrayElement(0, aArgs[2].GetArrayElement(0));
        { 3.3.1 refuses it, 3.2.4 cuts it }
        Text := 'a text tha';
        Short := TValue.specialize From<ShortString>(Text);
        Text := 'a text that is too long';
        try
          aArgs[1].SetArrayElement(1, TValue.specialize From<ShortString>(Text));
        except
          aArgs[1].SetArrayElement(1, Short);
        end;
      end;
    'Wide':
      aResult := string('text');
    'TooSmall':
      aArgs[1] := Boolean(True);
{$ifdef Extended_Rtti}
    'Variants':
      SetVariants(aArgs, 1);
{$endif}
    else
      begin
        Check(PLongInt(AddressIn(aArgs[1]))^ = 5, 'const untyped parameter');
        PLongInt(AddressIn(aArgs[2]))^ := 6;
      end;
  end;
end;

procedure TestAll(Call: TAll; const Virtual: IVirtual);
var
  Any, Changed, Res: LongInt;
  Numbers: array[0..2] of LongInt = (10, 11, 12);
  Words: array[0..1] of Word = (20, 21);
  Texts: array[0..1] of string;
  Results: array[0..0] of LongInt;
begin
  Any := 1000;
  Changed := 41;
  Texts[0] := 'text ' + IntToStr(1);
  Texts[1] := 'text ' + IntToStr(2);
  Results[0] := 0;
  if Assigned(Call) then
    Res := Call(Any, Numbers, Words, 31, Changed, Texts, Results)
  else
    Res := Virtual.All(Any, Numbers, Words, 31, Changed, Texts, Results);
  Check(Res = 77, 'result');
  Check(Any = 2000, 'untyped parameter afterwards');
  Check(Changed = 42, 'var parameter afterwards');
  Check((Words[0] = 20) and (Words[1] = 99), 'var array afterwards');
  Check(Results[0] = 61, 'out array afterwards');
  Check((Numbers[0] = 10) and (Numbers[2] = 12) and (Texts[0] = 'text 1'), 'const arrays afterwards');
end;

{$ifdef Exceptions}
procedure TestTooSmall(Call: TTooSmall; const Virtual: IVirtual);
var
  C, Before: string;
begin
  What := What + ', a value that does not fit';
  C := 'text ' + IntToStr(1);
  Before := C;
  try
    if Assigned(Call) then
      Call(C)
    else
      Virtual.TooSmall(C);
    Check(False, 'result: no exception');
  except
    on EInvalidCast do
      Check(True, 'exception');
  end;
  Check((C = Before) and (Pointer(C) = Pointer(Before)), 'string afterwards');
end;
{$endif}

procedure TestVirtualInterface;
var
  Virtual: IVirtual;
  Any, Written: LongInt;
  Left: Int64;
  Names: array[0..2] of TName;
  Texts: array[0..1] of ShortString;
begin
  try
    What := 'a virtual interface';
    Virtual := TVirtualInterface.Create(TypeInfo(IVirtual), @Answer.GoMethod) as IVirtual;
    TestAll(nil, Virtual);
    Virtual.Doubles([0.5, 1.5]);
    Virtual.Doubles([]);
    Any := 5;
    Written := 1;
    Left := -7;
    Virtual.Untyped(Any, Written, Left);
    Check(Any = 5, 'const untyped parameter afterwards');
    Check(Written = 6, 'untyped parameter written to');
    Check(Left = -7, 'untyped parameter left alone');
    Names[0] := 'first';
    Names[1] := 'second';
    Texts[0] := 'text 1';
    Texts[1] := 'text 2';
    Names[2] := 'third';
    Virtual.Names(Slice(Names, 2), Texts);
    Check((Names[0] = 'text 1') and (Names[1] = 'a text tha') and (Names[2] = 'third'),
      'array of string[10] afterwards');
    What := 'values of other types, a virtual interface';
    TestOther(nil, Virtual);
    Check(Virtual.Wide = 'text', 'result of type UnicodeString');
{$ifdef Extended_Rtti}
    TestVariants(nil, Virtual);
{$endif}
{$ifdef Exceptions}
    TestTooSmall(nil, Virtual);
{$endif}
    Virtual := nil;
  except
    on E: TObject do
      Crashed(E);
  end;
end;

{$ifdef Callbacks}
procedure TAnswer.GoOther(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
begin
  case Length(aArgs) of
    0:
      case aInvokable.ReturnType.TypeKind of
        tkFloat: aResult := LongInt(3);
        tkUString: aResult := string('text');
        else aResult := True;
      end;
    1:
      aArgs[0] := Boolean(True);
{$ifdef Extended_Rtti}
    7:
      SetVariants(aArgs, 0);
{$endif}
    else
      SetOther(aArgs, 0);
  end;
end;

function InvokableType(Info: PTypeInfo): TRttiInvokableType;
begin
  Result := Context.GetType(Info) as TRttiInvokableType;
end;

procedure TestOtherTypes;
var
  Made: TMethodImplementation;
begin
  try
    What := 'values of other types, a function made at run time';
    Made := InvokableType(TypeInfo(TOther)).CreateImplementation(@Answer.GoOther);
    TestOther(TOther(Made.CodeAddress), nil);
    Made.Free;
    Made := InvokableType(TypeInfo(TDoubleResult)).CreateImplementation(@Answer.GoOther);
    Check(TDoubleResult(Made.CodeAddress)() = 3, 'result of type Double');
    Made.Free;
    Made := InvokableType(TypeInfo(TWideResult)).CreateImplementation(@Answer.GoOther);
    Check(TWideResult(Made.CodeAddress)() = 'text', 'result of type UnicodeString');
    Made.Free;
{$ifdef Extended_Rtti}
    Made := InvokableType(TypeInfo(TVariantResult)).CreateImplementation(@Answer.GoOther);
    Check(TVariantResult(Made.CodeAddress)() = True, 'result of type Variant');
    Made.Free;
    Made := InvokableType(TypeInfo(TVariants)).CreateImplementation(@Answer.GoOther);
    TestVariants(TVariants(Made.CodeAddress), nil);
    Made.Free;
{$endif}
{$ifdef Exceptions}
    Made := InvokableType(TypeInfo(TTooSmall)).CreateImplementation(@Answer.GoOther);
    TestTooSmall(TTooSmall(Made.CodeAddress), nil);
    Made.Free;
{$endif}
  except
    on X: TObject do
      Crashed(X);
  end;
end;

procedure TestImplementation;
var
  Made: TMethodImplementation;
begin
  try
    What := 'a function made at run time';
    Made := InvokableType(TypeInfo(TAll)).CreateImplementation(@Answer.GoAll);
    TestAll(TAll(Made.CodeAddress), nil);
    Made.Free;
  except
    on E: TObject do
      Crashed(E);
  end;
end;
{$endif}

begin
  Answer := TAnswer.Create;
  Context := TRttiContext.Create;
{$ifdef Extended_Rtti}
  Context.UsePublishedOnly := False;
  TestProperties;
{$endif}
  TestMoney;
{$ifndef NoVirtual}
  TestVirtualInterface;
{$endif}
{$ifdef Callbacks}
  TestImplementation;
  TestOtherTypes;
{$endif}
  Context.Free;
  Answer.Free;
  { an exception skips some checks }
  if (Failures <> 0) or (Checks <> ExpectedChecks) then
  begin
    WriteLn('rttiprop: ', Failures, ' wrong, ', Checks, ' checks instead of ', ExpectedChecks);
    Halt(1);
  end;
  WriteLn({$ifdef FFI_MANAGER}'ffiprop ok'{$else}'rttiprop ok'{$endif});
end.
