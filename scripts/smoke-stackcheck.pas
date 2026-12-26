{ %OPT=-Ct }
{ smoke-stackcheck.pas: the smoke row <target>:stackcheck (SMOKE_STACKCHECK in toolchain.conf), compiled with the
  options of its first line. A program with stack checking reports that its main thread's stack is full. On macOS it
  crashed instead, because the RTL took the stack for larger than it is, or on x86_64 reported this at 256 KB (issue
  #135). Prints "stackcheck ok". }
{$mode objfpc}
program stackcheck;

uses
  SysUtils;

{$ifdef darwin}
function pthread_self: Pointer; cdecl; external 'c';
function pthread_get_stackaddr_np(Thread: Pointer): Pointer; cdecl; external 'c';
function pthread_get_stacksize_np(Thread: Pointer): SizeUInt; cdecl; external 'c';
{$endif}

function Descend(Depth: LongInt): LongInt;
var
  Block: array[0..1023] of Byte;
begin
  FillChar(Block, SizeOf(Block), Depth);
  Result := Block[Depth and 1023] and 1;
  if Depth > 1 then
    Result := Result + Descend(Depth - 1);
end;

begin
{$ifdef darwin}
  { the wrong end can be so close that the check still reports the overflow in time }
  if StackBottom < pthread_get_stackaddr_np(pthread_self) - pthread_get_stacksize_np(pthread_self) then
  begin
    writeln('stackcheck FAIL: the RTL takes the stack for larger than it is');
    halt(1);
  end;
{$endif}
  if Descend(1000) <> 500 then
  begin
    writeln('stackcheck FAIL: a wrong sum');
    halt(1);
  end;
  try
    Descend(High(LongInt));
    writeln('stackcheck FAIL: the full stack was not reported');
    halt(1);
  except
    on EStackOverflow do
      writeln('stackcheck ok');
  end;
end.
