{ frameinfo.pas: the program of the smoke row <host>:frameinfo (SMOKE_FRAMEINFO in toolchain.conf). Its routines need
  registers, local variables or both, so check.awk can compare the frame information (.debug_frame) with what their
  code does to the stack (issue #194). Prints "frameinfo ok". }
{$mode objfpc}{$h+}
program FrameInfo;

type
  TNumbers = array[0..63] of Int64;

var
  Calls: LongInt = 0;

function Next(A: Int64): Int64;
begin
  Inc(Calls);
  Result := A * 3 + Calls;
end;

function OneRegister(A: Int64): Int64;
begin
  Result := Next(A) + A;
end;

function ManyRegisters(A, B, C, D, E, F: Int64): Int64;
begin
  Result := Next(A) + Next(B) * A;
  Result := Result + Next(C) * B + Next(D) * C + Next(E) * D + Next(F) * E + F;
end;

function Locals(A, B: Int64): Int64;
var
  Numbers: TNumbers;
  I: LongInt;
begin
  for I := 0 to High(Numbers) do
    Numbers[I] := Next(A + I) - B;
  Result := 0;
  for I := 0 to High(Numbers) do
    Result := Result xor Numbers[I] + Next(B);
end;

function EarlyExit(A, B: Int64): Int64;
var
  Numbers: TNumbers;
begin
  if A < B then
    Exit(Next(A));
  FillChar(Numbers, SizeOf(Numbers), Byte(A));
  Result := Next(Numbers[A and 63]) + Next(B) + A;
end;

function OnTheStack(A, B, C, D, E, F, G, H, I: Int64): Int64;
begin
  Result := Next(G) + Next(H) * I + A + B + C + D + E + F;
end;

function CallsWithStack(A, B: Int64): Int64;
begin
  Result := OnTheStack(A, B, A, B, A, B, A, B, Next(A)) + A * B;
end;

function Strings(A: Int64): Int64;
var
  S, T: string;
begin
  Str(A, S);
  T := S + S;
  Result := Length(T) + Next(A);
end;

function Finally_(A: Int64): Int64;
var
  B: Int64;
begin
  B := A;
  try
    B := Next(B);
  finally
    Inc(B, Next(A));
  end;
  Result := B;
end;

function Nested(A, B: Int64): Int64;

  function Inner(C: Int64): Int64;
  begin
    Inc(A, Next(C));
    Result := A + B;
  end;

begin
  Result := Inner(B) + Inner(A) + A;
end;

function FloatingPoint(A, B: Double): Double;
begin
  Result := Next(Trunc(A)) * B + A;
end;

{ ends with a call: with -O4 a jump, without the instruction that aligned the stack }
function LastCall(A, B: Int64): Int64;
begin
  Result := CallsWithStack(B, A + B);
end;

{ i386: a frame pointer that nothing uses }
function OneParameter(A: Int64): Int64;
begin
  Result := A;
end;

var
  Sum: Int64;

begin
  Sum := OneRegister(1) + ManyRegisters(1, 2, 3, 4, 5, 6) + Locals(7, 8) + EarlyExit(9, 10) + EarlyExit(12, 11) +
    CallsWithStack(13, 14) + Strings(15) + Finally_(16) + Nested(17, 18) + Trunc(FloatingPoint(19, 20)) +
    LastCall(21, 22) + OneParameter(23);
  if Sum <> 0 then
    WriteLn('frameinfo ok');
end.
