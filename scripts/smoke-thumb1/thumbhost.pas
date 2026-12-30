{ thumbhost.pas: loads the library of thumblib.pas, whose file name it gets, and calls its routine under both names.
  Prints "thumbhost ok", or what went wrong and exits with 1. }
{$mode objfpc}
program thumbhost;

uses
  dynlibs;

type
  TWork = function(A, B, C, D, E: LongInt): LongInt; cdecl;

procedure Fail(const What: string);
begin
  WriteLn(What);
  Halt(1);
end;

procedure Check(Lib: TLibHandle; const Name: string);
var
  Work: TWork;
begin
  Pointer(Work) := GetProcAddress(Lib, Name);
  if not Assigned(Work) then
    Fail('no routine ' + Name);
  if Work(1, 2, 3, 4, 5) <> 5432804 then
    Fail(Name + ' gives a wrong number');
end;

var
  Lib: TLibHandle;
begin
  Lib := LoadLibrary(ParamStr(1));
  if Lib = NilHandle then
    Fail('cannot load the library: ' + GetLoadErrorStr);
  Check(Lib, 'Work');
  Check(Lib, 'WorkAgain');
  WriteLn('thumbhost ok');
end.
