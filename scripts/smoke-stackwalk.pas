{ smoke-stackwalk.pas: the smoke row <target>:stackwalk (SMOKE_STACKWALK in toolchain.conf). A raise, CaptureBacktrace
  and dump_stack follow the frames of their callers. On a stack that the program made itself, such as a coroutine's,
  the first frame can point to anything, and following it must not crash the program (issue #287). Here a signal
  handler runs on a stack of its own, which has nothing readable on either side, and lets its own frame point to that
  stack's end. The callers up to there must still be found, and errno must stay as it was. A raise records only the
  first 16 callers, so one with fewer goes to the end too. Prints "stackwalk ok". }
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

{$ifdef darwin}
function sigaltstack(New, Old: Pointer): LongInt; cdecl; external 'c';
{$endif}

var
  Stack: Pointer;
  Handled: Boolean = False;

{$I smoke-library/smokewalk.inc}

{ every routine keeps a frame }
{$push}{$optimization nostackframe}

procedure Check(const Where: string);
var
  Walk: TWalk;
  Times, Level, Found, Expected: LongInt;
begin
  for Walk := Low(TWalk) to High(TWalk) do
  for Times := 0 to 1 do
  begin
    Level := Times * Depth;
    fpseterrno(ESysEXDEV);
    Found := WalkCount(Level, Walk);
    Expected := Level + 1;
    if (Walk = wRaise) and (Expected > RaiseMaxFrameCount) then
      Expected := RaiseMaxFrameCount;
    if Found < Expected then
    begin
      WriteLn('stackwalk FAIL: walk ', Ord(Walk), ' of ', Level, ' calls ', Where, ' found ', Found, ' callers');
      Halt(1);
    end;
    if (Walk <> wDump) and (fpgeterrno <> ESysEXDEV) then
    begin
      WriteLn('stackwalk FAIL: walk ', Ord(Walk), ' ', Where, ' set errno to ', fpgeterrno);
      Halt(1);
    end;
  end;
end;

{ checks with a frame here that points to another address }
procedure CheckBent(Place: Pointer; const Where: string);
var
  Frame: PPointer;
  Saved: Pointer;
begin
  Frame := PPointer(get_frame) + Link;
  Saved := Frame^;
  Frame^ := Place;
  Check(Where);
  Frame^ := Saved;
end;

procedure OnSignal(Signal: cint; Info: PSigInfo; Context: PSigContext); cdecl;
begin
  Check('on a stack of the program''s own');
  { the address after the stack, and the last one in it }
  CheckBent(Stack + Size - Link * SizeOf(Pointer), 'to the end of such a stack');
  CheckBent(Stack + Size - (Link + 1) * SizeOf(Pointer), 'to the last word of such a stack');
  Handled := True;
end;

{$pop}

var
  Memory: Pointer;
  SignalStack: TSignalStack;
  Action: SigActionRec;
begin
  { asking the system for memory sets errno on Linux, so let the heap have some }
  WalkCount(0, wRaise);
  Check('on the program''s stack');
  Memory := fpmmap(nil, Size + 2 * Guard, PROT_NONE, MAP_PRIVATE or MAP_ANONYMOUS, -1, 0);
  Stack := Memory + Guard;
  if (Memory = MAP_FAILED) or (fpmprotect(Stack, Size, PROT_READ or PROT_WRITE) <> 0) then
    Halt(2);
  CheckBent(Memory, 'with a frame that points to unreadable memory');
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
  if (fpsigaction(SIGUSR1, @Action, nil) <> 0) or (fpkill(fpgetpid, SIGUSR1) <> 0) or not Handled then
    Halt(5);
  WriteLn('stackwalk ok');
end.
