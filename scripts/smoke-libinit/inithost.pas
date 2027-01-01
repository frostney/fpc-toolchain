{ inithost <file> [close]: loads the library initlib.pas, prints how often its initialization has run, and ends through
  the C library's exit, as a C program does. With "close", it unloads the library first. }
program inithost;

{$mode objfpc}{$H+}

uses
  cthreads, DynLibs;

type
  TStarted = function: LongInt; cdecl;

procedure CExit(Code: LongInt); cdecl; external 'c' name 'exit';

var
  Lib: TLibHandle;

begin
  Lib := LoadLibrary(ParamStr(1));
  if Lib = NilHandle then
  begin
    WriteLn('not loaded: ', GetLoadErrorStr);
    Halt(1);
  end;
  WriteLn('starts: ', TStarted(GetProcAddress(Lib, 'Started'))());
  if ParamStr(2) = 'close' then
  begin
    Flush(Output);
    UnloadLibrary(Lib);
    WriteLn('closed');
  end;
  Flush(Output);
  CExit(0);
end.
