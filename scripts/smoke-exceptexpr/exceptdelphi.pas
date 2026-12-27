{ exceptdelphi.pas: for smoke-exceptexpr.pas, a specialized routine in the except part of a try statement in Delphi
  mode, where "specialize" is not written (issue #164). }
{$mode delphi}
unit exceptdelphi;

interface

function InDelphiMode: LongInt;

implementation

uses
  SysUtils;

type
  TMath = class
    class function Twice<T>(A: T): T; static;
  end;

class function TMath.Twice<T>(A: T): T;
begin
  Result := A + A;
end;

function InDelphiMode: LongInt;
var
  Number: LongInt;
begin
  Result := 0;
  Number := 0;
  try
    raise Exception.Create('delphi');
  except
    on E: Exception do
      Result := TMath.Twice<LongInt>(Length(E.Message));
  end;
  try
    raise Exception.Create('delphi');
  except
    Number := TMath.Twice<LongInt>(1);
  end;
  Result := Result + Number;
end;

end.
