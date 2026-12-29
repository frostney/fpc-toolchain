{ genexprplain.pas: what smoke-genexpr.pas uses that is not generic; genexprgeneric.pas has generics of the same names }
{$mode delphi}
unit genexprplain;

interface

var
  Count: LongInt = 5;

function Pick: LongInt; overload;

implementation

function Pick: LongInt;
begin
  Result := 40;
end;

end.
