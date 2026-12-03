{ %OPT=-O3 }
{ smoke-dfaexc.pas: the smoke row <target>:dfaexc (SMOKE_DFAEXC in toolchain.conf), compiled with the options of its
  first line. Node DFA with exception edges (patch 0103 of 3.3.1) gives procedures with try..finally life
  information from -O3 on (-O2 -OoDFA). Until patch 0119 its solver never finished when an if condition inside a
  protected block defines a variable, here through an out parameter, that is read where an exception continues:
  the compiler spun at 100% CPU (fpc-toolchain issue 6). A repeat loop around try..finally with an exit inside,
  as a file watcher's start-up loop has it, still hung 3.3.1+3 at -O3 and -O4. Prints "dfaexc ok". }
{$mode objfpc}
program dfaexc;

var
  Freed: Integer;

function Load(ACount: Integer; out AStarted: Boolean): Boolean;
begin
  AStarted := ACount > 0;
  Result := ACount > 3;
end;

{ the loop: an exit inside try..finally, then an exit on the out parameter after it }
function Start(ACount: Integer): Boolean;
var
  Started: Boolean;
  P: PInteger;
begin
  repeat
    New(P);
    try
      if Load(ACount, Started) then
        Exit(True);
    finally
      Dispose(P);
      Inc(Freed);
    end;
    if not Started then
      Exit(False);
    Inc(ACount);
  until False;
end;

function Get(out AValue: Pointer): Boolean;
begin
  AValue := @Freed;
  Result := True;
end;

{ the function result defined in the condition, read in the finally block }
function Found: Pointer;
begin
  try
    if Get(Result) then
      Inc(Freed);
  finally
    if Result = nil then
      Inc(Freed, 100);
  end;
end;

var
  Ok: Boolean;
begin
  Ok := True;
  if not Start(1) or (Freed <> 4) then
  begin
    WriteLn('dfaexc FAIL: Start(1) took ', Freed, ' passes, expected 4 and True');
    Ok := False;
  end;
  if Start(0) or (Freed <> 5) then
  begin
    WriteLn('dfaexc FAIL: Start(0) did not stop after one pass');
    Ok := False;
  end;
  if (Found <> @Freed) or (Freed <> 6) then
  begin
    WriteLn('dfaexc FAIL: Found returned the wrong pointer or ran the wrong branch');
    Ok := False;
  end;
  if not Ok then
    Halt(1);
  WriteLn('dfaexc ok');
end.
