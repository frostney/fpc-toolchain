{ smoke-stackwalk.pas: the smoke row <target>:stackwalk (SMOKE_STACKWALK in toolchain.conf). A raise, CaptureBacktrace
  and dump_stack follow the frames of their callers. On a stack that the program made itself, such as a coroutine's,
  the first frame can point to anything, and following it must not crash the program (issue #287). Here a signal
  handler runs on a stack of its own, which has nothing readable on either side, and lets its own frame point to that
  stack's end. The callers up to there must still be found, and errno must stay as it was. Prints "stackwalk ok". }
{$mode objfpc}
program stackwalk;

uses
  baseunix {$ifdef linux}, syscall {$endif};

const
  Size = 1024 * 1024;
  { of the systems' largest pages }
  Guard = 64 * 1024;
  Depth = 20;
  { where a routine keeps its caller's frame }
  Link = {$if defined(cpuriscv) or defined(cpuloongarch64)} -2 {$elseif defined(cpuarm)} -3 {$else} 0 {$endif};

type
  TSignalStack = record
    Start: Pointer;
{$ifdef darwin}
    Size: PtrUInt;
    Flags: LongInt;
{$else}
    Flags: LongInt;
    Size: PtrUInt;
{$endif}
  end;
  TWalk = (wRaise, wCapture, wDump);
  TFailure = class
  end;

{$ifdef darwin}
function sigaltstack(New, Old: Pointer): LongInt; cdecl; external 'c';
{$endif}

var
  Stack: Pointer;
  Calls: LongInt = 0;

{ every routine keeps a frame }
{$push}{$optimization nostackframe}

function Deep(Level: LongInt; Walk: TWalk): LongInt;
var
  Frames: array[0..63] of CodePointer;
  Output: Text;
begin
  Result := 0;
  if Level > 0 then
  begin
    Result := Deep(Level - 1, Walk);
    { not a jump to itself }
    Inc(Calls);
    Exit;
  end;
  case Walk of
    wRaise:
      raise TFailure.Create;
    wCapture:
      Result := CaptureBacktrace(0, 64, @Frames[0]);
    wDump:
    begin
      Assign(Output, '/dev/null');
      Rewrite(Output);
      dump_stack(Output, get_frame);
      Close(Output);
      Result := Depth;
    end;
  end;
end;

function Count(Walk: TWalk): LongInt;
begin
  try
    Result := Deep(Depth, Walk);
  except
    on TFailure do
      Result := RaiseList^.FrameCount;
  end;
end;

procedure Check(const Where: string);
var
  Walk: TWalk;
  Found, Expected: LongInt;
begin
  for Walk := Low(TWalk) to High(TWalk) do
  begin
    fpseterrno(ESysEXDEV);
    Found := Count(Walk);
    Expected := Depth;
    if Walk = wRaise then
      Expected := RaiseMaxFrameCount;
    if Found < Expected then
    begin
      WriteLn('stackwalk FAIL: walk ', Ord(Walk), ' ', Where, ' found ', Found, ' callers');
      Halt(1);
    end;
    if (Walk <> wDump) and (fpgeterrno <> ESysEXDEV) then
    begin
      WriteLn('stackwalk FAIL: walk ', Ord(Walk), ' ', Where, ' set errno to ', fpgeterrno);
      Halt(1);
    end;
  end;
end;

procedure OnSignal(Signal: cint; Info: PSigInfo; Context: PSigContext); cdecl;
var
  Frame: PPointer;
  Saved: Pointer;
begin
  Check('on a stack of the program''s own');
  Frame := PPointer(get_frame) + Link;
  Saved := Frame^;
  Frame^ := Stack + Size;
  Check('to the end of such a stack');
  Frame^ := Saved;
  Calls := -1;
end;

{$pop}

var
  Memory: Pointer;
  SignalStack: TSignalStack;
  Action: SigActionRec;
begin
  { asking the system for memory sets errno on Linux, so let the heap have some }
  Count(wRaise);
  Check('on the program''s stack');
  Memory := fpmmap(nil, Size + 2 * Guard, PROT_NONE, MAP_PRIVATE or MAP_ANONYMOUS, -1, 0);
  Stack := Memory + Guard;
  if (Memory = MAP_FAILED) or (fpmprotect(Stack, Size, PROT_READ or PROT_WRITE) <> 0) then
    Halt(2);
  FillChar(SignalStack, SizeOf(SignalStack), 0);
  SignalStack.Start := Stack;
  SignalStack.Size := Size;
  if {$ifdef darwin} sigaltstack(@SignalStack, nil)
     {$else} do_syscall(syscall_nr_sigaltstack, TSysParam(@SignalStack), 0) {$endif} <> 0 then
    Halt(3);
  FillChar(Action, SizeOf(Action), 0);
  Action.sa_handler := @OnSignal;
  Action.sa_flags := SA_SIGINFO;
  { without SA_ONSTACK, the first call adds the routine that Linux returns from a handler with }
  if fpsigaction(SIGUSR1, @Action, nil) <> 0 then
    Halt(4);
  Action.sa_flags := Action.sa_flags or SA_ONSTACK;
  if (fpsigaction(SIGUSR1, @Action, nil) <> 0) or (fpkill(fpgetpid, SIGUSR1) <> 0) or (Calls <> -1) then
    Halt(5);
  WriteLn('stackwalk ok');
end.
