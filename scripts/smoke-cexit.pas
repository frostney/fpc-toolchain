{ %NEEDLIBC }
{ smoke-cexit.pas: the smoke row <target>:cexit (SMOKE_CEXIT in toolchain.conf). A program that links the C library
  ends through it: its atexit functions run, and what C printed is written (issue #283). The output goes to a pipe, so
  C holds the line back until the end. glibc's atexit needs crtbegin.o of GCC, which a cross target can lack, so this
  calls __cxa_atexit, which atexit calls too. Prints "cexit ok" from the function it registers. }
{$mode objfpc}
program cexit;

{$linklib c}

function puts(S: PAnsiChar): longint; cdecl; external 'c';
function __cxa_atexit(Handler, Data, Module: Pointer): longint; cdecl; external 'c';

procedure AtTheEnd(Data: Pointer); cdecl;
begin
  puts('cexit ok');
end;

begin
  if __cxa_atexit(@AtTheEnd, nil, nil) <> 0 then
    Halt(1);
end.
