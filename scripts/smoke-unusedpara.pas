{ %OPT=-O2 }
{ smoke-unusedpara.pas: the smoke row <target>:unusedpara (SMOKE_UNUSEDPARA in toolchain.conf), compiled with the
  options of its first line. From -O2, UNUSEDPARA skips loading the $parentfp of a nested function that never uses
  it, and the caller still released that parameter's register after the call: x0 on AArch64, which then held the
  first part of the function result. On aarch64-darwin, storing a record returned in x0/w1 to a stack slot at an
  offset neither 8-byte aligned nor within stur's reach took x0 for the slot's address and wrote
  "str x0, [x0]" (patch 0162, issue 62). Prints "unusedpara ok". }
{$mode objfpc}
program unusedpara;

type
  TVal = record
    Code: Byte;
    Nullable: Boolean;
    Heap: Integer;
  end;
  TField = record
    T: TVal;
    Storage: Byte;
    Mutable: Boolean;
  end;

procedure Check(const AF: TField);
begin
  if (AF.T.Code <> $7F) or AF.T.Nullable or (AF.T.Heap <> 3) or (AF.Storage <> 0) or not AF.Mutable then
    begin
      WriteLn('unusedpara FAIL: Code=', AF.T.Code, ' Heap=', AF.T.Heap);
      Halt(1);
    end;
end;

procedure Test;
var
  Pad: array[0..100] of Integer;
  N: TVal;

  function F(const AT: TVal; const AMut: Boolean): TField;
  begin
    Result.T := AT;
    Result.Storage := 0;
    Result.Mutable := AMut;
  end;

begin
  Pad[0] := 1;
  N.Code := $7F;
  N.Nullable := False;
  N.Heap := 3;
  Check(F(N, True));
  if Pad[0] = 0 then
    WriteLn(Pad[0]);
end;

begin
  Test;
  WriteLn('unusedpara ok');
end.
