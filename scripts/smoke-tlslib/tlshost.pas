{ tlshost <file>: loads the library tlslib.pas and calls it in two threads. Each thread has its own copy of each of the
  library's thread variables, so each counts from 1. Prints "tlslib ok". }
program tlshost;

{$mode objfpc}{$H+}

uses
  cthreads, SysUtils, DynLibs;

type
  TNext = function: LongInt; cdecl;

var
  Next: TNext;
  Failures: LongInt;

procedure Check(const Where: string; First: LongInt);
var
  I, Got: LongInt;
begin
  for I := First to First + 2 do
  begin
    Got := Next();
    if Got <> 1114 * I then
    begin
      WriteLn(Where, ', call ', I, ': ', Got, ' instead of ', 1114 * I);
      Inc(Failures);
    end;
  end;
end;

function InThread(Data: Pointer): PtrInt;
begin
  Check('thread', 1);
  Result := 0;
end;

var
  Lib: TLibHandle;
  Id: TThreadID;

begin
  Lib := LoadLibrary(ParamStr(1));
  if Lib = NilHandle then
  begin
    WriteLn('not loaded: ', GetLoadErrorStr);
    Halt(1);
  end;
  Pointer(Next) := GetProcAddress(Lib, 'Next');
  Check('main', 1);
  BeginThread(@InThread, nil, Id);
  WaitForThreadTerminate(Id, 0);
  Check('main again', 4);
  if Failures <> 0 then
    Halt(1);
  WriteLn('tlslib ok');
end.
