{ %OPT=-O2 }
{ smoke-noreturn.pas: the smoke row <target>:noreturn (SMOKE_NORETURN in toolchain.conf). A routine declared noreturn
  gives control back to nobody, but an exception may still leave it. On 64-bit Windows it has no epilogue, and Windows
  did not find its caller when the exception came from the routine's end: the program ended without a message (issue
  #140). Lets exceptions leave noreturn routines that save few and many registers, one with a finally block and one
  that ends with a call of another, and checks that the handler runs and that the caller's registers survive. Prints
  "noreturn ok". }
{$mode objfpc}
program noret;

uses
  SysUtils;

const
  Kinds = 5;

var
  Steps: LongInt = 0;
  Finals: LongInt = 0;
  Sums: array[0..7] of Int64;

procedure Fail(const Reason: string);
begin
  writeln('noreturn FAIL: ', Reason);
  halt(1);
end;

procedure Step;
begin
  Inc(Steps);
  if Steps and 3 = 0 then
    raise Exception.Create('step');
end;

procedure Fault;
var
  P: PLongInt;
begin
  Inc(Steps);
  P := nil;
  if Steps and 3 = 0 then
    P^ := Steps;
end;

procedure Few; noreturn;
begin
  while True do
    Step;
end;

procedure FewFault; noreturn;
begin
  while True do
    Fault;
end;

procedure Many(A, B, C, D: Int64); noreturn;
var
  E, F, G, H: Int64;
begin
  E := A * B;
  F := B * C;
  G := C * D;
  H := D * A;
  while True do
  begin
    A := A + E;
    B := B xor F;
    C := C + G;
    D := D xor H;
    Sums[A and 7] := A + B + C + D + E + F + G + H;
    Step;
  end;
end;

procedure Finally_(A: Int64); noreturn;
begin
  try
    while True do
    begin
      A := A * 3;
      Sums[A and 7] := A;
      Step;
    end;
  finally
    Inc(Finals);
  end;
end;

procedure Outer(A, B: Int64); noreturn;
begin
  Sums[A and 7] := A * B;
  Many(A, B, A + B, A - B);
end;

function Caught(Kind: LongInt): Boolean;
begin
  Result := False;
  try
    case Kind of
      0: Few;
      1: FewFault;
      2: Many(Kind, 3, 4, 5);
      3: Finally_(Kind);
      4: Outer(Kind, 7);
    end;
  except
    on Exception do
      Result := True;
  end;
end;

procedure Keep(Start: PtrInt);
var
  A, B, C, D, E, F: PtrInt;
  Kind: LongInt;
begin
  A := Start;
  B := A * 3;
  C := B * 5;
  D := C * 7;
  E := D * 11;
  F := E * 13;
  for Kind := 0 to Kinds - 1 do
  begin
    if not Caught(Kind) then
      Fail('no exception');
    if (A <> Start) or (B <> A * 3) or (C <> B * 5) or (D <> C * 7) or (E <> D * 11) or (F <> E * 13) then
      Fail('a register of the caller changed');
  end;
end;

begin
  Keep(ParamCount + 5);
  if Finals <> 1 then
    Fail('the finally block did not run once');
  writeln('noreturn ok');
end.
