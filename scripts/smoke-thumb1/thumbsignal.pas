{ thumbsignal.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). A signal in Thumb code
  becomes an exception as one in ARM code does; before, the program ended with exit status 217 (patch 0380, issue
  #259). Prints "thumbsignal ok", or what is wrong and exits with 1. }
{$mode objfpc}
program thumbsignal;

uses
  SysUtils;

var
  Caught: LongInt = 0;
  Nothing: PLongInt = nil;
  I: LongInt;

procedure Store(P: PLongInt); noinline;
begin
  P^ := 5;
end;

begin
  for I := 1 to 3 do
    try
      if Nothing = nil then
        Store(Nothing);
      WriteLn('the store did not fail');
    except
      on E: EAccessViolation do
        Inc(Caught);
    end;
  if Caught <> 3 then
  begin
    WriteLn(Caught, ' exceptions instead of 3');
    Halt(1);
  end;
  WriteLn('thumbsignal ok');
end.
