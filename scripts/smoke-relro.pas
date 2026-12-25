{ %OPT=-Cg }
program relro;

{ A program's read-only data stays read-only where the compiler puts it in .data.rel.ro. TCheck's virtual method table
  is position independent code here, and TObject's is in the run time library, whose units are that on some of these
  targets only (patches 0205, 0207 and 0212). }
{$mode objfpc}

uses
  BaseUnix;

type
  TCheck = class
  end;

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
  else if CanWrite(Pointer(TObject)) or CanWrite(Pointer(TCheck)) then
    WriteLn('relro FAIL: a method table can be written')
  else
    WriteLn('relro ok');
end.
