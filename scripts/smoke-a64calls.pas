{ %OPT=-O2 }
{ smoke-a64calls.pas: the smoke row <target>:a64calls (SMOKE_A64CALLS in toolchain.conf), compiled with the options
  of its first line. On AArch64 Windows a leaf routine that saves registers set the stack pointer to its caller's
  frame pointer when it returned, so the caller's next calls wrote over its variables (patch 0224, issue #132). On
  AArch64 Windows and Linux a safecall function took the address of its result in x8, while a caller in another
  language passes it as the last parameter (patch 0225, issue #133). Prints "a64calls ok". }
{$mode objfpc}
program a64calls;

type
  TValues = array[0..19] of longint;

  TTest = class
    FBase: longint;
    function GetInt(A: longint): longint; safecall;
    function GetBig(A, B, C, D, E, F, G, H: int64): int64; safecall;
  end;

  { the same functions as a C program declares them }
  TGetInt = function(Self: pointer; A: longint; out R: longint): HResult; {$ifdef windows}stdcall{$else}cdecl{$endif};
  TGetBig = function(Self: pointer; A, B, C, D, E, F, G, H: int64; out R: int64): HResult;
    {$ifdef windows}stdcall{$else}cdecl{$endif};

function TTest.GetInt(A: longint): longint; safecall;
begin
  Result := FBase + A;
end;

function TTest.GetBig(A, B, C, D, E, F, G, H: int64): int64; safecall;
begin
  Result := FBase + A + B + C + D + E + F + G + H;
end;

{ more values at the same time than there are registers a leaf may use freely }
function Pressure(const P: TValues): longint; noinline;
var
  A, B, C, D, E, F, G, H, I, J, K, L, M, N, O, Q, R, S, T, U: longint;
begin
  A := P[0]; B := P[1]; C := P[2]; D := P[3]; E := P[4]; F := P[5]; G := P[6];
  H := P[7]; I := P[8]; J := P[9]; K := P[10]; L := P[11]; M := P[12]; N := P[13];
  O := P[14]; Q := P[15]; R := P[16]; S := P[17]; T := P[18]; U := P[19];
  Result := A * U + B * T + C * S + D * R + E * Q + F * O + G * N + H * M + I * L + J * K;
  Result := Result + (A xor K) + (B xor L) + (C xor M) + (D xor N) + (E xor O) + (F xor Q) +
    (G xor R) + (H xor S) + (I xor T) + (J xor U);
end;

procedure Fill(var P: array of longint; Value: longint); noinline;
var
  Own: array[0..31] of longint;
  I: longint;
begin
  for I := 0 to high(Own) do
    Own[I] := Value;
  for I := 0 to high(P) do
    P[I] := Own[I and 31];
end;

function Caller(Seed: longint): longint; noinline;
var
  Before, After: array[0..63] of longint;
  P: TValues;
  I: longint;
begin
  Fill(Before, Seed);
  for I := 0 to high(P) do
    P[I] := I + Seed;
  Result := Pressure(P);
  Fill(After, -Seed);
  for I := 0 to high(Before) do
    if (Before[I] <> Seed) or (After[I] <> -Seed) then
      begin
        writeln('a64calls FAIL: a leaf routine moved its caller''s stack');
        halt(1);
      end;
end;

var
  Expected, I: longint;
  Big: int64;
  Test: TTest;

begin
  { P[I] = I + 1: ten products and ten exclusive ors }
  Expected := 0;
  for I := 0 to 9 do
    Expected := Expected + (I + 1) * (20 - I) + ((I + 1) xor (I + 11));
  for I := 1 to 3 do
    if Caller(1) <> Expected then
      begin
        writeln('a64calls FAIL: a wrong sum');
        halt(1);
      end;
  Test := TTest.Create;
  Test.FBase := 100;
  if (TGetInt(@TTest.GetInt)(Test, 5, I) <> 0) or (I <> 105) or (Test.GetInt(6) <> 106) or
     (TGetBig(@TTest.GetBig)(Test, 1, 2, 3, 4, 5, 6, 7, 8, Big) <> 0) or (Big <> 136) then
    begin
      writeln('a64calls FAIL: a safecall function''s result');
      halt(1);
    end;
  Test.Free;
  writeln('a64calls ok');
end.
