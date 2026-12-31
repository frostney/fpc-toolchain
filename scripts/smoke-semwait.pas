{ %NEEDLIBC }
{ smoke-semwait.pas: the smoke row <target>:semwait (SMOKE_SEMWAIT in toolchain.conf). A wait with a timeout for a
  semaphore or a mutex of the unit SyncObjs that nobody releases ends with wrTimeout, and not before its time, also when
  signals come in between. A timeout of more than 24 days does not end at once (patches 0364 to 0366, issue #248).
  macOS has no semaphores without a name, so only the mutex and the event are checked there. Prints "semwait ok", or
  what is wrong and exits with 1. }
{$mode objfpc}
program semwait;

uses
  cthreads, Classes, SysUtils, BaseUnix, SyncObjs;

type
  TSignaller = class(TThread)
  protected
    procedure Execute; override;
  end;

  TContender = class(TThread)
  protected
    procedure Execute; override;
  end;

  TReleaser = class(TThread)
  protected
    procedure Execute; override;
  end;

const
  { 27 days, more than fits in a LongInt }
  LongTimeout = $90000000;

var
  Failed: Boolean = False;
  LastWait: Boolean = False;
  MainThread: TThreadID;
  Mutex: TMutex;
  Event: TEvent;
  Semaphore: TSemaphore;

function pthread_kill(Thread: TThreadID; Signal: cint): cint; cdecl; external 'pthread';

procedure IgnoreSignal(Signal: cint); cdecl;
begin
end;

procedure TSignaller.Execute;
var
  Turn: Integer;
begin
  for Turn := 1 to 10 do
  begin
    Sleep(20);
    pthread_kill(MainThread, SIGUSR1);
  end;
end;

procedure Check(const Name: string; Found, Expected: TWaitResult; Began: QWord; Timeout: Cardinal);
var
  Passed: QWord;
begin
  Passed := GetTickCount64 - Began;
  if Found <> Expected then
  begin
    WriteLn('wrong: ', Name, ' gives ', Found, ', not ', Expected);
    Failed := True;
  end;
  { the tick count is cut to milliseconds }
  if Passed + 1 < Timeout then
  begin
    WriteLn('wrong: ', Name, ' ends after ', Passed, ' ms, not ', Timeout);
    Failed := True;
  end;
end;

procedure TContender.Execute;
var
  Began: QWord;
begin
  Began := GetTickCount64;
  Check('a mutex without a wait', Mutex.WaitFor(0), wrTimeout, Began, 0);
  Began := GetTickCount64;
  Check('a mutex', Mutex.WaitFor(200), wrTimeout, Began, 200);
  LastWait := True;
  Check('a mutex with a long wait', Mutex.WaitFor(LongTimeout), wrSignaled, GetTickCount64, 0);
  Mutex.Release;
end;

procedure TReleaser.Execute;
begin
  Sleep(200);
  if Assigned(Semaphore) then
    Semaphore.Release
  else
    Event.SetEvent;
end;

procedure CheckEvent;
var
  Releaser: TReleaser;
begin
  Event := TEvent.Create(nil, True, False, '');
  Releaser := TReleaser.Create(False);
  Check('an event with a long wait', Event.WaitFor(LongTimeout), wrSignaled, GetTickCount64, 0);
  Releaser.WaitFor;
  Releaser.Free;
  Event.Free;
end;

procedure CheckMutex;
var
  Contender: TContender;
begin
  Mutex := TMutex.Create;
  Mutex.Acquire;
  Contender := TContender.Create(False);
  while not LastWait do
    Sleep(10);
  Sleep(200);
  Mutex.Release;
  Contender.WaitFor;
  Contender.Free;
  Mutex.Free;
end;

{$ifndef darwin}
procedure CheckSemaphore;
var
  Action: SigActionRec;
  Signaller: TSignaller;
  Releaser: TReleaser;
  Began: QWord;
  Turn: Integer;
begin
  FillChar(Action, SizeOf(Action), 0);
  Action.sa_handler := SigActionHandler(@IgnoreSignal);
  fpSigAction(SIGUSR1, @Action, nil);
  MainThread := GetCurrentThreadId;
  Semaphore := TSemaphore.Create(nil, 0, 1, '');
  Began := GetTickCount64;
  Check('a semaphore without a wait', Semaphore.WaitFor(0), wrTimeout, Began, 0);
  { the end of one of these waits is in the next second of the clock }
  for Turn := 1 to 4 do
  begin
    Began := GetTickCount64;
    Check('a semaphore', Semaphore.WaitFor(300), wrTimeout, Began, 300);
  end;
  Signaller := TSignaller.Create(False);
  Began := GetTickCount64;
  Check('a semaphore with a signal', Semaphore.WaitFor(300), wrTimeout, Began, 300);
  Signaller.WaitFor;
  Signaller.Free;
  Semaphore.Release;
  Began := GetTickCount64;
  Check('a released semaphore', Semaphore.WaitFor(300), wrSignaled, Began, 0);
  Releaser := TReleaser.Create(False);
  Check('a semaphore with a long wait', Semaphore.WaitFor(LongTimeout), wrSignaled, GetTickCount64, 0);
  Releaser.WaitFor;
  Releaser.Free;
  Signaller := TSignaller.Create(False);
  Releaser := TReleaser.Create(False);
  Check('a semaphore without a timeout and with a signal', Semaphore.WaitFor(INFINITE), wrSignaled, GetTickCount64, 0);
  Releaser.WaitFor;
  Releaser.Free;
  Signaller.WaitFor;
  Signaller.Free;
  Semaphore.Free;
end;
{$endif}

begin
  CheckMutex;
  CheckEvent;
  {$ifndef darwin}
  CheckSemaphore;
  {$endif}
  if Failed then
    Halt(1);
  WriteLn('semwait ok');
end.
