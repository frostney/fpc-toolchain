{ %OPT=-O2 }
{ smoke-bigframe.pas: the smoke row <target>:bigframe (SMOKE_BIGFRAME in toolchain.conf). On Windows a routine whose
  local variables take a page or more touches the stack's pages one after another before it uses them. A stack
  overflow found there must raise EStackOverflow like any other; it could end the program without a message instead
  (issue #139). Overflows the stacks of 25 threads and of the main one, with frames of 9, 20 and 40 KB and the end of
  the stack at different places in the frame, and checks that the caller's registers survive. Prints "bigframe ok". }
{$mode objfpc}
program bigframe;

uses
  SysUtils;

type
  TRecurse = function(Depth: LongInt): Int64;

const
  Shifts = 8;

var
  Passed: LongInt = 0;

procedure Fail(const Reason: string);
begin
  writeln('bigframe FAIL: ', Reason);
  halt(1);
end;

{ adds the numbers from 1 to Depth; every element of its variable must keep its value over the call }
function Frame9(Depth: LongInt): Int64;
var
  Block: array[0..2299] of LongInt;
  I: LongInt;
begin
  for I := 0 to High(Block) do
    Block[I] := Depth + I;
  Result := Depth;
  if Depth > 1 then
    Result := Result + Frame9(Depth - 1);
  for I := 0 to High(Block) do
    if Block[I] <> Depth + I then
      Fail('a variable of the 9 KB frame changed');
end;

function Frame20(Depth: LongInt): Int64;
var
  Block: array[0..4999] of LongInt;
  I: LongInt;
begin
  for I := 0 to High(Block) do
    Block[I] := Depth + I;
  Result := Depth;
  if Depth > 1 then
    Result := Result + Frame20(Depth - 1);
  for I := 0 to High(Block) do
    if Block[I] <> Depth + I then
      Fail('a variable of the 20 KB frame changed');
end;

function Frame40(Depth: LongInt): Int64;
var
  Block: array[0..9999] of LongInt;
  I: LongInt;
begin
  for I := 0 to High(Block) do
    Block[I] := Depth + I;
  Result := Depth;
  if Depth > 1 then
    Result := Result + Frame40(Depth - 1);
  for I := 0 to High(Block) do
    if Block[I] <> Depth + I then
      Fail('a variable of the 40 KB frame changed');
end;

const
  Frames: array[0..2] of TRecurse = (@Frame9, @Frame20, @Frame40);

procedure Overflow(Recurse: TRecurse);
begin
  try
    Recurse(High(LongInt));
    Fail('the full stack was not reported');
  except
    on EStackOverflow do
      InterlockedIncrement(Passed);
  end;
end;

{ moves the recursion's start by half a kilobyte for every step }
procedure Shift(Steps: LongInt; Recurse: TRecurse);
var
  Pad: array[0..511] of Byte;
begin
  Pad[Steps and 511] := Steps;
  if Steps > 0 then
    Shift(Steps - 1, Recurse)
  else
    Overflow(Recurse);
  if Pad[Steps and 511] <> Steps then
    Fail('a variable changed');
end;

function Work(P: Pointer): PtrInt;
begin
  Shift(PtrUInt(P) div Length(Frames), Frames[PtrUInt(P) mod Length(Frames)]);
  Result := 0;
end;

{ a routine that needs many registers, called once, where less stack is left than it takes }
function Busy(A, B, C, D, E: Int64): Int64;
var
  Block: array[0..9999] of LongInt;
  I: LongInt;
  F, G, H: Int64;
begin
  F := A xor B;
  G := B xor C;
  H := C xor D;
  for I := 0 to High(Block) do
    Block[I] := I + LongInt(E);
  for I := 1 to 20 do
  begin
    A := A + Frame9(2) * B;
    B := B + C * F;
    C := C + D * G;
    D := D + E * H;
    E := E + A;
    F := F xor E;
    G := G + F;
    H := H - G;
  end;
  Result := A + B + C + D + E + F + G + H + Block[A and 8191];
end;

function Descend(Depth: LongInt): Int64;
begin
  if PtrUInt(Sptr) - PtrUInt(StackBottom) > 44 * 1024 then
    Result := Descend(Depth + 1) + Depth
  else
    Result := Busy(Depth, 2, 3, 4, 5);
end;

procedure OverflowOnce;
begin
  try
    Descend(1);
    Fail('the full stack was not reported at the end');
  except
    on EStackOverflow do
      InterlockedIncrement(Passed);
  end;
end;

function Keep(P: Pointer): PtrInt;
var
  A, B, C, D, E, F: PtrInt;
begin
  A := PtrUInt(P) + 1;
  B := A * 3;
  C := B * 5;
  D := C * 7;
  E := D * 11;
  F := E * 13;
  OverflowOnce;
  if (A <> 5) or (B <> 15) or (C <> 75) or (D <> 525) or (E <> 5775) or (F <> 75075) then
    Fail('a register of the caller changed');
  Result := A + B + C + D + E + F;
end;

procedure RunThread(Code: TThreadFunc; P: Pointer);
var
  Id, Handle: TThreadID;
begin
  Handle := BeginThread(Code, P, Id);
  if Handle = TThreadID(0) then
    Fail('no thread');
  WaitForThreadTerminate(Handle, 0);
  CloseThread(Handle);
end;

var
  I: LongInt;

begin
  for I := 0 to High(Frames) do
    if Frames[I](10) <> 55 then
      Fail('a wrong sum');
  for I := 0 to Shifts * Length(Frames) - 1 do
    RunThread(@Work, Pointer(PtrUInt(I)));
  RunThread(@Keep, Pointer(4));
  if Passed <> Shifts * Length(Frames) + 1 then
    Fail('a thread ended without a report');
  Overflow(@Frame20);
  writeln('bigframe ok');
end.
