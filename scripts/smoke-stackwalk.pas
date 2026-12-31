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
  TWalk = (wRaise, wCapture, wDump);
  TFailure = class
  end;

{$ifdef darwin}
function sigaltstack(New, Old: Pointer): LongInt; cdecl; external 'c';
{$endif}

var
  Stack: Pointer;
  Calls: LongInt = 0;
  Lines: LongInt;

procedure CountLines(var F: TextRec);
var
  I: SizeInt;
begin
  for I := 0 to F.BufPos - 1 do
    if F.BufPtr^[I] = #10 then
      Inc(Lines);
  F.BufPos := 0;
end;

{ every routine keeps a frame }
{$push}{$optimization nostackframe}

function Deep(Level: LongInt; Walk: TWalk): LongInt;
var
  Frames: array[0..63] of CodePointer;
  Output: Text;
  Handle: THandle;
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
      TextRec(Output).InOutFunc := @CountLines;
      TextRec(Output).FlushFunc := @CountLines;
      { dump_stack writes only a few lines to a device }
      Handle := TextRec(Output).Handle;
      TextRec(Output).Handle := THandle(-1);
      Lines := 0;
      dump_stack(Output, get_frame);
      Result := Lines;
      TextRec(Output).Handle := Handle;
      Close(Output);
    end;
  end;
end;

function Count(Level: LongInt; Walk: TWalk): LongInt;
begin
  try
    Result := Deep(Level, Walk);
  except
    on TFailure do
      Result := RaiseList^.FrameCount;
  end;
end;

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
    Found := Count(Level, Walk);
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

procedure OnSignal(Signal: cint; Info: PSigInfo; Context: PSigContext); cdecl;
var
  Frame: PPointer;
  Saved: Pointer;
begin
  Check('on a stack of the program''s own');
  Frame := PPointer(get_frame) + Link;
  Saved := Frame^;
  { the address after the stack, and the last one in it }
  Frame^ := Stack + Size - Link * SizeOf(Pointer);
  Check('to the end of such a stack');
  Dec(Frame^, SizeOf(Pointer));
  Check('to the last word of such a stack');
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
  Count(0, wRaise);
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
