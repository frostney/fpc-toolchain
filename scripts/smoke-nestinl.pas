{ smoke-nestinl.pas: the smoke row <target>:nestinl (SMOKE_NESTINL in toolchain.conf). A nested inline routine,
  inlined into its parent, reads the parent's parameters passed on the stack where the parent reads them. Until
  patch 0144 of 3.3.1 the inlined code addressed them from sp on aarch64 and mips, which keep them at x29 or fp,
  and read other slots of the frame (fpc-toolchain issue 25). Ten Int64 parameters fill the integer argument
  registers of both, so the ones after them are passed on the stack. Prints "nestinl ok". }
{$mode objfpc}
{$inline on}
{$pointermath on}
program nestinl;

function Outer(A1, A2, A3, A4, A5, A6, A7, A8, A9, A10: Int64; Dest: PInt64; var Count: Int64): Boolean;
var
  Local: Int64;

  procedure Put(W: Int64); inline;
  begin
    Dest[Count] := W;
    Inc(Count);
  end;

begin
  Local := A1 + A2 + A3 + A4 + A5 + A6 + A7 + A8 + A9 + A10;
  Put(Local);
  Put(A10);
  Result := True;
end;

{ two levels: a routine nested in a nested routine, inlined into it, reads the stack-passed parameters of both }
function Outer2(A1, A2, A3, A4, A5, A6, A7, A8, A9, A10: Int64; Dest: PInt64; var Count: Int64): Int64;
var
  Local: Int64;

  function Mid(B1, B2, B3, B4, B5, B6, B7, B8, B9, B10: Int64; MidDest: PInt64): Int64;
  var
    MidLocal: Int64;

    procedure Put(W: Int64); inline;
    begin
      MidDest[Count] := W + B10;
      Dest[Count + 1] := A10 + Local + MidLocal;
      Inc(Count, 2);
    end;

  begin
    MidLocal := B1 + B2 + B3 + B4 + B5 + B6 + B7 + B8 + B9 + B10;
    Put(MidLocal);
    Result := MidLocal;
  end;

begin
  Local := A1;
  Result := Mid(A1, A2, A3, A4, A5, A6, A7, A8, A9, A10, Dest);
end;

var
  Buf: array[0..7] of Int64;
  Count, R: Int64;
begin
  FillChar(Buf, SizeOf(Buf), 0);
  Count := 0;
  if not Outer(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, @Buf[0], Count) then
  begin
    writeln('nestinl FAIL: Outer returned False');
    halt(1);
  end;
  if (Count <> 2) or (Buf[0] <> 55) or (Buf[1] <> 10) then
  begin
    writeln('nestinl FAIL: Outer count ', Count, ', ', Buf[0], ', ', Buf[1], '; expected 2, 55, 10');
    halt(2);
  end;
  R := Outer2(1, 2, 3, 4, 5, 6, 7, 8, 9, 100, @Buf[0], Count);
  if (R <> 145) or (Count <> 4) or (Buf[2] <> 245) or (Buf[3] <> 246) then
  begin
    writeln('nestinl FAIL: Outer2 ', R, ', count ', Count, ', ', Buf[2], ', ', Buf[3], '; expected 145, 4, 245, 246');
    halt(3);
  end;
  writeln('nestinl ok');
end.
