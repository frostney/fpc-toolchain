{ thumbcall.pas: a part of the smoke row arm-linux:thumb1 (SMOKE_THUMB1 in toolchain.conf). Thumb code calls through a
  pointer and returns, and the ARM code of the run time library calls it back, on processors before Thumb-2. ARMv4T has
  no BLX, and only BX changes between Thumb and ARM code there (patches 0373 and 0376, issue #259). Prints "thumbcall
  ok", or what went wrong and exits with 1. }
{$mode objfpc}
program thumbcall;

uses
  SysUtils, Classes, SysCall, BaseUnix;

type
  TOperation = function(A, B: LongInt): LongInt;
  TBase = class
    function Value(N: LongInt): LongInt; virtual;
  end;
  TDerived = class(TBase)
    function Value(N: LongInt): LongInt; override;
  end;
  TAction = function(N: LongInt): LongInt of object;

var
  Bad: LongInt = 0;

procedure Check(const What: ShortString; Got, Want: LongInt);
begin
  if Got <> Want then
  begin
    WriteLn(What, ' gives ', Got, ', not ', Want);
    Inc(Bad);
  end;
end;

function TBase.Value(N: LongInt): LongInt;
begin
  Result := N;
end;

function TDerived.Value(N: LongInt): LongInt;
begin
  Result := inherited Value(N) * 3;
end;

function Add(A, B: LongInt): LongInt;
begin
  Result := A + B;
end;

function Subtract(A, B: LongInt): LongInt;
begin
  Result := A - B;
end;

function Apply(Operation: TOperation; A, B: LongInt): LongInt; noinline;
begin
  Result := Operation(A, B) * 2;
end;

function Run(Action: TAction; N: LongInt): LongInt; noinline;
begin
  Result := Action(N) + 1;
end;

{ the run time library calls it }
function Compare(A, B: Pointer): Integer;
begin
  Result := PtrInt(A) - PtrInt(B);
end;

function Raises(N: LongInt): LongInt; noinline;
begin
  Result := 0;
  try
    try
      if N > 0 then
        raise Exception.Create('x');
    finally
      Result := Result + 1;
    end;
  except
    on E: Exception do
      Result := Result + 10 * Length(E.Message);
  end;
end;

var
  Item: TBase;
  List: TFPList;
  I: LongInt;
begin
  Check('a call through a pointer', Apply(@Add, 5, 3), 16);
  Check('another one', Apply(@Subtract, 5, 3), 4);
  Item := TDerived.Create;
  Check('a virtual method', Item.Value(7), 21);
  Check('a method pointer', Run(@Item.Value, 7), 22);
  Item.Free;
  List := TFPList.Create;
  for I := 1 to 9 do
    List.Add(Pointer(PtrInt((I * 7) mod 10)));
  List.Sort(@Compare);
  for I := 1 to 9 do
    Check('the sorted list', PtrInt(List[I - 1]), I);
  List.Free;
  Check('an exception', Raises(1), 11);
  Check('no exception', Raises(0), 1);
  Check('a system call', do_syscall(syscall_nr_getpid), fpGetPid);
  Check('a system call that fails', do_syscall(syscall_nr_close, -1), -1);
  Check('a conversion', StrToInt(Format('%d%s', [4, UpperCase('2')])), 42);
  if Bad <> 0 then
    Halt(1);
  WriteLn('thumbcall ok');
end.
