{ initlib: the library of the smoke row <target>:libinit. Its initialization and its finalization each print a line. }
library initlib;

{$mode objfpc}

uses
  cthreads;

var
  Starts: LongInt;

function Started: LongInt; cdecl;
begin
  Result := Starts;
end;

exports
  Started;

initialization
  Inc(Starts);
  WriteLn('start');
  Flush(Output);

finalization
  WriteLn('end');
  Flush(Output);
end.
