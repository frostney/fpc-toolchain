{ %OPT=-O2 }
{ smoke-aoptbit.pas: the smoke row <target>:aoptbit (SMOKE_AOPTBIT in toolchain.conf), compiled with the options of
  its first line. On AArch64 at -O2 and above, OptPass2Bitwise matches an and/cmp ..., #0 pair directly before a
  non-instruction tai node (such as tai_marker(mark_NoLineInfoStart) at the end of a try block or a procedure with
  managed locals) and passes that node to TAoptBaseCpu.RegModifiedByInstruction, which cast it to taicpu without
  checking p1.typ = ait_instruction (patch 0156, issue 55). Prints "aoptbit ok". }
{$mode objfpc}{$H+}
program aoptbit;

var
  Cleanups: LongInt;
  Hits: LongInt;

procedure TryFinallyEmptyBranch(B: Boolean; X: PtrInt);
begin
  try
    if B and (X = 0) then ;
  finally
    Inc(Cleanups);
  end;
end;

procedure ManagedLocalEmptyBranch(B: Boolean);
var
  S: string;
begin
  S := '';
  if B and (S = '') then ;
end;

procedure TryFinallyWithBody(B: Boolean; X: PtrInt);
begin
  try
    if B and (X = 0) then
      Inc(Hits);
  finally
    Inc(Cleanups);
  end;
end;

function ManagedLocalBitwiseAnd(B: Boolean; const Prefix: string): Boolean;
var
  S: string;
begin
  S := Prefix + '';
  Result := B and (S = 'ok');
end;

var
  Ok: Boolean;
begin
  Ok := True;
  Cleanups := 0;
  Hits := 0;

  TryFinallyEmptyBranch(True, 0);
  TryFinallyEmptyBranch(False, 0);
  TryFinallyEmptyBranch(True, 1);
  if Cleanups <> 3 then
  begin
    WriteLn('aoptbit FAIL: TryFinallyEmptyBranch cleanups=', Cleanups, ', expected 3');
    Ok := False;
  end;

  ManagedLocalEmptyBranch(True);
  ManagedLocalEmptyBranch(False);

  TryFinallyWithBody(True, 0);
  TryFinallyWithBody(False, 0);
  TryFinallyWithBody(True, 1);
  if (Cleanups <> 6) or (Hits <> 1) then
  begin
    WriteLn('aoptbit FAIL: TryFinallyWithBody cleanups=', Cleanups, ' hits=', Hits, ', expected 6 and 1');
    Ok := False;
  end;

  if (not ManagedLocalBitwiseAnd(True, 'ok')) or
     ManagedLocalBitwiseAnd(False, 'ok') or
     ManagedLocalBitwiseAnd(True, 'no') then
  begin
    WriteLn('aoptbit FAIL: ManagedLocalBitwiseAnd gave wrong result');
    Ok := False;
  end;

  if not Ok then
    Halt(1);
  WriteLn('aoptbit ok');
end.
