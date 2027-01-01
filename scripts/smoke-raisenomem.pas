{ smoke-raisenomem.pas: the smoke row <target>:raisenomem (SMOKE_RAISENOMEM in toolchain.conf). A raise allocates a
  record of its exception and the backtrace. When there was no memory for them, the program ended with exit code 217
  and no message, although it had a handler. Here each of these allocations is refused, once and from then on, by a
  memory manager that returns nil and by one that raises an exception of its own, and on Linux by the system. Every
  exception must arrive at its handler, also several at once, and later ones have a backtrace again. Prints
  "raisenomem ok". }
{$mode objfpc}{$H+}
{ every routine keeps a frame, for the backtraces }
{$optimization nostackframe}
program raisenomem;

uses
  {$ifdef linux} baseunix, {$endif} sysutils;

const
  { more than one raise asks for }
  Requests = 6;
  { the exceptions that can be in flight on a thread without memory }
  AtOnce = 4;

type
  ETest = class(Exception)
    Number: LongInt;
  end;
  { aRaiseUntraced: as aRaise, and its exception asks for no backtrace }
  TAnswer = (aNil, aRaise, aRaiseUntraced);

var
  Original, Refusing: TMemoryManager;
  Answer: TAnswer;
  Lasting: Boolean;
  { the requests up to the one that is refused; 0: none is }
  Left: LongInt;
  { one more than can be in flight }
  Objects: array[1..AtOnce + 1] of ETest;
  What: string;
  { the callers that an exception has when there is memory; WebAssembly has no backtraces }
  Callers: LongInt;
  { the system unit's limit for a backtrace }
  MaxFrames: LongInt;

procedure HandleError(Code: LongInt); external name 'FPC_HANDLEERROR';

procedure Fail(const Why: string);
begin
  Left := 0;
  WriteLn('FAIL: ', What, ': ', Why);
  Halt(1);
end;

function Refuse: Boolean;
begin
  if Left = 0 then
    Exit(False);
  Result := Left = 1;
  if not Result then
    Dec(Left)
  else
  begin
    if not Lasting then
      Left := 0;
    if Answer = aRaiseUntraced then
      RaiseMaxFrameCount := 0;
    if Answer <> aNil then
      HandleError(203);
  end;
end;

function RefusingGetMem(Size: PtrUInt): Pointer;
begin
  if Refuse then
    Exit(nil);
  Result := Original.GetMem(Size);
end;

function RefusingAllocMem(Size: PtrUInt): Pointer;
begin
  if Refuse then
    Exit(nil);
  Result := Original.AllocMem(Size);
end;

function RefusingReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
begin
  if (Size <> 0) and Refuse then
    Exit(nil);
  Result := Original.ReAllocMem(P, Size);
end;

procedure MakeObjects;
var
  I: LongInt;
begin
  for I := Low(Objects) to High(Objects) do
  begin
    Objects[I] := ETest.Create('test');
    Objects[I].Number := I;
  end;
end;

procedure RaiseObject(Number: LongInt);
begin
  raise Objects[Number];
end;

{ raises the objects from Number to Last, each in the handler of the one before, and counts those that arrive }
function RaiseAll(Number: LongInt; Last: LongInt = AtOnce): LongInt;
var
  Right: Boolean;
begin
  Result := 0;
  if Number > Last then
    Exit;
  try
    try
      RaiseObject(Number);
    finally
      Result := RaiseAll(Number + 1, Last);
    end;
  except
    on E: Exception do
    begin
      { a memory manager's own exception takes the place of ours }
      Right := ((E is ETest) and (ETest(E).Number = Number)) or ((Answer <> aNil) and (E is EOutOfMemory));
      if Right and (ExceptObject = E) then
        Inc(Result);
    end;
  end;
end;

function CountCallers: LongInt;
begin
  Result := -1;
  try
    raise ETest.Create('callers');
  except
    on E: ETest do
      Result := ExceptFrameCount;
  end;
end;

{$ifndef cpuwasm32}
{ outside a raise, the heap has an exception for a request that it cannot meet }
procedure CheckRefusal;
var
  Block: Pointer;
begin
  try
    Block := GetMem(High(PtrInt) - 1024 * 1024);
    if Block = nil then
      Fail('a later request without memory has no exception');
    FreeMem(Block);
  except
    on E: EOutOfMemory do;
  end;
end;
{$endif}

procedure CheckAfter;
var
  Found: LongInt;
begin
  Left := 0;
  RaiseMaxFrameCount := MaxFrames;
{$ifndef cpuwasm32}
  CheckRefusal;
{$endif}
  Found := CountCallers;
  if (Found > 0) <> (Callers > 0) then
    Fail('a later exception has ' + IntToStr(Found) + ' callers');
end;

procedure CheckAll(Request: LongInt);
var
  Arrived: LongInt;
begin
  MakeObjects;
  Left := Request;
  Arrived := RaiseAll(1);
  Left := 0;
  if Arrived <> AtOnce then
    Fail(IntToStr(Arrived) + ' of ' + IntToStr(AtOnce) + ' exceptions arrived');
  CheckAfter;
end;

{ an exception that is raised again by its handler }
procedure CheckReraise;
var
  Arrived: LongInt;
begin
  MakeObjects;
  Arrived := 0;
  Left := 1;
  try
    try
      RaiseObject(1);
    except
      Inc(Arrived);
      raise;
    end;
  except
    on E: Exception do
      Inc(Arrived);
  end;
  Left := 0;
  if Arrived <> 2 then
    Fail('the exception arrived ' + IntToStr(Arrived) + ' times of 2');
  CheckAfter;
end;

procedure CheckManager;
var
  Request, Round: LongInt;
begin
  GetMemoryManager(Original);
  Refusing := Original;
  Refusing.GetMem := @RefusingGetMem;
  Refusing.AllocMem := @RefusingAllocMem;
  Refusing.ReAllocMem := @RefusingReAllocMem;
  SetMemoryManager(Refusing);
  for Answer := Low(TAnswer) to High(TAnswer) do
    for Lasting := False to True do
    begin
      { more than once: the records that were set aside are free again }
      for Round := 1 to 3 do
        for Request := 1 to Requests do
        begin
          WriteStr(What, Answer, ', lasting ', Lasting, ', request ', Request, ', round ', Round);
          CheckAll(Request);
        end;
      WriteStr(What, Answer, ', lasting ', Lasting, ', raised again');
      CheckReraise;
    end;
  SetMemoryManager(Original);
end;

{$ifdef linux}
{ The default memory manager without memory. An emulator does not limit the memory, and the check ends early there. }
procedure CheckSystem;
const
  Most = 64 * 1024 * 1024;
type
  PBlock = ^TBlock;
  TBlock = record
    Next: PBlock;
  end;
var
  Limit: TRLimit;
  Used, Size: PtrUInt;
  Blocks, Block: PBlock;
  Arrived: LongInt;
begin
  What := 'the system refuses memory';
  MakeObjects;
  Answer := aNil;
  if FpGetRLimit(RLIMIT_AS, @Limit) <> 0 then
    Fail('getrlimit');
  Limit.rlim_cur := 1;
  if FpSetRLimit(RLIMIT_AS, @Limit) <> 0 then
    Fail('setrlimit');
  Blocks := nil;
  Used := 0;
  Size := 1024 * 1024;
  ReturnNilIfGrowHeapFails := True;
  while (Size >= 16) and (Used < Most) do
  begin
    Block := GetMem(Size);
    if Block = nil then
      Size := Size div 2
    else
    begin
      Inc(Used, Size);
      Block^.Next := Blocks;
      Blocks := Block;
    end;
  end;
  ReturnNilIfGrowHeapFails := False;
  Arrived := RaiseAll(1);
  while Blocks <> nil do
  begin
    Block := Blocks;
    Blocks := Block^.Next;
    FreeMem(Block);
  end;
  if Arrived <> AtOnce then
    Fail(IntToStr(Arrived) + ' of ' + IntToStr(AtOnce) + ' exceptions arrived');
  CheckAfter;
end;
{$endif}

{ With more exceptions in flight than can be, the program ends with exit code 217, which is right here. }
procedure EndedByRaise;
begin
  Left := 0;
  if ExitCode = 217 then
  begin
    ExitCode := 0;
    WriteLn('raisenomem ok');
  end;
end;

{ on i386-win32 there is no such number, and all exceptions arrive }
procedure CheckTooMany;
var
  Arrived: LongInt;
begin
  What := 'too many exceptions';
  MakeObjects;
  Answer := aRaiseUntraced;
  Lasting := True;
  SetMemoryManager(Refusing);
  AddExitProc(@EndedByRaise);
  Left := 1;
  Arrived := RaiseAll(1, High(Objects));
  Left := 0;
  if Arrived <> High(Objects) then
    Fail(IntToStr(Arrived) + ' of ' + IntToStr(High(Objects)) + ' exceptions arrived');
end;

begin
  MaxFrames := RaiseMaxFrameCount;
  Callers := CountCallers;
{$ifndef cpuwasm32}
  if Callers <= 0 then
    Fail('an exception has no callers');
{$endif}
  CheckManager;
{$ifdef linux}
  CheckSystem;
{$endif}
  CheckTooMany;
  WriteLn('raisenomem ok');
end.
