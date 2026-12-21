{ The final compile of smoke-attr.pas must read this generic from attrtypes.ppu. }
{$mode delphi}
unit attrtypes;

interface

type
  TNumberAttribute = class(TCustomAttribute)
    Value: QWord;
    constructor Create(AValue: QWord);
  end;

  [TNumber(High(QWord))]
  TBox<T> = record
    Item: T;
  end;

implementation

constructor TNumberAttribute.Create(AValue: QWord);
begin
  inherited Create;
  Value := AValue;
end;

end.
