{ %OPT=-O2 -Cr }
{ smoke-attr.pas: the smoke row <target>:attr (SMOKE_ATTR in toolchain.conf). Specialize a generic record
  from another unit (0167) and check High(QWord) in the constructor and raw arguments (0168).
  Use -O2 -Cr to catch range errors in optimized code at the unsigned boundary. Prints "attr ok". }
{$mode delphi}
program attr;

uses
  TypInfo, attrtypes;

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
