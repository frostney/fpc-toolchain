{ %OPT=-O2 -Cr }
{ The type attribute on a generic record must survive specialization (0167).
  Both the constructor and its RTTI arguments must retain all 64 bits (0168). }
{$mode delphi}
program attr;

uses
  TypInfo;

type
  TNumberAttribute = class(TCustomAttribute)
    Value: QWord;
    constructor Create(AValue: QWord);
  end;

  [TNumber(High(QWord))]
  TBox<T> = record
    Item: T;
  end;

constructor TNumberAttribute.Create(AValue: QWord);
begin
  inherited Create;
  Value := AValue;
end;

var
  Table: PAttributeTable;
  Number: TCustomAttribute;
  Raw: QWord;
begin
  Table := GetAttributeTable(TypeInfo(TBox<LongInt>));
  if not Assigned(Table) or (Table^.AttributeCount <> 1) then
    Halt(1);
  Number := GetAttribute(Table, 0);
  if not (Number is TNumberAttribute) or (TNumberAttribute(Number).Value <> High(QWord)) then
    Halt(2);
  with Table^.AttributesList[0] do
  begin
    if (ArgLen <> SizeOf(Raw)) or not Assigned(ArgData) then
      Halt(3);
    Move(ArgData^, Raw, SizeOf(Raw));
  end;
  if Raw <> High(QWord) then
    Halt(4);
  WriteLn('attr ok');
end.
