{ smoke-rtticall.pas: the smoke row <target>:rtticall (SMOKE_RTTICALL in toolchain.conf). The Rtti unit calls
  compiled routines (Invoke) and makes routines that compiled code calls (CreateImplementation, CreateCallbackProc),
  and decided on its own which parameters are passed by address and which results are returned in memory. For
  records, static arrays, objects, sets, variants, characters and 64-bit Booleans it differed from the compiler:
  values were wrong or the program crashed (issue #156). Passes two values of each type, one of them const, and
  returns one, through Invoke and CreateImplementation, with functions and methods. Also checks that callbacks and
  calls keep the reference counts of strings right, and 3.3.1's indexed properties. Prints "rtticall ok". }
{$mode objfpc}{$h+}{$macro on}{$modeswitch nestedprocvars}
{$ifdef C_CONVENTION}
  {$define Convention := cdecl}
{$else}
  {$define Convention := register}
{$endif}
program rtticall;

{$ifndef CPUWASM32}
  {$define Callbacks} { wasm32 cannot make a routine at run time, but has the thunks of TVirtualInterface }
{$endif}
{$if defined(CPUMIPS) or defined(CPUPOWERPC) or defined(CPUPOWERPC64) or defined(CPUSPARC64)}
  {$define NoVirtual} { the Rtti unit has no TVirtualInterface there }
{$endif}
{$if defined(CPUM68K) and defined(C_CONVENTION)}
  {$define NoVirtual} { ffi.manager has no calls with the convention register there, which these methods have }
  {$define NoIndexed}
{$endif}

uses
  SysUtils, {$if FPC_FULLVERSION >= 30301}Variants,{$endif} TypInfo, Rtti {$ifdef FFI_MANAGER}, ffi.manager{$endif};

type
  TRec1 = record A: Byte; end;
  TRec2 = record A: Word; end;
  TRec3 = record A, B, C: Byte; end;
  TRec4 = record A: LongInt; end;
  TRec8 = record A, B: LongInt; end;
  TRec12 = record A, B, C: LongInt; end;
  TArr1 = array[0..0] of Byte;
  TArr2 = array[0..1] of Byte;
  TArr3 = array[0..2] of Byte;
  TArr4 = array[0..3] of Byte;
  TArr8 = array[0..7] of Byte;
  TArr12 = array[0..11] of Byte;
  TSet4 = set of 0..31;
  TSet32 = set of Byte;
{$push}{$packset 1}
  TSet1 = set of 0..7;
  TSet3 = set of 0..23;
  TSet8 = set of 0..63;
{$pop}
  TObj4 = object A: LongInt; end;
  TObj12 = object A, B, C: LongInt; end;
  TObjText = object A: string; end;
  TRecText = record A: string; end;
  TArrText = array[0..0] of string;
  TRecBytes = record A: TBytes; end;
  TRecArrBytes = record A: array[0..0] of TBytes; end;
  TRecSingle = record A: Single; end;
  TRecDouble = record A: Double; end;
  TRecNested = record A: array[0..0] of TRecDouble; end;
  TRecArrTwo = record A: array[0..0] of TRec8; end; { two values, so that wasm32 passes it by address }
  TRecTwo = record A, B: Single; end;
  TRecThree = record A, B, C: Single; end;
  TRecFourDoubles = record A, B, C, D: Double; end;
  TRecMixed = record A: Double; B: LongInt; end;
  TRecCase = record case Boolean of False: (A: Double); True: (B: Int64); end;
  TRecExtended = record A: Extended; end;
  TRecShort = record A: string[7]; end;
  TRecSet = record A: TSet8; end;
  TRecLoose = packed record A: Byte; B: LongInt; end;
  TRecLoose16 = packed record A: Byte; B: Int64; C: array[0..6] of Byte; end;
  TRecTail = packed record A: Byte; B: Double; end;
  TRecAround = record A: TRecTail; B: Int64; end;
  TArrDouble = array[0..1] of Double;
  TRecDates = record A: TDateTime; B: Double; end; { AArch64 treats it like a record of two Doubles }
  TRecDatesThree = record A: TDateTime; B, C: Double; end;
  TRecVector = record case Byte of 0: (X, Y: Single); 1: (V: array[0..1] of Single); end; { the same }
  TRecColor = record case Byte of 0: (R, G, B: Double); 1: (V: array[0..2] of Double); end;
  TQuad = array[0..3] of Single;
  TRecQuads = record { 68 numbers in 16 bytes }
    case Byte of
      0: (A: TQuad); 1: (B: TQuad); 2: (C: TQuad); 3: (D: TQuad); 4: (E: TQuad); 5: (F: TQuad); 6: (G: TQuad);
      7: (H: TQuad); 8: (I: TQuad); 9: (J: TQuad); 10: (K: TQuad); 11: (L: TQuad); 12: (M: TQuad); 13: (N: TQuad);
      14: (O: TQuad); 15: (P: TQuad); 16: (Q: TQuad);
  end;
{$if (FPC_FULLVERSION >= 30301) and defined(cpu64)} { ARM and MIPS put it at a multiple of 8, which RTTI does not tell }
  TRecPadded = record A: Single; end align 8;
  TRecPaddedCase = record case Byte of 0: (A: TRecPadded); 1: (B, C: Single); end; { AArch64: not like two Singles }
{$endif}
  TRecExtendedCase = record case Boolean of False: (A: Extended); True: (B: array[0..9] of Byte); end;
  TRecExtendedLoose = packed record A: Extended; B: LongInt; end;
  TShort = string[3];
  TRecNestedVar = record A: procedure is nested; end;
  TRecNone = record end;
  TEvent = procedure(Sender: TObject) of object;
  TBig = record A, B, C: Int64; end;
  TBigCall = function(X, Y: PtrInt): TBig; Convention;
  TBigMethod = function(X, Y: PtrInt): TBig of object; Convention;

  { an empty record between two parameters that i386 passes on the stack }
  TBetween = function(A: Double; Nothing: TRecNone; B: Double): Double; Convention;

  TReplace = function(var V: string): string; Convention;
{$push}{$m+}
  IReplace = interface
    ['{5D3C1B46-6E0C-4B7E-9A39-0B6C1C9B7A11}']
    function Replace(var V: string): string;
  end;
{$pop}

  TAnswer = class
    procedure Go(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
    procedure GoLast(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
    procedure GoBetween(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
    procedure GoReplace(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
    procedure GoMethod(aMethod: TRttiMethod; const aArgs: TValueArray; out aResult: TValue);
  end;

{$if FPC_FULLVERSION >= 30301} { 3.2.4 knows no indexed properties }
  {$rtti explicit properties([vcPublic])}
  TItems = class
  private
    FIndex: LongInt;
    FText: string;
    FValue: Variant;
    function GetText(Index: LongInt): string;
    procedure SetText(Index: LongInt; const Item: string);
    function GetValue(Index: LongInt): Variant;
    procedure SetValue(Index: LongInt; const Item: Variant);
  public
    property Texts[Index: LongInt]: string read GetText write SetText;
    property Values[Index: LongInt]: Variant read GetValue write SetValue;
  end;
{$endif}

  generic TSweep<T> = class
  type
    TCall = function(X: PtrInt; V: T; const W: T; Y: PtrInt): T; Convention;
    TPlain = function(X: PtrInt; V, W: T; Y: PtrInt): T; Convention;
    TMethodCall = function(X: PtrInt; V: T; const W: T; Y: PtrInt): T of object; Convention;
    TLast = function(X, Y: PtrInt; A, B, C, D, E, F, G: Double; H, I, J, K, L: PtrInt; Z: Byte; V: T; const W: T;
      M: Byte; Other: T): T; Convention;
    class function Call(X: PtrInt; V: T; const W: T; Y: PtrInt): T; Convention; static;
    class function Plain(X: PtrInt; V, W: T; Y: PtrInt): T; Convention; static;
    function Method(X: PtrInt; V: T; const W: T; Y: PtrInt): T; Convention;
    class function Last(X, Y: PtrInt; A, B, C, D, E, F, G: Double; H, I, J, K, L: PtrInt; Z: Byte; V: T; const W: T;
      M: Byte; Other: T): T; Convention; static;
    class procedure Test(const Name: string; const V, W: T); static;
  end;

const
  CallConv = {$ifdef C_CONVENTION}ccCdecl{$else}ccReg{$endif};
  ChecksPerType = 9 + 5 {$ifdef Callbacks} + 8 + 10 {$endif};
{$if defined(FFI_MANAGER) and defined(CPUX86_64) and not defined(WIN64)}
  {$define Refuses}
{$endif}
  { of the small result, the empty record between others, the references of the strings, and the replaced strings }
  OtherChecks = 2 + 2 + 2 {$ifndef NoVirtual} + 3 {$endif} {$ifdef Callbacks} + 4 + 2 + 3 {$endif}
    {$if (FPC_FULLVERSION >= 30301) and not defined(NoIndexed)} + 4 {$endif}
    {$ifdef Refuses} + 1 {$endif};

var
  Answer: TAnswer;
  Context: TRttiContext;
  What: string;
  Want: array[0..1] of Pointer;
  First, Types, Checks, Failures: LongInt;

procedure Check(Right: Boolean; const Which: string);
begin
  Inc(Checks);
  if Right then
    Exit;
  Inc(Failures);
  WriteLn(What, ': wrong ', Which);
end;

{ whether two values of a type are the same, of a short string only the part in use }
function Same(const One, Other; Info: PTypeInfo; Size: SizeInt): Boolean;
begin
  if Info^.Kind = tkSString then
    Size := Byte(One) + 1;
  { the bytes behind the numbers are not passed in every register }
  if Info = TypeInfo(TRecMixed) then
    Size := 12;
{$ifdef FPC_HAS_TYPE_EXTENDED}
  { the bytes behind its 10 are lost in a register of the x87 }
  if Info = TypeInfo(TRecExtended) then
    Size := 10;
{$endif}
  Result := CompareByte(One, Other, Size) = 0;
end;

procedure Crashed(E: TObject);
begin
  Inc(Failures);
  WriteLn(What, ': ', E.ClassName);
end;

{ a callback with four arguments, after Self in a method: checks them and returns the third }
procedure TAnswer.Go(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
var
  I: LongInt;
begin
  Check((aArgs[First].AsOrdinal = 11) and (aArgs[First + 3].AsOrdinal = 22), 'numbers');
  for I := 0 to 1 do
    Check(Same(Want[I]^, aArgs[First + 1 + I].GetReferenceToRawData^, aArgs[First + 1 + I].TypeInfo,
      aArgs[First + 1 + I].DataSize), 'argument');
  TValue.Make(aArgs[First + 2].GetReferenceToRawData, aArgs[First + 2].TypeInfo, aResult);
end;

{ the callback for the function with more arguments than there are registers }
procedure TAnswer.GoLast(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
var
  I: LongInt;
begin
  for I := 0 to 6 do
    Check(aArgs[2 + I].AsExtended = I + 0.5, 'numbers');
  Check((aArgs[13].AsOrdinal = 55) and (aArgs[14].AsOrdinal = 7) and (aArgs[17].AsOrdinal = 8), 'numbers');
  Check(Same(Want[0]^, aArgs[15].GetReferenceToRawData^, aArgs[15].TypeInfo, aArgs[15].DataSize) and
    Same(Want[1]^, aArgs[16].GetReferenceToRawData^, aArgs[16].TypeInfo, aArgs[16].DataSize) and
    Same(Want[0]^, aArgs[18].GetReferenceToRawData^, aArgs[18].TypeInfo, aArgs[18].DataSize), 'argument');
  TValue.Make(aArgs[16].GetReferenceToRawData, aArgs[16].TypeInfo, aResult);
end;

function InvokePlain(Code: CodePointer; const Values: array of TValue; Returned: PTypeInfo): TValue;
var
  List: TValueArray;
  I: LongInt;
begin
  List := nil;
  SetLength(List, Length(Values));
  for I := 0 to High(Values) do
    List[I] := Values[I];
  Result := Rtti.Invoke(Code, List, CallConv, Returned, True, False);
end;

class function TSweep.Call(X: PtrInt; V: T; const W: T; Y: PtrInt): T; Convention;
begin
  Check((X = 11) and (Y = 22), 'numbers');
  Check(Same(V, Want[0]^, TypeInfo(T), SizeOf(T)) and Same(W, Want[1]^, TypeInfo(T), SizeOf(T)), 'argument');
  Result := W;
end;

class function TSweep.Plain(X: PtrInt; V, W: T; Y: PtrInt): T; Convention;
begin
  Result := Call(X, V, W, Y);
end;

function TSweep.Method(X: PtrInt; V: T; const W: T; Y: PtrInt): T; Convention;
begin
  Result := Call(X, V, W, Y);
end;

class function TSweep.Last(X, Y: PtrInt; A, B, C, D, E, F, G: Double; H, I, J, K, L: PtrInt; Z: Byte; V: T; const W: T;
  M: Byte; Other: T): T; Convention;
begin
  Check((A = 0.5) and (B = 1.5) and (C = 2.5) and (D = 3.5) and (E = 4.5) and (F = 5.5) and (G = 6.5) and (L = 55) and
    (Z = 7) and (M = 8), 'numbers');
  Check(Same(Other, Want[0]^, TypeInfo(T), SizeOf(T)), 'argument');
  Result := Call(X, V, W, Y);
end;

class procedure TSweep.Test(const Name: string; const V, W: T);
var
  Made: TMethodImplementation;
  Code: TMethod;
  Owner: specialize TSweep<T>;
  AsCall: TCall;
  AsPlain: TPlain;
  AsMethod: TMethodCall;
  AsLast: TLast;
  Got: T;
  Target, Returned, X, Y, A, B: TValue;
  Long: TValueArray;
  I: LongInt;
begin
  Inc(Types);
  Want[0] := @V;
  Want[1] := @W;
{$ifdef Callbacks}
  First := 0;
  What := Name + ', a function made at run time';
  try
    Made := (Context.GetType(TypeInfo(TCall)) as TRttiInvokableType).CreateImplementation(@Answer.Go);
    Got := TCall(Made.CodeAddress)(11, V, W, 22);
    Check(Same(W, Got, TypeInfo(T), SizeOf(T)), 'result');
    Made.Free;
  except
    on E: TObject do
      Crashed(E);
  end;
  First := 1;
  What := Name + ', a method made at run time';
  try
    Made := (Context.GetType(TypeInfo(TMethodCall)) as TRttiInvokableType).CreateImplementation(@Answer.Go);
    Code.Code := Made.CodeAddress;
    Code.Data := Answer;
    Got := TMethodCall(Code)(11, V, W, 22);
    Check(Same(W, Got, TypeInfo(T), SizeOf(T)), 'result');
    Made.Free;
  except
    on E: TObject do
      Crashed(E);
  end;
{$endif}
{$ifdef Callbacks}
  What := Name + ', a function with many parameters made at run time';
  try
    Made := (Context.GetType(TypeInfo(TLast)) as TRttiInvokableType).CreateImplementation(@Answer.GoLast);
    Got := TLast(Made.CodeAddress)(11, 22, 0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 51, 52, 53, 54, 55, 7, V, W, 8, V);
    Check(Same(W, Got, TypeInfo(T), SizeOf(T)), 'result');
    Made.Free;
  except
    on E: TObject do
      Crashed(E);
  end;
{$endif}
  X := TValue.specialize From<PtrInt>(11);
  Y := TValue.specialize From<PtrInt>(22);
  TValue.Make(@V, TypeInfo(T), A);
  TValue.Make(@W, TypeInfo(T), B);
  Owner := specialize TSweep<T>.Create;
  What := Name + ', Invoke of a function';
  try
    AsCall := @Call;
    TValue.Make(@AsCall, TypeInfo(TCall), Target);
    Returned := (Context.GetType(TypeInfo(TCall)) as TRttiInvokableType).Invoke(Target, [X, A, B, Y]);
    Check(Same(W, Returned.GetReferenceToRawData^, TypeInfo(T), SizeOf(T)), 'result');
  except
    on E: TObject do
      Crashed(E);
  end;
  What := Name + ', Invoke of a method';
  try
    AsMethod := @Owner.Method;
    TValue.Make(@AsMethod, TypeInfo(TMethodCall), Target);
    Returned := (Context.GetType(TypeInfo(TMethodCall)) as TRttiInvokableType).Invoke(Target, [X, A, B, Y]);
    Check(Same(W, Returned.GetReferenceToRawData^, TypeInfo(T), SizeOf(T)), 'result');
  except
    on E: TObject do
      Crashed(E);
  end;
  What := Name + ', Invoke of an address';
  try
    AsPlain := @Plain;
    Returned := InvokePlain(CodePointer(AsPlain), [X, A, B, Y], TypeInfo(T));
    Check(Same(W, Returned.GetReferenceToRawData^, TypeInfo(T), SizeOf(T)), 'result');
  except
    on E: TObject do
      Crashed(E);
  end;
  What := Name + ', Invoke of a function with many parameters';
  try
    AsLast := @Last;
    TValue.Make(@AsLast, TypeInfo(TLast), Target);
    Long := nil;
    SetLength(Long, 19);
    Long[0] := X;
    Long[1] := Y;
    for I := 0 to 6 do
      Long[2 + I] := TValue.specialize From<Double>(I + 0.5);
    for I := 0 to 4 do
      Long[9 + I] := TValue.specialize From<PtrInt>(51 + I);
    Long[14] := TValue.specialize From<Byte>(7);
    Long[15] := A;
    Long[16] := B;
    Long[17] := TValue.specialize From<Byte>(8);
    Long[18] := A;
    Returned := (Context.GetType(TypeInfo(TLast)) as TRttiInvokableType).Invoke(Target, Long);
    Check(Same(W, Returned.GetReferenceToRawData^, TypeInfo(T), SizeOf(T)), 'result');
  except
    on E: TObject do
      Crashed(E);
  end;
  Owner.Free;
end;

{$ifdef Callbacks}
{ the functions beneath: the result is given as a type, not as a parameter }
procedure AnswerBig(const Args: specialize TArray<Pointer>; Return: Pointer; Ignored: Pointer);
begin
  Check((Length(Args) = First + 2) and (PPtrInt(Args[First])^ = 11) and (PPtrInt(Args[First + 1])^ = 22), 'numbers');
  TBig(Return^).C := 77;
end;

procedure TestCreateCallbackProc;
var
  Parameters: array[0..2] of TFunctionCallParameterInfo;
  Made: TFunctionCallCallback;
  Code: TMethod;
  Got: TBig;
  I: LongInt;
begin
  for I := 0 to 2 do
  begin
    Parameters[I] := Default(TFunctionCallParameterInfo);
    Parameters[I].ParamType := TypeInfo(PtrInt);
  end;
  First := 0;
  What := 'CreateCallbackProc, a function';
  try
    Made := CreateCallbackProc(@AnswerBig, CallConv, [Parameters[0], Parameters[1]], TypeInfo(TBig), [fcfStatic], nil);
    Got.C := 0;
    Got := TBigCall(Made.CodeAddress)(11, 22);
    Check(Got.C = 77, 'result');
    Made.Free;
  except
    on E: TObject do
      Crashed(E);
  end;
  First := 1;
  What := 'CreateCallbackProc, a method';
  try
    Made := CreateCallbackProc(@AnswerBig, CallConv, Parameters, TypeInfo(TBig), [], nil);
    Code.Code := Made.CodeAddress;
    Code.Data := Answer;
    Got.C := 0;
    Got := TBigMethod(Code)(11, 22);
    Check(Got.C = 77, 'result');
    Made.Free;
  except
    on E: TObject do
      Crashed(E);
  end;
end;
{$endif}

function OneByte: TRec1; Convention;
begin
  Result.A := 1;
end;

{ a result smaller than a register leaves the bytes behind it alone }
procedure TestSmallResult;
var
  Manager: TFunctionCallManager;
  Room: array[0..7] of Byte;
  I: LongInt;
begin
  What := 'a call through the manager';
  FillChar(Room, SizeOf(Room), 9);
  GetFunctionCallManager(CallConv, Manager);
  Manager.Invoke(@OneByte, nil, CallConv, TypeInfo(TRec1), @Room, [fcfStatic]);
  Check(Room[0] = 1, 'result');
  for I := 1 to High(Room) do
    if Room[I] <> 9 then
      Room[0] := 9;
  Check(Room[0] = 1, 'byte behind the result');
end;

{$ifdef Refuses}
type
  TRecBits = record A: LongInt; B: bitpacked array[0..31] of Boolean; end;

function Bits(V: TRecBits): LongInt;
begin
  Result := V.A;
end;

{ the type information does not say which registers a bit-packed array needs }
procedure TestRefused;
var
  Value: TRecBits;
  Item: TValue;
  Refused: Boolean;
begin
  What := 'a record of a bit-packed array';
  TValue.Make(@Value, TypeInfo(TRecBits), Item);
  Refused := False;
  try
    InvokePlain(@Bits, [Item], TypeInfo(LongInt));
  except
    on EInvocationError do
      Refused := True;
  end;
  Check(Refused, 'call');
end;
{$endif}

function Between(A: Double; Nothing: TRecNone; B: Double): Double; Convention;
begin
  Check((A = 1.5) and (B = 2.5), 'numbers');
  Result := A - B;
end;

procedure TAnswer.GoBetween(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
begin
  Check((aArgs[0].AsExtended = 1.5) and (aArgs[2].AsExtended = 2.5), 'numbers');
  aResult := TValue.specialize From<Double>(-1);
end;

procedure TestBetween;
var
  Made: TMethodImplementation;
  Called: TRttiInvokableType;
  AsBetween: TBetween;
  Nothing: TRecNone;
  Target, A, B, N: TValue;
begin
  Called := Context.GetType(TypeInfo(TBetween)) as TRttiInvokableType;
  TValue.Make(@Nothing, TypeInfo(TRecNone), N);
  A := TValue.specialize From<Double>(1.5);
  B := TValue.specialize From<Double>(2.5);
  try
{$ifdef Callbacks}
    What := 'an empty record between others, a function made at run time';
    Made := Called.CreateImplementation(@Answer.GoBetween);
    Check(TBetween(Made.CodeAddress)(1.5, Nothing, 2.5) = -1, 'result');
    Made.Free;
{$endif}
    What := 'an empty record between others, Invoke of a function';
    AsBetween := @Between;
    TValue.Make(@AsBetween, TypeInfo(TBetween), Target);
    Check(Called.Invoke(Target, [A, N, B]).AsExtended = -1, 'result');
  except
    on E: TObject do
      Crashed(E);
  end;
end;

procedure TAnswer.GoReplace(aInvokable: TRttiInvokableType; const aArgs: TValueArray; out aResult: TValue);
begin
  aResult := TValue.specialize From<string>(aArgs[0].AsString + ' result');
end;

procedure TAnswer.GoMethod(aMethod: TRttiMethod; const aArgs: TValueArray; out aResult: TValue);
begin
  aResult := TValue.specialize From<string>(aArgs[1].AsString + ' result');
end;

{ the variables that a callback writes to lose the strings they had }
procedure TestReplaced;
var
  Made: TMethodImplementation;
{$ifndef NoVirtual}
  Virtual: IReplace;
{$endif}
  Old, OldResult, V, R: string;
  Count, CountResult: SizeInt;
begin
  Old := 'argument ' + IntToStr(1);
  OldResult := 'result ' + IntToStr(1);
  Count := StringRefCount(Old);
  CountResult := StringRefCount(OldResult);
  try
{$ifdef Callbacks}
    What := 'a replaced string, a function made at run time';
    Made := (Context.GetType(TypeInfo(TReplace)) as TRttiInvokableType).CreateImplementation(@Answer.GoReplace);
    V := Old;
    R := OldResult;
    R := TReplace(Made.CodeAddress)(V);
    Check(R = Old + ' result', 'result');
    V := '';
    Check(StringRefCount(OldResult) = CountResult, 'number of references of the old result');
    Check(StringRefCount(Old) = Count, 'number of references of the argument');
    Made.Free;
{$endif}
{$ifndef NoVirtual}
    What := 'a replaced string, a virtual interface';
    Virtual := TVirtualInterface.Create(TypeInfo(IReplace), @Answer.GoMethod) as IReplace;
    V := Old;
    R := OldResult;
    R := Virtual.Replace(V);
    Check(R = Old + ' result', 'result');
    V := '';
    Check(StringRefCount(OldResult) = CountResult, 'number of references of the old result');
    Check(StringRefCount(Old) = Count, 'number of references of the argument');
    Virtual := nil;
{$endif}
  except
    on E: TObject do
      Crashed(E);
  end;
end;

{$if FPC_FULLVERSION >= 30301}
function TItems.GetText(Index: LongInt): string;
begin
  FIndex := Index;
  Result := FText;
end;

procedure TItems.SetText(Index: LongInt; const Item: string);
begin
  FIndex := Index;
  FText := Item;
end;

function TItems.GetValue(Index: LongInt): Variant;
begin
  FIndex := Index;
  Result := FValue;
end;

procedure TItems.SetValue(Index: LongInt; const Item: Variant);
begin
  FIndex := Index;
  FValue := Item;
end;

{ an indexed property's write method is a procedure: the type of the property is no result }
procedure TestIndexedProperties;
var
  Items: TItems;
  Item: TValue;
  Number: Variant;
begin
  Items := TItems.Create;
  try
    What := 'an indexed property of a string';
    with Context.GetType(TItems).GetIndexedProperty('Texts') do
    begin
      SetValue(Items, [31], 'text');
      Check((Items.FIndex = 31) and (Items.FText = 'text'), 'arguments of its write method');
      Check((GetValue(Items, [32]).AsString = 'text') and (Items.FIndex = 32), 'value or argument of its read method');
    end;
    What := 'an indexed property of a Variant';
    Number := 5;
    TValue.Make(@Number, TypeInfo(Variant), Item);
    with Context.GetType(TItems).GetIndexedProperty('Values') do
    begin
      SetValue(Items, [33], Item);
      Check((Items.FIndex = 33) and (Items.FValue = 5), 'arguments of its write method');
      Item := GetValue(Items, [34]);
      Check((PVariant(Item.GetReferenceToRawData)^ = 5) and (Items.FIndex = 34), 'value or argument of its read method');
    end;
  except
    on E: TObject do
      Crashed(E);
  end;
  Items.Free;
end;
{$endif}

var
  Bytes: array[0..127] of Byte;
  Doubles: array[0..5] of Double;
  Mixed, OtherMixed: TRecMixed;
  Extend, OtherExtend: TRecExtended;
  Loose, OtherLoose: TRecExtendedLoose;
  Text, OtherText: string;
  Wide, OtherWide: UnicodeString;
  Short, OtherShort: ShortString;
  Event, OtherEvent: TMethod;
  Bunch, OtherBunch: TBytes;
{$if FPC_FULLVERSION >= 30301}
  Value, OtherValue: Variant;
{$endif}
  I: LongInt;
  References: SizeInt;

begin
  Answer := TAnswer.Create;
  Context := TRttiContext.Create;
  for I := 0 to High(Bytes) do
    Bytes[I] := I + 1;
  specialize TSweep<TRec1>.Test('record of 1 byte', TRec1((@Bytes[0])^), TRec1((@Bytes[64])^));
  specialize TSweep<TRec2>.Test('record of 2 bytes', TRec2((@Bytes[0])^), TRec2((@Bytes[64])^));
  specialize TSweep<TRec3>.Test('record of 3 bytes', TRec3((@Bytes[0])^), TRec3((@Bytes[64])^));
  specialize TSweep<TRec4>.Test('record of 4 bytes', TRec4((@Bytes[0])^), TRec4((@Bytes[64])^));
  specialize TSweep<TRec8>.Test('record of 8 bytes', TRec8((@Bytes[0])^), TRec8((@Bytes[64])^));
  specialize TSweep<TRec12>.Test('record of 12 bytes', TRec12((@Bytes[0])^), TRec12((@Bytes[64])^));
  specialize TSweep<TRecArrTwo>.Test('record of an array of a record of 8 bytes', TRecArrTwo((@Bytes[0])^),
    TRecArrTwo((@Bytes[64])^));
  specialize TSweep<TArr1>.Test('array of 1 byte', TArr1((@Bytes[0])^), TArr1((@Bytes[64])^));
  specialize TSweep<TArr2>.Test('array of 2 bytes', TArr2((@Bytes[0])^), TArr2((@Bytes[64])^));
  specialize TSweep<TArr3>.Test('array of 3 bytes', TArr3((@Bytes[0])^), TArr3((@Bytes[64])^));
  specialize TSweep<TArr4>.Test('array of 4 bytes', TArr4((@Bytes[0])^), TArr4((@Bytes[64])^));
  specialize TSweep<TArr8>.Test('array of 8 bytes', TArr8((@Bytes[0])^), TArr8((@Bytes[64])^));
  specialize TSweep<TArr12>.Test('array of 12 bytes', TArr12((@Bytes[0])^), TArr12((@Bytes[64])^));
  specialize TSweep<TSet1>.Test('set of 1 byte', [1, 3], [2, 5]);
  specialize TSweep<TSet3>.Test('set of 3 bytes', [1, 20], [3, 10]);
  specialize TSweep<TSet4>.Test('set of 4 bytes', [1, 30], [2, 29]);
  specialize TSweep<TSet8>.Test('set of 8 bytes', [1, 60], [3, 50]);
  specialize TSweep<TSet32>.Test('set of 32 bytes', [1, 200], [3, 250]);
  specialize TSweep<TObj4>.Test('object of 4 bytes', TObj4((@Bytes[0])^), TObj4((@Bytes[64])^));
  specialize TSweep<TObj12>.Test('object of 12 bytes', TObj12((@Bytes[0])^), TObj12((@Bytes[64])^));
  specialize TSweep<Byte>.Test('Byte', 3, 200);
  specialize TSweep<Int64>.Test('Int64', 3, -5);
  specialize TSweep<Single>.Test('Single', 1.5, 2.5);
  specialize TSweep<Double>.Test('Double', 1.5, 2.5);
  specialize TSweep<Extended>.Test('Extended', 1.5, 2.5);
  specialize TSweep<Currency>.Test('Currency', 1.5, 2.5);
  Doubles[0] := 1.5;
  Doubles[1] := 2.5;
  for I := 2 to High(Doubles) do
    Doubles[I] := I + 0.25;
  FillChar(Mixed, SizeOf(Mixed), 0);
  Mixed.A := 1.5;
  Mixed.B := 3;
  OtherMixed := Mixed;
  OtherMixed.B := 5;
  FillChar(Extend, SizeOf(Extend), 0);
  Extend.A := 1.5;
  OtherExtend := Extend;
  OtherExtend.A := 2.5;
  Loose.A := 1.5;
  Loose.B := 3;
  OtherLoose.A := 2.5;
  OtherLoose.B := 5;
  specialize TSweep<TRecDouble>.Test('record of a Double', TRecDouble((@Doubles[0])^), TRecDouble((@Doubles[1])^));
  specialize TSweep<TRecNested>.Test('nested record of a Double', TRecNested((@Doubles[0])^), TRecNested((@Doubles[1])^));
  specialize TSweep<TRecSingle>.Test('record of a Single', TRecSingle((@Doubles[0])^), TRecSingle((@Doubles[1])^));
  specialize TSweep<TRecTwo>.Test('record of two Singles', TRecTwo((@Doubles[0])^), TRecTwo((@Doubles[1])^));
  specialize TSweep<TRecThree>.Test('record of three Singles', TRecThree((@Doubles[0])^), TRecThree((@Doubles[2])^));
  specialize TSweep<TRecFourDoubles>.Test('record of four Doubles', TRecFourDoubles((@Doubles[0])^),
    TRecFourDoubles((@Doubles[2])^));
  specialize TSweep<TArrDouble>.Test('array of two Doubles', TArrDouble((@Doubles[0])^), TArrDouble((@Doubles[2])^));
  specialize TSweep<TRecMixed>.Test('record of a Double and a number', Mixed, OtherMixed);
  specialize TSweep<TRecCase>.Test('record of a Double or a number', TRecCase((@Doubles[0])^), TRecCase((@Doubles[1])^));
  specialize TSweep<TRecExtended>.Test('record of an Extended', Extend, OtherExtend);
  specialize TSweep<TRecDates>.Test('record of a date and a Double', TRecDates((@Doubles[0])^),
    TRecDates((@Doubles[2])^));
  specialize TSweep<TRecDatesThree>.Test('record of a date and two Doubles', TRecDatesThree((@Doubles[0])^),
    TRecDatesThree((@Doubles[2])^));
  specialize TSweep<TRecVector>.Test('record of two Singles or an array of them', TRecVector((@Doubles[0])^),
    TRecVector((@Doubles[1])^));
  specialize TSweep<TRecColor>.Test('record of three Doubles or an array of them', TRecColor((@Doubles[0])^),
    TRecColor((@Doubles[2])^));
  specialize TSweep<TRecQuads>.Test('record of four Singles with many names', TRecQuads((@Doubles[0])^),
    TRecQuads((@Doubles[2])^));
{$if (FPC_FULLVERSION >= 30301) and defined(cpu64)}
  specialize TSweep<TRecPaddedCase>.Test('record of a Single with padding or two Singles',
    TRecPaddedCase((@Doubles[0])^), TRecPaddedCase((@Doubles[1])^));
{$endif}
  specialize TSweep<TRecExtendedCase>.Test('record of an Extended or its bytes', TRecExtendedCase((@Bytes[0])^),
    TRecExtendedCase((@Bytes[64])^));
  specialize TSweep<TRecExtendedLoose>.Test('packed record of an Extended and a number', Loose, OtherLoose);
  specialize TSweep<TRecLoose>.Test('packed record of 5 bytes', TRecLoose((@Bytes[0])^), TRecLoose((@Bytes[64])^));
  specialize TSweep<TRecLoose16>.Test('packed record of 16 bytes', TRecLoose16((@Bytes[0])^), TRecLoose16((@Bytes[64])^));
  specialize TSweep<TRecAround>.Test('record with a packed record in it', TRecAround((@Bytes[0])^), TRecAround((@Bytes[64])^));
  specialize TSweep<TRecShort>.Test('record of a short string', TRecShort((@Bytes[6])^), TRecShort((@Bytes[5])^));
  specialize TSweep<TRecSet>.Test('record of a set of 8 bytes', TRecSet((@Bytes[0])^), TRecSet((@Bytes[64])^));
  specialize TSweep<TRecNestedVar>.Test('record of a pointer to a nested routine', TRecNestedVar((@Bytes[0])^),
    TRecNestedVar((@Bytes[64])^));
  specialize TSweep<TShort>.Test('short string of 4 bytes', 'abc', 'xyz');
  specialize TSweep<TRecNone>.Test('empty record', TRecNone((@Doubles[0])^), TRecNone((@Doubles[1])^));
  specialize TSweep<Char>.Test('Char', 'a', 'b');
  specialize TSweep<WideChar>.Test('WideChar', 'a', #$1234);
  specialize TSweep<Boolean>.Test('Boolean', False, True);
  specialize TSweep<LongBool>.Test('LongBool', False, True);
  specialize TSweep<Boolean64>.Test('Boolean64', False, True);
  specialize TSweep<QWordBool>.Test('QWordBool', False, True);
  Text := 'first ' + IntToStr(1);
  OtherText := 'second ' + IntToStr(2);
  References := StringRefCount(OtherText);
  specialize TSweep<string>.Test('AnsiString', Text, OtherText);
  Wide := UnicodeString(Text);
  OtherWide := UnicodeString(OtherText);
  specialize TSweep<UnicodeString>.Test('UnicodeString', Wide, OtherWide);
  What := 'AnsiString';
  Check(StringRefCount(OtherText) = References, 'number of references afterwards');
  References := StringRefCount(OtherText);
  specialize TSweep<TRecText>.Test('record of a string', TRecText((@Text)^), TRecText((@OtherText)^));
  specialize TSweep<TObjText>.Test('object of a string', TObjText((@Text)^), TObjText((@OtherText)^));
  specialize TSweep<TArrText>.Test('array of a string', TArrText((@Text)^), TArrText((@OtherText)^));
  What := 'record, object and array of a string';
  Check(StringRefCount(OtherText) = References, 'number of references afterwards');
  specialize TSweep<TBytes>.Test('dynamic array', TBytes.Create(1, 2), TBytes.Create(3, 4));
  Bunch := TBytes.Create(1, 2);
  OtherBunch := TBytes.Create(3, 4);
  specialize TSweep<TRecBytes>.Test('record of a dynamic array', TRecBytes((@Bunch)^), TRecBytes((@OtherBunch)^));
  specialize TSweep<TRecArrBytes>.Test('record of an array of a dynamic array', TRecArrBytes((@Bunch)^),
    TRecArrBytes((@OtherBunch)^));
  Short := Text;
  OtherShort := OtherText;
  specialize TSweep<ShortString>.Test('ShortString', Short, OtherShort);
  Event.Code := @Bytes[0];
  Event.Data := @Bytes[1];
  OtherEvent.Code := @Bytes[2];
  OtherEvent.Data := @Bytes[3];
  specialize TSweep<TEvent>.Test('method pointer', TEvent(Event), TEvent(OtherEvent));
{$if FPC_FULLVERSION >= 30301} { the TValue of 3.2.4 holds no Variant }
  Value := 5;
  OtherValue := 7;
  specialize TSweep<Variant>.Test('Variant', Value, OtherValue);
{$endif}
{$ifdef Callbacks}
  TestCreateCallbackProc;
{$endif}
  TestSmallResult;
{$ifdef Refuses}
  TestRefused;
{$endif}
  TestBetween;
  TestReplaced;
{$if (FPC_FULLVERSION >= 30301) and not defined(NoIndexed)}
  TestIndexedProperties;
{$endif}
  Context.Free;
  Answer.Free;
  { an exception skips some checks }
  if (Failures <> 0) or (Checks <> Types * ChecksPerType + OtherChecks) then
  begin
    WriteLn('rtticall: ', Failures, ' wrong, ', Checks, ' checks of ', Types, ' types');
    Halt(1);
  end;
  WriteLn({$if defined(C_CONVENTION)}'fficdecl ok'{$elseif defined(FFI_MANAGER)}'fficall ok'{$else}'rtticall ok'{$endif});
end.
