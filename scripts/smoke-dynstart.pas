{ smoke-dynstart.pas: the smoke row <target>:dynstart (SMOKE_DYNSTART in toolchain.conf). A program that uses a shared
  library but not the C library starts at _dynamic_start. On SPARC64 that routine was empty, so the processor ran on
  into the code behind it (issue #175). A build has no dynamic linker for this target, so the program reads the code of
  the routine: it has to store %g1, the exit routine of the dynamic linker. Prints "dynstart ok". }
{$mode objfpc}
program dynstart;

procedure DynamicStart; external name '_dynamic_start';

function StoresExitRoutine: Boolean;
var
  Code: PLongWord;
  I: LongInt;
begin
  Code := PLongWord(@DynamicStart);
  for I := 0 to 9 do begin
    { "stx %g1, [...]": format 3, register 1, operation 14 }
    if Code[I] and $FFF80000 = $C2700000 then
      Exit(True);
    { the end of the routine: a return, or a branch }
    if (Code[I] and $FFF80000 = $81C00000) or (Code[I] and $FFC00000 = $10800000) then
      Break;
  end;
  Result := False;
end;

begin
  if not StoresExitRoutine then begin
    WriteLn('_dynamic_start does not store the exit routine');
    Halt(1);
  end;
  WriteLn('dynstart ok');
end.
