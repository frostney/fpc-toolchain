{ %NEEDLIBC }
{ smoke-rtlevent.pas: the smoke row <target>:rtlevent (SMOKE_RTLEVENT in toolchain.conf). On Linux, RTLEventWaitFor with
  a timeout slept until a time of the wall clock, so it slept longer when the machine's time was set back (issue #208,
  patch 0347). A thread reads from the kernel which clock the main thread sleeps on. The wait must also last as long as
  asked, and end early when the event is set. Needs the machine's own kernel and glibc. Prints "rtlevent ok". }
{$mode objfpc}{$H+}
program smokertlevent;

uses
  cthreads, Linux, SysUtils, UnixType;

const
  TimeoutMs = 1000;
  { the operation of the system call futex, its second argument }
  FUTEX_COMMAND = 127;
  FUTEX_WAIT_BITSET = 9;
  FUTEX_CLOCK_REALTIME = 256;

var
  Failures: LongInt;
  SystemCall: string;

procedure Fail(const What: string);
begin
  WriteLn('wrong: ', What);
  Inc(Failures);
end;

function MonotonicMs: Int64;
var
  Time: TTimeSpec;
begin
  if clock_gettime(CLOCK_MONOTONIC, @Time) <> 0 then
    Halt(2);
  Result := Int64(Time.tv_sec) * 1000 + Time.tv_nsec div 1000000;
end;

{ The kernel shows the call a thread waits in: its number and its arguments. The main thread has the number of the
  process. '' when it cannot be read }
function MainThreadCall: string;
var
  Info: Text;
begin
  Result := '';
  Assign(Info, '/proc/self/task/' + IntToStr(GetProcessID) + '/syscall');
  {$I-}
  Reset(Info);
  ReadLn(Info, Result);
  Close(Info);
  {$I+}
  if IOResult <> 0 then
    Result := '';
end;

{ The operation, if the call is a wait in futex. The number of the call is not checked, since it differs between
  processors. -1 when the second argument is no such operation }
function FutexOperation(const Call: string): LongInt;
var
  Parts: TStringArray;
begin
  Parts := Call.Split([' ']);
  if (Length(Parts) < 3) or not TryStrToInt(Parts[2].Replace('0x', '$'), Result)
    or (Result and FUTEX_COMMAND <> FUTEX_WAIT_BITSET) then
    Result := -1;
end;

{ Looks until the main thread waits, and only then sets the event. So it cannot see a later wait of the main thread,
  such as the one for the end of this thread, which sleeps on the wall clock. }
function Watcher(Event: Pointer): PtrInt;
var
  Start: Int64;
begin
  Start := MonotonicMs;
  repeat
    Sleep(50);
    SystemCall := MainThreadCall;
  until (FutexOperation(SystemCall) >= 0) or (MonotonicMs - Start > 20000);
  RTLEventSetEvent(PRTLEvent(Event));
  Result := 0;
end;

procedure CheckClock;
var
  Operation: LongInt;
begin
  Operation := FutexOperation(SystemCall);
  if Operation < 0 then
    Fail('the kernel does not show a wait in futex: "' + SystemCall + '"')
  else if Operation and FUTEX_CLOCK_REALTIME <> 0 then
    Fail('the wait sleeps on the wall clock');
end;

var
  Event: PRTLEvent;
  Start, Took: Int64;
  Thread: TThreadID;
begin
  Event := RTLEventCreate;

  Thread := BeginThread(@Watcher, Event);
  Start := MonotonicMs;
  RTLEventWaitFor(Event, 60000);
  if MonotonicMs - Start > 50000 then
    Fail('a wait did not end when another thread set the event');
  WaitForThreadTerminate(Thread, 0);
  CheckClock;

  Start := MonotonicMs;
  RTLEventWaitFor(Event, TimeoutMs);
  Took := MonotonicMs - Start;
  if (Took < TimeoutMs - 5) or (Took > TimeoutMs + 20000) then
    Fail('a wait of ' + IntToStr(TimeoutMs) + ' ms took ' + IntToStr(Took) + ' ms');

  RTLEventSetEvent(Event);
  Start := MonotonicMs;
  RTLEventWaitFor(Event, 30000);
  if MonotonicMs - Start > 20000 then
    Fail('a wait for an event that is set did not end at once');

  RTLEventDestroy(Event);
  if Failures > 0 then
    Halt(1);
  WriteLn('rtlevent ok');
end.
