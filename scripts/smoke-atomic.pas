{ %NEEDLIBC }
{ smoke-atomic.pas: the smoke row <target>:atomic (SMOKE_ATOMIC in toolchain.conf). The results of the atomic functions,
  and that each is a full memory barrier: two threads pass values through InterlockedExchange (issue #131). Prints
  "atomic ok". }
{$mode objfpc}
program atomic;

uses
  {$ifdef unix}cthreads,{$endif}
  SysUtils;

const
  Lines = 1024;
  Rounds = 1000;

type
  { one value per cache line, or most accesses would hit in the same one }
  TLine = record
    V: longint;
    Pad: array[0..62] of longint;
  end;
  TLines = array[0..Lines - 1] of TLine;

var
  Data, Flag, First, Second: TLines;
  FirstSaw, SecondSaw: array[0..Lines - 1] of longint;
  Arrived, Early, Missed, Wrong: longint;

procedure Check(OK: boolean; Number: longint);
begin
  if OK then
    exit;
  writeln('atomic function, case ', Number, ', is wrong');
  inc(Wrong);
end;

procedure CheckResults;
var
  L, R: longint;
{$ifdef cpu64}
  Q, S: int64;
{$endif}
begin
  L := 5;
  R := InterlockedIncrement(L);
  Check((R = 6) and (L = 6), 1);
  R := InterlockedDecrement(L);
  Check((R = 5) and (L = 5), 2);
  R := InterlockedExchange(L, -7);
  Check((R = 5) and (L = -7), 3);
  R := InterlockedExchangeAdd(L, 10);
  Check((R = -7) and (L = 3), 4);
  R := InterlockedCompareExchange(L, -1, 3);
  Check((R = 3) and (L = -1), 5);
  R := InterlockedCompareExchange(L, 1, 3);
  Check((R = -1) and (L = -1), 6);
  R := InterlockedCompareExchange(L, 4, -1);
  Check((R = -1) and (L = 4), 7);
{$ifdef cpu64}
  Q := $100000005;
  S := InterlockedIncrement64(Q);
  Check((S = $100000006) and (Q = $100000006), 11);
  S := InterlockedDecrement64(Q);
  Check((S = $100000005) and (Q = $100000005), 12);
  S := InterlockedExchange64(Q, -7);
  Check((S = $100000005) and (Q = -7), 13);
  S := InterlockedExchangeAdd64(Q, $100000000);
  Check((S = -7) and (Q = $FFFFFFF9), 14);
  S := InterlockedCompareExchange64(Q, 9, $FFFFFFF9);
  Check((S = $FFFFFFF9) and (Q = 9), 15);
  S := InterlockedCompareExchange64(Q, 1, $FFFFFFF9);
  Check((S = 9) and (Q = 9), 16);
{$endif}
end;

{ wait until both threads are here, for the Step-th time }
procedure Meet(Step: longint);
var
  Tries: longint;
begin
  InterlockedIncrement(Arrived);
  Tries := 0;
  while InterlockedExchangeAdd(Arrived, 0) < 2 * Step do
    begin
      inc(Tries);
      if Tries > 10000 then
        ThreadSwitch;
    end;
end;

function Other(Parameter: pointer): ptrint;
var
  Round, I, Value: longint;
begin
  for Round := 1 to Rounds do
    begin
      Meet(3 * Round - 2);
      for I := 0 to Lines - 1 do
        begin
          Value := InterlockedExchange(Flag[I].V, 0);
          if (Value <> 0) and (Data[I].V < Value) then
            inc(Early);
        end;
      Meet(3 * Round - 1);
      for I := 0 to Lines - 1 do
        begin
          InterlockedExchange(Second[I].V, Round);
          SecondSaw[I] := First[I].V;
        end;
      Meet(3 * Round);
    end;
  Other := 0;
end;

var
  Round, I: longint;
  Thread: TThreadID;

begin
  CheckResults;
  Thread := BeginThread(@Other);
  for Round := 1 to Rounds do
    begin
      { what this thread wrote before an atomic operation is there for the
        thread that sees the operation's value }
      Meet(3 * Round - 2);
      for I := 0 to Lines - 1 do
        begin
          Data[I].V := Round;
          InterlockedExchange(Flag[I].V, Round);
        end;
      { two threads that each set their own value and then read the other's:
        at least one of them sees what the other set }
      Meet(3 * Round - 1);
      for I := 0 to Lines - 1 do
        begin
          InterlockedExchange(First[I].V, Round);
          FirstSaw[I] := Second[I].V;
        end;
      Meet(3 * Round);
      for I := 0 to Lines - 1 do
        if (FirstSaw[I] <> Round) and (SecondSaw[I] <> Round) then
          inc(Missed);
    end;
  WaitForThreadTerminate(Thread, 0);
  if Early + Missed + Wrong <> 0 then
    begin
      writeln('atomic FAIL: ', Early, ' values seen before the data written ahead of them, ', Missed,
        ' times neither thread saw the other''s value');
      halt(1);
    end;
  writeln('atomic ok');
end.
