{ %NEEDLIBC }
{ smoke-cexit.pas: the smoke row <target>:cexit (SMOKE_CEXIT in toolchain.conf). A program that links the C library
  ends through it: its atexit functions run, and what C printed is written (issue #283). The output goes to a pipe, so
  C holds the line back until the end. Prints "cexit ok" from an atexit function. }
{$mode objfpc}
program cexit;

{$linklib c}

function puts(S: PAnsiChar): longint; cdecl; external 'c';
function atexit(Handler: Pointer): longint; cdecl; external 'c';

procedure AtTheEnd; cdecl;
begin
  puts('cexit ok');
end;

begin
  if atexit(@AtTheEnd) <> 0 then
    Halt(1);
end.
