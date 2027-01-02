{$mode objfpc}
{ each exception of the x87 leaves its number on the stack }
uses SysUtils;
var
  Result: Currency;
  Large: Double = 1E300;
  Zero: Double = 0;
  Number, Raised: LongInt;
begin
  for Number := 1 to 12 do
  begin
    Raised := 0;
    try
      Result := Large;
      Zero := Result;
    except
      on E: Exception do Raised := 1;
    end;
    Result := 1.5;
    Zero := 0;
    try
      Zero := Result * 2;
    except
      on E: Exception do Write(E.ClassName, ' ');
    end;
    WriteLn(Number, ' ', Raised, ' ', Zero:0:4); Flush(Output);
  end;
end.
