{ genexprgeneric.pas: generics with the names of what genexprplain.pas has }
{$mode delphi}
unit genexprgeneric;

interface

type
  Count<T> = class
    class function Size: LongInt; static;
  end;

  Kind<T> = class
    class function Size: LongInt; static;
  end;

function Pick<T>(A: T): T; overload;

implementation

class function Count<T>.Size: LongInt;
begin
  Result := SizeOf(T);
end;

class function Kind<T>.Size: LongInt;
begin
  Result := SizeOf(T);
end;

function Pick<T>(A: T): T;
begin
  Result := A;
end;

end.
