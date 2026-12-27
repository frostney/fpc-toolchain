{ smoke-rttialign.pas: the smoke row <target>:rttialign (SMOKE_RTTIALIGN in toolchain.conf). On 32-bit ARM and MIPS the
  compiler aligns some type information to 8 bytes and some to 4. TTypeData.RecInitData and the parameter types of a
  method type were read with the other alignment (issue #172), so the Rtti unit took a record with a string for one
  without. The maximum length of a short string and the properties of a class have the same fault in 3.2.4, and the
  kind of a Currency type and the methods of a record without field information in 3.3.1, on every processor that
  needs aligned data. Prints "rttialign ok". }
{$mode objfpc}{$h+}
{$modeswitch advancedrecords}
program rttialign;

uses
  TypInfo, Rtti;

type
  { type names of several lengths, so that the data behind them starts at each place }
  TA = record S: string; end;
  TAb = record S: string; end;
  TAbc = record S: string; end;
  TAbcd = record S: string; end;
  TAbcde = record S: string; N: Int64; end;
  TAbcdef = record N: Int64; S: string; end;
  TAbcdefg = record A: array of LongInt; end;
  TPlain = record N: LongInt; end;
  TMa = procedure(A: LongInt; const B: string; C: Double) of object;
  TMab = function(A: Int64; const B: string): TA of object;
  TMabc = procedure(A: string) of object;
  TMabcd = procedure(A: Double; B, C: Byte) of object;
  TS = string[10];
  TSa = string[11];
  TSab = string[12];
  TSabc = string[13];
  TC = type Currency;
  TCa = type Currency;
  TCab = type Currency;
  TCabc = type Currency;
  {$M+}
  TWithProperties = class
  private
    FFirst: LongInt;
    FSecond: string;
  published
    property First: LongInt read FFirst;
    property Second: string read FSecond;
  end;
  {$M-}
{$if FPC_FULLVERSION >= 30300}
{$push}
{$RTTI EXPLICIT METHODS([vcPublic]) PROPERTIES([vcPublic]) FIELDS([])}
  TNoFields = record
  private
    FNumber: LongInt;
  public
    procedure First;
    procedure Second;
    property Number: LongInt read FNumber;
  end;
{$pop}
{$endif}

var
  Failures: LongInt;

procedure Fail(const What: string);
begin
  Inc(Failures);
  WriteLn('wrong: ', What);
end;

procedure CheckRecord(Info: PTypeInfo; Managed: LongInt);
var
  Init: PRecInitData;
begin
  Init := GetTypeData(Info)^.RecInitData;
  if Init^.ManagedFieldCount <> Managed then
    Fail(Info^.Name + ' has managed fields');
  if Init^.Size <> GetTypeData(Info)^.RecSize then
    Fail(Info^.Name + ' has another size');
  if IsManaged(Info) <> (Managed > 0) then
    Fail('IsManaged of ' + Info^.Name);
end;

procedure CheckMethod(Info: PTypeInfo; const Types: array of PTypeInfo);
var
  Context: TRttiContext;
  Parameters: specialize TArray<TRttiParameter>;
  I: LongInt;
begin
  Context := TRttiContext.Create;
  Parameters := (Context.GetType(Info) as TRttiInvokableType).GetParameters;
  if Length(Parameters) <> Length(Types) then
    Fail(Info^.Name + ' has another number of parameters')
  else
    for I := 0 to High(Types) do
      if Parameters[I].ParamType.Handle <> Types[I] then
        Fail(Info^.Name + ' has another parameter type');
  Context.Free;
end;

procedure CheckString(Info: PTypeInfo; Size: LongInt);
begin
  if GetTypeData(Info)^.MaxLength <> Size then
    Fail(Info^.Name + ' has another maximum length');
end;

procedure CheckCurrency(Info: PTypeInfo);
begin
  if (Info^.Kind = tkFloat) and (GetTypeData(Info)^.FloatType <> ftCurr) then
    Fail(Info^.Name + ' is another floating-point type');
end;

{$if FPC_FULLVERSION >= 30300}
procedure TNoFields.First;
begin
end;

procedure TNoFields.Second;
begin
end;

procedure CheckNoFields;
var
  Data: PRecordData;
begin
  Data := PRecordData(GetTypeData(TypeInfo(TNoFields)));
  if Data^.ExtendedFieldCount <> 0 then
    Fail('TNoFields has fields')
  else if (Data^.MethodTable^.Count <> 2) or (Data^.MethodTable^.Method[1]^.Name <> 'Second') then
    Fail('TNoFields has other methods')
  else if (Data^.ExRTTITable^.PropCount <> 1) or (Data^.ExRTTITable^.Prop[0]^.Info^.Name <> 'Number') then
    Fail('TNoFields has other properties');
end;
{$endif}

procedure CheckProperties;
var
  Context: TRttiContext;
  Properties: specialize TArray<TRttiProperty>;
begin
  Context := TRttiContext.Create;
  Properties := Context.GetType(TWithProperties).GetProperties;
  if Length(Properties) <> 2 then
    Fail('TWithProperties has another number of properties')
  else if (Properties[0].Name <> 'First') or (Properties[1].Name <> 'Second') then
    Fail('TWithProperties has other properties');
  Context.Free;
end;

begin
  CheckRecord(TypeInfo(TA), 1);
  CheckRecord(TypeInfo(TAb), 1);
  CheckRecord(TypeInfo(TAbc), 1);
  CheckRecord(TypeInfo(TAbcd), 1);
  CheckRecord(TypeInfo(TAbcde), 1);
  CheckRecord(TypeInfo(TAbcdef), 1);
  CheckRecord(TypeInfo(TAbcdefg), 1);
  CheckRecord(TypeInfo(TPlain), 0);
  CheckMethod(TypeInfo(TMa), [TypeInfo(LongInt), TypeInfo(string), TypeInfo(Double)]);
  CheckMethod(TypeInfo(TMab), [TypeInfo(Int64), TypeInfo(string)]);
  CheckMethod(TypeInfo(TMabc), [TypeInfo(string)]);
  CheckMethod(TypeInfo(TMabcd), [TypeInfo(Double), TypeInfo(Byte), TypeInfo(Byte)]);
  CheckString(TypeInfo(ShortString), 255);
  CheckString(TypeInfo(TS), 10);
  CheckString(TypeInfo(TSa), 11);
  CheckString(TypeInfo(TSab), 12);
  CheckString(TypeInfo(TSabc), 13);
  CheckCurrency(TypeInfo(Currency));
  CheckCurrency(TypeInfo(TC));
  CheckCurrency(TypeInfo(TCa));
  CheckCurrency(TypeInfo(TCab));
  CheckCurrency(TypeInfo(TCabc));
  CheckProperties;
{$if FPC_FULLVERSION >= 30300}
  CheckNoFields;
{$endif}
  if Failures = 0 then
    WriteLn('rttialign ok')
  else
    Halt(1);
end.
