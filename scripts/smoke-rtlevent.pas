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
  process. }
function Watcher(Parameter: Pointer): PtrInt;
var
  Info: Text;
begin
  Sleep(TimeoutMs div 2);
  Assign(Info, '/proc/self/task/' + IntToStr(GetProcessID) + '/syscall');
  {$I-}
  Reset(Info);
  ReadLn(Info, SystemCall);
  Close(Info);
  {$I+}
  if IOResult <> 0 then
    SystemCall := '';
  Result := 0;
end;

function Waker(Event: Pointer): PtrInt;
begin
  Sleep(100);
  RTLEventSetEvent(PRTLEvent(Event));
  Result := 0;
end;

procedure CheckClock;
var
  Parts: TStringArray;
  Operation: LongInt;
begin
  Parts := SystemCall.Split([' ']);
  if Length(Parts) < 3 then
    Fail('the kernel does not show the wait: "' + SystemCall + '"')
  else if not TryStrToInt(Parts[2].Replace('0x', '$'), Operation)
    or (Operation and FUTEX_COMMAND <> FUTEX_WAIT_BITSET) then
    Fail('the thread does not wait in futex: "' + SystemCall + '"')
  else if Operation and FUTEX_CLOCK_REALTIME <> 0 then
    Fail('the wait sleeps on the wall clock');
end;

var
  Event: PRTLEvent;
  Start, Took: Int64;
  Thread: TThreadID;
begin
  Event := RTLEventCreate;

  Thread := BeginThread(@Watcher, nil);
  Start := MonotonicMs;
  RTLEventWaitFor(Event, TimeoutMs);
  Took := MonotonicMs - Start;
  WaitForThreadTerminate(Thread, 0);
  CheckClock;
  if (Took < TimeoutMs - 5) or (Took > TimeoutMs + 20000) then
    Fail('a wait of ' + IntToStr(TimeoutMs) + ' ms took ' + IntToStr(Took) + ' ms');

  RTLEventSetEvent(Event);
  Start := MonotonicMs;
  RTLEventWaitFor(Event, 60000);
  if MonotonicMs - Start > 30000 then
    Fail('a wait for an event that is set did not end at once');

  Thread := BeginThread(@Waker, Event);
  Start := MonotonicMs;
  RTLEventWaitFor(Event, 60000);
  if MonotonicMs - Start > 30000 then
    Fail('a wait did not end when another thread set the event');
  WaitForThreadTerminate(Thread, 0);

  RTLEventDestroy(Event);
  if Failures > 0 then
    Halt(1);
  WriteLn('rtlevent ok');
end.
