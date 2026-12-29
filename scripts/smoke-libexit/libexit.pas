library libexit;

{ The library that host.c loads for the smoke row <host>:libexit. It gives a handler to C's atexit. }

{$linklib c}

type
  TExitHandler = procedure; cdecl;

function atexit(Handler: TExitHandler): LongInt; cdecl; external 'c';

var
  Calls: PLongInt;

procedure Gone; cdecl;
begin
  Inc(Calls^);
end;

function SmokeSetup(Counter: PLongInt): LongInt; cdecl;
begin
  Calls := Counter;
  SmokeSetup := atexit(@Gone);
end;

exports
  SmokeSetup;

end.
