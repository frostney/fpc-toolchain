{$mode objfpc}{$Q+}
uses SysUtils;
var
  Price: Currency = 900000000000000;
  Result: Currency;
  Rate: Double = 1.055;
  Large: Double = 1E300;
  Zero: Double = 0;
  Number: LongInt;
begin
  for Number := 1 to 4 do
  begin
    WriteLn('start ', Number); Flush(Output);
    try
      case Number of
        1: Result := Large;
        2: Result := Price * Rate * 1000;
        3: Result := Price / 0.0001;
        4: Result := -Large;
      end;
      WriteLn('stored ', Number); Flush(Output);
      Zero := Result;
      WriteLn('read ', Number); Flush(Output);
    except
      on E: Exception do begin WriteLn('caught ', E.ClassName); Flush(Output); end;
    end;
  end;
end.
