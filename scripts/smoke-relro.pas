program relro;

{ A program's read-only data stays read-only where the compiler puts it in .data.rel.ro: TObject's virtual method table
  is in the run time library, whose units are position independent code on some of these targets (patches 0204, 0206 and
  0211). }
{$mode objfpc}

uses
  BaseUnix;

{ Has the system write the byte that is at Address there again: it refuses that where the memory is read-only }
function CanWrite(Address: Pointer): Boolean;
var
  Pipe: TFilDes;
begin
  FpPipe(Pipe);
  FpWrite(Pipe[1], PAnsiChar(Address)^, 1);
  Result := FpRead(Pipe[0], PAnsiChar(Address)^, 1) = 1;
  if not Result and (FpGetErrNo <> ESysEFAULT) then
    WriteLn('relro FAIL: error ', FpGetErrNo);
  FpClose(Pipe[0]);
  FpClose(Pipe[1]);
end;

var
  Data: LongInt = 1;
begin
  if not CanWrite(@Data) then
    WriteLn('relro FAIL: a variable is read-only')
  else if CanWrite(Pointer(TObject)) then
    WriteLn('relro FAIL: the method table of TObject can be written')
  else
    WriteLn('relro ok');
end.
