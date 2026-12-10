{ smoke-threadmgr.pas: the smoke row <target>:threadmgr (SMOKE_THREADMGR in toolchain.conf). On Darwin, cthreads looks
  up pthread_setname_np when it is first called instead of opening libSystem again at start-up (patch 0160 of 3.3.1),
  and finds its pthread functions in libsystem_pthread with dlsym when the thread manager starts instead of importing
  them (patch 0161). A function missing everywhere stops the program with runtime error 232; the thread manager's
  start is run again here and must return True. Then a thread with threadvars of its own, which names itself and
  reads the name back, a critical section entered from both threads, an RTL event set and waited for in both
  directions, a wait that must last until its timeout, a yield and a join. Prints "threadmgr ok". }
{$mode objfpc}
program smokethreadmgr;

uses
  cthreads, SysUtils;

threadvar
  Counter: LongInt;

{ pthread_t is the thread manager's TThreadID on Darwin }
function pthread_getname_np(thread: TThreadID; name: PAnsiChar; len: SizeUInt): LongInt; cdecl; external 'c';

var
  CS: TRTLCriticalSection;
  Ready, Go: PRTLEvent;
  Shared, WorkerCounter, Failures: LongInt;
  WorkerName: array[0..63] of AnsiChar;

procedure Fail(const What: string);
begin
  WriteLn('threadmgr FAIL: ', What);
  Inc(Failures);
end;

function Worker(P: Pointer): PtrInt;
var
  I: LongInt;
begin
  SetThreadDebugName(TThreadID(-1), 'smoke-threadmgr');
  if pthread_getname_np(GetCurrentThreadId, @WorkerName[0], SizeOf(WorkerName)) <> 0 then
    WorkerName[0] := #0;
  for I := 1 to 1000 do
    Inc(Counter);
  WorkerCounter := Counter;
  EnterCriticalSection(CS);
  Inc(Shared);
  LeaveCriticalSection(CS);
  RTLEventSetEvent(Ready);
  RTLEventWaitFor(Go);
  Result := 7;
end;

var
  TM: TThreadManager;
  Start: QWord;
  Id: TThreadID;
  ThreadId: TThreadID;
begin
  Failures := 0;
  GetThreadManager(TM);
  if not TM.InitManager() then
    Fail('the thread manager did not find every pthread function');
  if GetCurrentThreadId = TThreadID(0) then
    Fail('no thread id');
  Counter := 5;
  Shared := 0;
  InitCriticalSection(CS);
  Ready := RTLEventCreate;
  Go := RTLEventCreate;
  { nothing sets Go yet: this wait lasts until it times out }
  Start := GetTickCount64;
  RTLEventWaitFor(Go, 50);
  if GetTickCount64 - Start < 40 then
    Fail(Format('a wait of 50 ms returned after %d ms', [GetTickCount64 - Start]));
  Id := BeginThread(nil, DefaultStackSize, @Worker, nil, 0, ThreadId);
  if Id = TThreadID(0) then
    Fail('BeginThread')
  else
  begin
    RTLEventWaitFor(Ready);
    if TryEnterCriticalSection(CS) <> 0 then
    begin
      Inc(Shared);
      LeaveCriticalSection(CS);
    end
    else
      Fail('TryEnterCriticalSection');
    ThreadSwitch;
    RTLEventSetEvent(Go);
    if WaitForThreadTerminate(Id, 0) <> 7 then
      Fail('the thread''s result');
    CloseThread(Id);
  end;
  RTLEventResetEvent(Go);
  RTLEventDestroy(Ready);
  RTLEventDestroy(Go);
  DoneCriticalSection(CS);
  if Counter <> 5 then
    Fail(Format('the main thread''s threadvar is %d', [Counter]));
  if WorkerCounter <> 1000 then
    Fail(Format('the thread''s threadvar was %d', [WorkerCounter]));
  if StrPas(WorkerName) <> 'smoke-threadmgr' then
    Fail(Format('the thread''s name is "%s"', [StrPas(WorkerName)]));
  if Shared <> 2 then
    Fail(Format('the critical section counted %d', [Shared]));
  if Failures = 0 then
    WriteLn('threadmgr ok')
  else
    Halt(1);
end.
