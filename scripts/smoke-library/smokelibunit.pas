unit smokelibunit;

{ The part of smokelib that has an initialization and a finalization. }
{$mode objfpc}{$H+}
interface

type
  TSmokeRecord = record
    A, B, C: Int64;
  end;

{ Uses exceptions, reference counted strings, a thread variable, the heap of the calling thread and a thread of the
  library's own. Returns Count }
function SmokeWork(Count: LongInt): LongInt; cdecl;
{ The library's finalization adds 1 to Counter^ }
procedure SmokeWatchFinalization(Counter: PLongInt); cdecl;

{ Each of the next three is meant as the first call of a thread. They return 1 when all went well }
{ Allocates for the first time inside a try block, and raises an exception there }
function SmokeRaise: LongInt; cdecl;
{ Converts text for the first time, without an allocation before it }
function SmokeConvert: LongInt; cdecl;
{ Returns a record that does not fit into registers: on x86 with its address, which the caller gave }
function SmokeRecord(Value: Int64): TSmokeRecord; cdecl;
{ Writes a line to the standard error file }
function SmokeWriteError: LongInt; cdecl;

{ Copies and drops one string Count times: threads that do it at once must leave its reference count alone }
procedure SmokeShare(Count: LongInt); cdecl;
{ The reference count of that string: 1 when no copy is left and none was miscounted }
function SmokeSharedCount: LongInt; cdecl;
{ Allocates and frees blocks that the calling thread and other threads allocated }
procedure SmokeAllocate(Count: LongInt); cdecl;
{ Leaves Size bytes allocated }
procedure SmokeLeak(Size: LongInt); cdecl;
{ Allocates 1 MB in ten blocks, writes to it and frees it }
procedure SmokeFill; cdecl;
{ Makes a string longer that another thread allocated. Meant as the first call of a thread }
procedure SmokeGrow; cdecl;

{ AttachThread and DetachThread }
procedure SmokeAttach; cdecl;
procedure SmokeDetach; cdecl;
{ Adds 1 to a thread variable and returns it }
function SmokeCount: LongInt; cdecl;

{ Computes with many thread variables, and with ordinary ones for comparison. Returns 1 when the results are equal }
function SmokeUseThreadVars(Value: LongInt): LongInt; cdecl;
{ Changes several thread variables Count times, in branches and an inner loop }
function SmokeLoop(Count: LongInt): LongInt; cdecl;

{ Calls a routine with stack checking, which adds no checks on Windows, until the stack is full. Returns 1 when that is
  reported }
function SmokeOverflow: LongInt; cdecl;
{ The same on a thread that the library starts, with 256 KB of stack }
function SmokeThreadOverflow: LongInt; cdecl;
{ Uses at least Kilobytes of the stack, with stack checking. Returns 1 when that is not reported as an overflow }
function SmokeDescend(Kilobytes: LongInt): LongInt; cdecl;
{ 1 with -Ct }
function SmokeStackChecking: LongInt; cdecl;

{ Calls itself Depth times and then raises an exception (Kind is 0), takes a backtrace (1) or writes one (2). Returns
  how many callers were found, 0 when another exception came, or -1 when errno changed }
function SmokeWalk(Depth, Kind: LongInt): LongInt; cdecl;

implementation

uses
  {$ifdef unix}BaseUnix, cwstring,{$endif}
  SysUtils, Classes, smokethreadvars, smokeplainvars;

const
  SlotCount = 64;

threadvar
  Calls: LongInt;
  Converted: array[0..15] of WideChar;
  Total: Int64;
  Squares: array[0..15] of LongInt;

var
  FinalizationCounter: PLongInt;
  Names: TStringList;
  Shared, Grown: string;
  Slots: array[0..SlotCount - 1] of Pointer;
  PlainVars: TRTLCriticalSection;

function IncOwnCalls(Data: Pointer): PtrInt;
begin
  Inc(Calls);
  Result := Calls;
end;

function SmokeWork(Count: LongInt): LongInt; cdecl;
var
  I, CallsBefore: LongInt;
  Thread: TThreadID;
  List: TStringList;
begin
  Result := 0;
  Inc(Calls);
  CallsBefore := Calls;
  Thread := BeginThread(@IncOwnCalls);
  WaitForThreadTerminate(Thread, 0);
  CloseThread(Thread);
  List := TStringList.Create;
  try
    for I := 1 to Count do
    begin
      List.Add(IntToStr(I) + Names[I mod Names.Count]);
      try
        raise Exception.Create(List[I - 1]);
      except
        on E: Exception do
          if E.Message = List[List.Count - 1] then
            Inc(Result);
      end;
    end;
  finally
    List.Free;
  end;
  if Calls <> CallsBefore then
    Result := -1;
end;

procedure SmokeWatchFinalization(Counter: PLongInt); cdecl;
begin
  FinalizationCounter := Counter;
end;

function SmokeRaise: LongInt; cdecl;
var
  Text: string;
begin
  Result := 0;
  try
    SetLength(Text, 100);
    raise Exception.Create(Text);
  except
    on E: Exception do
      if Length(E.Message) = 100 then
        Result := 1;
  end;
end;

function SmokeConvert: LongInt; cdecl;
const
  Text: array[0..3] of AnsiChar = 'abc'#0;
begin
  Converted[2] := #0;
  Result := Ord((Utf8ToUnicode(Converted, 16, Text, 3) = 4) and (Converted[2] = 'c') and
    (UnicodeString(PAnsiChar(@Text)) = 'abc'));
end;

function SmokeRecord(Value: Int64): TSmokeRecord; cdecl;
var
  Text: AnsiString;
begin
  Text := IntToStr(Value);
  Result.A := Value;
  Result.B := Value + 1;
  Result.C := Length(Text);
end;

function SmokeWriteError: LongInt; cdecl;
begin
  WriteLn(StdErr, 'smoke error ', 1);
  Result := Ord(IOResult = 0);
end;

procedure SmokeShare(Count: LongInt); cdecl;
var
  I: LongInt;
  Copies: array[0..3] of string;
begin
  for I := 1 to Count do
    Copies[I and 3] := Shared;
end;

function SmokeSharedCount: LongInt; cdecl;
begin
  Result := StringRefCount(Shared);
end;

procedure SmokeAllocate(Count: LongInt); cdecl;
var
  I: LongInt;
  Block: Pointer;
begin
  for I := 1 to Count do
  begin
    GetMem(Block, 16 + (I * 37) mod 5000);
    { the block in the slot is another thread's most of the time }
    Block := InterlockedExchange(Slots[I mod SlotCount], Block);
    FreeMem(Block);
  end;
end;

procedure SmokeLeak(Size: LongInt); cdecl;
begin
  FillChar(GetMem(Size)^, Size, 1);
end;

procedure SmokeFill; cdecl;
var
  Blocks: array[0..9] of Pointer;
  I: LongInt;
begin
  for I := 0 to High(Blocks) do
  begin
    GetMem(Blocks[I], 100000);
    FillChar(Blocks[I]^, 100000, I);
  end;
  for I := 0 to High(Blocks) do
    FreeMem(Blocks[I]);
end;

procedure SmokeGrow; cdecl;
begin
  if Length(Grown) > 100000 then
    SetLength(Grown, 3000)
  else
    SetLength(Grown, Length(Grown) + 1000);
end;

procedure SmokeAttach; cdecl;
begin
  AttachThread;
end;

procedure SmokeDetach; cdecl;
begin
  DetachThread;
end;

function SmokeCount: LongInt; cdecl;
begin
  Inc(Calls);
  Result := Calls;
end;

function SmokeUseThreadVars(Value: LongInt): LongInt; cdecl;
var
  Expected: LongInt;
begin
  EnterCriticalSection(PlainVars);
  Expected := smokeplainvars.Run(Value);
  LeaveCriticalSection(PlainVars);
  Result := Ord(smokethreadvars.Run(Value) = Expected);
end;

{ without stack checking, which has a thread variable of its own }
{$push}{$S-}
function SmokeLoop(Count: LongInt): LongInt; cdecl;
var
  I, K: LongInt;
begin
  Total := 0;
  for I := 1 to Count do
  begin
    Squares[I and 15] := I * I;
    if Total < 0 then
    begin
      for K := 0 to I do
        Inc(Calls, LongInt(Total) + K);
      raise Exception.Create('negative');
    end;
    case I and 7 of
      0: Total := Total + Squares[(I * 7) and 15];
      1, 2:
        begin
          K := I;
          while K > 0 do
          begin
            Total := Total + Squares[K and 15] and 63;
            K := K div 3;
          end;
        end;
    else
      Total := Total xor 5;
    end;
    if Total > 1000000 then
      Total := Total - 999999;
  end;
  Result := Total;
end;
{$pop}

{$push}{$S+}
function Descend(Depth: LongInt): LongInt;
var
  Block: array[0..1023] of Byte;
begin
  FillChar(Block, SizeOf(Block), Depth);
  Result := Block[Depth and 1023] and 1;
  if Depth > 1 then
    Result := Result + Descend(Depth - 1);
end;
{$pop}

function SmokeOverflow: LongInt; cdecl;
begin
  Result := 0;
  try
    Descend(High(LongInt));
  except
    on EStackOverflow do
      Result := 1;
  end;
end;

function OverflowOnThread(Data: Pointer): PtrInt;
begin
  { 100 KB are fine, before and after the overflow }
  PLongInt(Data)^ := Ord((SmokeDescend(100) = 1) and (SmokeOverflow = 1) and (SmokeDescend(100) = 1) and
    (SmokeOverflow = 1));
  Result := 0;
end;

function SmokeThreadOverflow: LongInt; cdecl;
var
  Thread, Number: TThreadID;
begin
  Result := 0;
  { on Windows the result is the handle to wait for }
  Thread := BeginThread(@OverflowOnThread, @Result, Number, 256 * 1024);
  WaitForThreadTerminate(Thread, 0);
  CloseThread(Thread);
end;

function SmokeStackChecking: LongInt; cdecl;
begin
  Result := {$ifopt S+}1{$else}0{$endif};
end;

function SmokeDescend(Kilobytes: LongInt): LongInt; cdecl;
begin
  Result := 0;
  try
    Result := Ord(Descend(Kilobytes) = (Kilobytes + 1) div 2);
  except
    on EStackOverflow do
      Result := -1;
  end;
end;

type
  EWalk = class(Exception);

threadvar
  WalkCalls, Lines: LongInt;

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

function WalkDeep(Depth, Kind: LongInt): LongInt;
var
  Frames: array[0..63] of CodePointer;
  Output: Text;
  Handle: THandle;
begin
  Result := 0;
  if Depth > 0 then
  begin
    Result := WalkDeep(Depth - 1, Kind);
    { not a jump to itself }
    Inc(WalkCalls);
    Exit;
  end;
  case Kind of
    0:
      raise EWalk.Create('walk');
    1:
      Result := CaptureBacktrace(0, 64, @Frames[0]);
    2:
    begin
      Assign(Output, {$ifdef unix}'/dev/null'{$else}'NUL'{$endif});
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

function SmokeWalk(Depth, Kind: LongInt): LongInt; cdecl;
begin
{$ifdef unix}
  { asking the system for memory sets errno on Linux, so let the thread's heap have some }
  try
    raise EWalk.Create('walk');
  except
  end;
  fpseterrno(ESysEXDEV);
{$endif}
  try
    Result := WalkDeep(Depth, Kind);
  except
    on EWalk do
      Result := ExceptFrameCount;
    on Exception do
      Exit(0);
  end;
{$ifdef unix}
  if (Kind <> 2) and (fpgeterrno <> ESysEXDEV) then
    Result := -1;
{$endif}
end;

{$pop}

var
  I: LongInt;

initialization
  InitCriticalSection(PlainVars);
  Names := TStringList.Create;
  Names.Add('one');
  Names.Add('two');
  Shared := 'shared by ' + IntToStr(Names.Count) + ' threads or more';

finalization
  for I := 0 to High(Slots) do
    FreeMem(Slots[I]);
  Names.Free;
  DoneCriticalSection(PlainVars);
  if Assigned(FinalizationCounter) then
    Inc(FinalizationCounter^);

end.
