{ smoke-intfinfo.pas: interfaces with type information. For WebAssembly, the compiler writes a class for each of them,
  whose methods hand their arguments to a callback, and a routine for each method, which the unit Rtti calls. It stopped
  with internal error 200306067 at an interface without a parent, which only a CORBA interface can be (issue #223), and
  with errors at a generic interface, at a parameter of a type in a class and at a name of 46 characters (issue
  #232). }
{$mode objfpc}
{$interfaces corba}
{$M+}
program intfinfo;

uses
  SysUtils, TypInfo, Rtti, intfinfounit;

type
  IFirst2 = interface;

  ISecond = interface(IFirst)
    ['{3C1D8E1B-52B0-4F0C-9C32-6E3C2C5F9A01}']
    function Third(const A, B: LongInt): LongInt;
  end;

  IFirst2 = interface
    ['{3C1D8E1B-52B0-4F0C-9C32-6E3C2C5F9A02}']
    function Double(const A: LongInt): LongInt;
  end;

  IIntPair = specialize IPair<LongInt, LongInt>;
  IIntBox = specialize IBox<LongInt>;

  { the names of the two classes differ only in a dot }
  TOuter = class
  type
    TInner = class
    end;
    TPair = record
      First, Second: LongInt;
    end;
  end;

  TOuter_TInner = class
  end;

  IInnerBox = specialize IBox<TOuter.TInner>;
  IOtherBox = specialize IBox<TOuter_TInner>;

  IMinusOne = specialize IValue<-1>;
  ITwoWords = specialize IText<'two words'>;

{$interfaces com}
  IManyKinds = interface
    ['{3C1D8E1B-52B0-4F0C-9C32-6E3C2C5F9A06}']
    function Swap(const A: TOuter.TPair): TOuter.TPair;
    function Sum(const A: array of LongInt): LongInt;
    function CountOf(const A: array of const): LongInt;
    procedure Clear(var A; Size: LongInt);
  end;
{$interfaces corba}

  TIntBox = class(TInterfacedObject, IIntBox, IManyKinds)
  public
    function Add(const A, B: LongInt): LongInt;
    function Swap(const A: TOuter.TPair): TOuter.TPair;
    function Sum(const A: array of LongInt): LongInt;
    function CountOf(const A: array of const): LongInt;
    procedure Clear(var A; Size: LongInt);
  end;

  THolder = class
  type
    INested = interface
      ['{3C1D8E1B-52B0-4F0C-9C32-6E3C2C5F9A03}']
      function Double(const A: LongInt): LongInt;
    end;
  end;

  TThunkClass = class of TInterfaceThunk;

  TReceiver = class
  public
    Method: LongInt;
    procedure Receive(Instance: Pointer; AMethod, Count: LongInt; Data: TInterfaceThunk.PArgData);
  end;

var
  Failed: Boolean = False;

procedure Check(const What: string; const Got, Want: LongInt);
begin
  if Got = Want then
    Exit;
  WriteLn(What, ': ', Got, ' instead of ', Want);
  Failed := True;
end;

function TIntBox.Add(const A, B: LongInt): LongInt;
begin
  Result := A * 100 + B;
end;

function TIntBox.Swap(const A: TOuter.TPair): TOuter.TPair;
begin
  Result.First := A.Second;
  Result.Second := A.First;
end;

function TIntBox.Sum(const A: array of LongInt): LongInt;
var
  Item: LongInt;
begin
  Result := 0;
  for Item in A do
    Inc(Result, Item);
end;

function TIntBox.CountOf(const A: array of const): LongInt;
begin
  Result := Length(A);
end;

procedure TIntBox.Clear(var A; Size: LongInt);
begin
  FillChar(A, Size, 0);
end;

procedure CheckInvoke;
var
  Kinds: IManyKinds;
  Pair: TOuter.TPair;
  Context: TRttiContext;
  Method: TRttiMethod;
  Box: IIntBox;
  Instance: TValue;
begin
  Box := TIntBox.Create;
  TValue.Make(@Box, TypeInfo(IIntBox), Instance);
  Context := TRttiContext.Create;
  try
    Method := Context.GetType(TypeInfo(IIntBox)).GetMethod('Add');
    Check('Add through Rtti', Method.Invoke(Instance, [TValue.specialize From<LongInt>(12),
      TValue.specialize From<LongInt>(34)]).AsInteger, 1234);
    Kinds := TIntBox.Create;
    TValue.Make(@Kinds, TypeInfo(IManyKinds), Instance);
    Pair.First := 12;
    Pair.Second := 34;
    Method := Context.GetType(TypeInfo(IManyKinds)).GetMethod('Swap');
    Pair := Method.Invoke(Instance, [TValue.specialize From<TOuter.TPair>(Pair)]).specialize AsType<TOuter.TPair>;
    Check('Swap through Rtti', Pair.First * 100 + Pair.Second, 3412);
  finally
    Context.Free;
  end;
end;

procedure TReceiver.Receive(Instance: Pointer; AMethod, Count: LongInt; Data: TInterfaceThunk.PArgData);
var
  I, Sum: LongInt;
begin
  Method := AMethod;
  Sum := 0;
  for I := 1 to Count do
    Sum := Sum * 100 + PLongInt(Data[I].Addr)^;
  if Assigned(Data[0].Addr) then
    PLongInt(Data[0].Addr)^ := Sum;
end;

function ThunkOf(const Info: PTypeInfo; const Receiver: TReceiver): TInterfaceThunk;
var
  Thunk: PPTypeInfo;
begin
  Thunk := PInterfaceData(GetTypeData(Info))^.ThunkClass;
  Result := TThunkClass(GetTypeData(Thunk^)^.ClassType).Create(@Receiver.Receive);
end;

procedure CheckCalls;
var
  Receiver: TReceiver;
  Second: ISecond;
  Plain: IFirst2;
  Nested: THolder.INested;
  Pair: IIntPair;
begin
  Receiver := TReceiver.Create;
  Second := ThunkOf(TypeInfo(ISecond), Receiver) as ISecond;
  Check('Third', Second.Third(12, 34), 1234);
  Check('method of Third', Receiver.Method, 2);
  Check('Double', Second.Double(56), 56);
  Check('method of Double', Receiver.Method, 1);
  Second.Send(1);
  Check('method of Send', Receiver.Method, 0);
  Plain := ThunkOf(TypeInfo(IFirst2), Receiver) as IFirst2;
  Check('Double after a forward declaration', Plain.Double(78), 78);
  Nested := ThunkOf(TypeInfo(THolder.INested), Receiver) as THolder.INested;
  Check('Double of a nested interface', Nested.Double(90), 90);
  Pair := ThunkOf(TypeInfo(IIntPair), Receiver) as IIntPair;
  Check('Join of a generic interface', Pair.Join(56, 78), 5678);
  { the objects have no references that are counted, and the program ends here }
end;

begin
  Check('kind of IEmpty', Ord(PTypeInfo(TypeInfo(IEmpty))^.Kind), Ord(tkInterfaceRaw));
  Check('kind of IFirst', Ord(PTypeInfo(TypeInfo(IFirst))^.Kind), Ord(tkInterfaceRaw));
  Check('kind of ISecond', Ord(PTypeInfo(TypeInfo(ISecond))^.Kind), Ord(tkInterfaceRaw));
  Check('kind of IIntPair', Ord(PTypeInfo(TypeInfo(IIntPair))^.Kind), Ord(tkInterfaceRaw));
  Check('kind of IInnerBox', Ord(PTypeInfo(TypeInfo(IInnerBox))^.Kind), Ord(tkInterface));
  Check('kind of IOtherBox', Ord(PTypeInfo(TypeInfo(IOtherBox))^.Kind), Ord(tkInterface));
  Check('kind of IMinusOne', Ord(PTypeInfo(TypeInfo(IMinusOne))^.Kind), Ord(tkInterfaceRaw));
  Check('kind of ITwoWords', Ord(PTypeInfo(TypeInfo(ITwoWords))^.Kind), Ord(tkInterfaceRaw));
  CheckInvoke;
  CheckCalls;
  if not Failed then
    WriteLn('intfinfo ok');
end.
