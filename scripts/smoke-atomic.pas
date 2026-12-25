{ %NEEDLIBC }
{ smoke-atomic.pas: the smoke row <target>:atomic (SMOKE_ATOMIC in toolchain.conf). The results of the atomic functions,
  and that each of them is a full memory barrier, a compare-exchange that finds another value included: two threads hand
  data over with them and set flags around them (issue #131). x86 processors pass the second part whatever the compiler
  does. Prints "atomic ok". }
{$mode objfpc}
program atomic;

uses
  {$ifdef unix}cthreads,{$endif}
  SysUtils;

const
  Lines = 1024;
  Rounds = 1000;
  Much = 1 shl 30;
{$ifdef cpu64}
  Kinds = 12;
{$else}
  Kinds = 6;
{$endif}

type
  { one value per cache line, or most accesses would hit in the same one }
  TLine = record
    case boolean of
      false: (V: longint);
      true: (Q: int64; Pad: array[0..61] of longint);
  end;
  TLines = array[0..Lines - 1] of TLine;

var
  Data, Flag, First, Second, FirstOwn, SecondOwn: TLines;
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

{ One of the atomic functions on Line, which holds 0. All but the
  compare-exchanges that fail, 5 and 11, leave another value there }
procedure Change(Kind: longint; var Line: TLine);
begin
  case Kind of
    0: InterlockedExchange(Line.V, 1);
    1: InterlockedIncrement(Line.V);
    2: InterlockedDecrement(Line.V);
    3: InterlockedExchangeAdd(Line.V, 1);
    4: InterlockedCompareExchange(Line.V, 1, 0);
    5: InterlockedCompareExchange(Line.V, 1, 2);
{$ifdef cpu64}
    6: InterlockedExchange64(Line.Q, 1);
    7: InterlockedIncrement64(Line.Q);
    8: InterlockedDecrement64(Line.Q);
    9: InterlockedExchangeAdd64(Line.Q, 1);
    10: InterlockedCompareExchange64(Line.Q, 1, 0);
    11: InterlockedCompareExchange64(Line.Q, 1, 2);
{$endif}
  end;
end;

{ Whether the other thread has changed Line with Change }
function Changed(Kind: longint; var Line: TLine): boolean;
begin
{$ifdef cpu64}
  if Kind >= 6 then
    Changed := InterlockedExchangeAdd64(Line.Q, 0) <> 0
  else
{$endif}
    Changed := InterlockedExchangeAdd(Line.V, 0) <> 0;
end;

{ One of the atomic functions on Line. Returns whether the other thread has
  added Much to it }
function SeesMuch(Kind: longint; var Line: TLine): boolean;
begin
  SeesMuch := false;
  case Kind of
    0: SeesMuch := InterlockedExchange(Line.V, 0) = Much;
    1: SeesMuch := InterlockedIncrement(Line.V) > Much div 2;
    2: SeesMuch := InterlockedDecrement(Line.V) > Much div 2;
    3: SeesMuch := InterlockedExchangeAdd(Line.V, 1) > Much div 2;
    4: SeesMuch := InterlockedCompareExchange(Line.V, 1, Much) = Much;
    5: SeesMuch := InterlockedCompareExchange(Line.V, 0, 0) = Much;
{$ifdef cpu64}
    6: SeesMuch := InterlockedExchange64(Line.Q, 0) = Much;
    7: SeesMuch := InterlockedIncrement64(Line.Q) > Much div 2;
    8: SeesMuch := InterlockedDecrement64(Line.Q) > Much div 2;
    9: SeesMuch := InterlockedExchangeAdd64(Line.Q, 1) > Much div 2;
    10: SeesMuch := InterlockedCompareExchange64(Line.Q, 1, Much) = Much;
    11: SeesMuch := InterlockedCompareExchange64(Line.Q, 0, 0) = Much;
{$endif}
  end;
end;

procedure WaitABit(var Tries: longint);
begin
  inc(Tries);
  if Tries > 10000 then
    ThreadSwitch;
end;

{ wait until both threads are here, for the Step-th time }
procedure Meet(Step: longint);
var
  Tries: longint;
begin
  InterlockedIncrement(Arrived);
  Tries := 0;
  while InterlockedExchangeAdd(Arrived, 0) < 2 * Step do
    WaitABit(Tries);
end;

{ The processor may not let a thread read the other's flag before the other
  sees its own: at least one of the two sees what the other set }
procedure SetAndLook(Kind, Round: longint; var Mine, Theirs, Own: TLines; var Saw: array of longint);
var
  I: longint;
begin
  for I := 0 to Lines - 1 do
    begin
      Mine[I].V := Round;
      Change(Kind, Own[I]);
      Saw[I] := Theirs[I].V;
    end;
end;

function Other(Parameter: pointer): ptrint;
var
  Round, Kind, I, Tries: longint;
  Seen: boolean;
begin
  for Round := 1 to Rounds do
    begin
      Kind := Round mod Kinds;
      Meet(3 * Round - 2);
      for I := 0 to Lines - 1 do
        begin
          Tries := 0;
          repeat
            if odd(Round div Kinds) then
              Seen := SeesMuch(Kind, Flag[I])
            else
              Seen := Changed(Kind, Flag[I]);
            WaitABit(Tries);
          until Seen;
          if Data[I].V <> Round then
            inc(Early);
        end;
      Meet(3 * Round - 1);
      SetAndLook(Round mod Kinds, Round, Second, First, SecondOwn, SecondSaw);
      Meet(3 * Round);
    end;
  Other := 0;
end;

var
  Round, Kind, I: longint;
  Thread: TThreadID;

begin
  CheckResults;
  Thread := BeginThread(@Other);
  for Round := 1 to Rounds do
    begin
      { the other thread is not using these now }
      fillchar(Flag, sizeof(Flag), 0);
      fillchar(FirstOwn, sizeof(FirstOwn), 0);
      fillchar(SecondOwn, sizeof(SecondOwn), 0);
      { what this thread wrote before an atomic operation is there for the
        thread that sees the operation's value. Each function takes the side of
        this thread in some rounds, and the other side in others }
      Kind := Round mod Kinds;
      Meet(3 * Round - 2);
      for I := 0 to Lines - 1 do
        begin
          Data[I].V := Round;
          if not odd(Round div Kinds) then
            { a compare-exchange that fails changes nothing: take the other }
            Change(Kind - ord(Kind mod 6 = 5), Flag[I])
{$ifdef cpu64}
          else if Kind >= 6 then
            InterlockedExchangeAdd64(Flag[I].Q, Much)
{$endif}
          else
            InterlockedExchangeAdd(Flag[I].V, Much);
        end;
      Meet(3 * Round - 1);
      SetAndLook(Round mod Kinds, Round, First, Second, FirstOwn, FirstSaw);
      Meet(3 * Round);
      for I := 0 to Lines - 1 do
        if (FirstSaw[I] <> Round) and (SecondSaw[I] <> Round) then
          inc(Missed);
    end;
  WaitForThreadTerminate(Thread, 0);
  if Early + Missed + Wrong <> 0 then
    begin
      writeln('atomic FAIL: ', Wrong, ' wrong results, ', Early, ' values seen before the data written ahead of them, ',
        Missed, ' times neither thread saw the other''s flag');
      halt(1);
    end;
  writeln('atomic ok');
end.
