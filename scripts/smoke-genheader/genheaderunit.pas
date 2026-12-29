unit genheaderunit;

{$mode objfpc}
{$modeswitch functionreferences}
{$modeswitch anonymousfunctions}

interface

type
  generic TGet<T> = reference to function: T;

generic function Make<T>: specialize TGet<T>;

implementation

generic function Make<T>: specialize TGet<T>;
begin
  Result := function: T
    begin
      Result := Default(T);
    end;
end;

end.
