{ %NEEDLIBC }
{ smoke-hostthread.pas: the smoke row <target>:hostthread (SMOKE_HOSTTHREAD in toolchain.conf). A program counts its
  strings' references without atomic instructions until it starts a thread or calls InitMultiThreading. After that,
  threads that the operating system starts, not the RTL, use thread variables, exceptions, the heap and the standard
  error file, before and after DetachThread (issue #118). Stack checking (-Ct) lets a routine through that needs little
  of the stack, on the main thread and on those (issue #129). Prints "hostthread ok". }
{$mode objfpc}{$H+}
program hostthread;

uses
  {$ifdef unix}cthreads,{$endif}
  SysUtils;

const
  Threads = 8;
  Rounds = 50000;

{$ifdef windows}
type
  THostThread = THandle;
  THostResult = DWord;

function CreateThread(Attributes: Pointer; StackSize: PtrUInt; Start, Data: Pointer; Flags: DWord;
  Id: Pointer): THandle; stdcall; external 'kernel32';
function WaitForSingleObject(Handle: THandle; Milliseconds: DWord): DWord; stdcall; external 'kernel32';
{$else}
type
  THostThread = Pointer;
  THostResult = Pointer;

function pthread_create(Thread, Attributes, Start, Data: Pointer): LongInt; cdecl; external 'c';
function pthread_join(Thread, Result: Pointer): LongInt; cdecl; external 'c';
{$endif}

threadvar
  Own: LongInt;

var
  Shared: string;
  Good: LongInt;

{$push}{$S+}
function Checked(Depth: LongInt): LongInt; noinline;
begin
  Result := Depth;
  if Depth > 0 then
    Result := Result + Checked(Depth - 1);
end;
{$pop}

function Work: Boolean;
var
  I: LongInt;
  Copies: array[0..3] of string;
begin
  Result := False;
  if Checked(10) <> 55 then
    Exit;
  Own := 0;
  for I := 1 to Rounds do
  begin
    Copies[I and 3] := Shared;
    if I and 1023 = 0 then
      Copies[I and 3] := IntToStr(I);
    Inc(Own);
  end;
  try
    raise Exception.Create(IntToStr(Own));
  except
    on E: Exception do
      Result := E.Message = IntToStr(Rounds);
  end;
  Write(StdErr, '');
  Flush(StdErr);
  Result := Result and (IOResult = 0);
end;

function HostThreadMain(Data: Pointer): THostResult; {$ifdef windows}stdcall{$else}cdecl{$endif};
var
  Before, After: Boolean;
begin
  Before := Work;
  DetachThread;
  AttachThread;
  After := Work;
  if Before and After then
    InterlockedIncrement(Good);
  HostThreadMain := THostResult(0);
end;

procedure RunThreads;
var
  I: LongInt;
  Started: array[1..Threads] of THostThread;
begin
  for I := 1 to Threads do
{$ifdef windows}
    Started[I] := CreateThread(nil, 0, @HostThreadMain, nil, 0, nil);
  for I := 1 to Threads do
    WaitForSingleObject(Started[I], High(DWord));
{$else}
    if pthread_create(@Started[I], nil, @HostThreadMain, nil) <> 0 then
      Halt(2);
  for I := 1 to Threads do
    pthread_join(Started[I], nil);
{$endif}
end;

begin
  if IsMultiThread then
  begin
    WriteLn('hostthread FAIL: a program without a second thread is multithreaded');
    Halt(1);
  end;
  if InitMultiThreading or not IsMultiThread or not InitMultiThreading then
  begin
    WriteLn('hostthread FAIL: InitMultiThreading');
    Halt(1);
  end;
  Shared := 'shared ' + IntToStr(Threads);
  if Checked(10) <> 55 then
    Halt(3);
  Own := 7;
  RunThreads;
  if (Good = Threads) and (Own = 7) and (StringRefCount(Shared) = 1) then
    WriteLn('hostthread ok')
  else
  begin
    WriteLn('hostthread FAIL: ', Good, ' of ', Threads, ' threads, ', Own, ', reference count ', StringRefCount(Shared));
    Halt(1);
  end;
end.
