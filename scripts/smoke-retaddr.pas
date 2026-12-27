{ smoke-retaddr.pas: the smoke row <target>:retaddr (SMOKE_RETADDR in toolchain.conf). A C function whose result does
  not fit into registers gets the address of the memory for it from its caller, and returns that address: in rax on
  x86_64, in eax on i386, in $2 on MIPS, in %o0 on 32-bit SPARC and in a0 and d0 on m68k (issue #157). Routines with a
  C calling convention left another value there, and a caller built with Microsoft's compiler, which reads the result
  through that register, crashed (issue #155). Calls routines of each convention that write their result in different
  ways, compiled without optimization and with -O1 to -O4 (smoke-retaddr/), and compares the returned address. Prints
  "retaddr ok". }
{$mode objfpc}
{$if defined(windows) and defined(cpux86_64)}{$define CALLBACK}{$endif}
program retaddr;

uses
  {$ifdef CALLBACK}TypInfo, Rtti,{$endif}
  RetAddrOff, RetAddr1, RetAddr2, RetAddr3, RetAddr4;

{$ifdef CALLBACK}
type
  TBig = record
    A, B, C: Int64;
  end;
  TBigCall = function(Address: Pointer; X: Int64): Pointer; cdecl;

procedure Answer(const Args: specialize TArray<Pointer>; Return: Pointer; Context: Pointer);
begin
  TBig(Return^).A := PInt64(Args[0])^;
end;

{ a routine that the Rtti unit makes at run time, with its result among the parameters as TVirtualInterface and
  TMethodImplementation list it }
function CheckCallback: LongInt;
var
  Parameters: array[0..1] of TFunctionCallParameterInfo;
  Made: TFunctionCallCallback;
  Buffer: TBig;
  Returned: Pointer;
begin
  Parameters[0] := Default(TFunctionCallParameterInfo);
  Parameters[0].ParamType := TypeInfo(TBig);
  Parameters[0].ParamFlags := [pfVar, pfHidden, pfResult];
  Parameters[1] := Default(TFunctionCallParameterInfo);
  Parameters[1].ParamType := TypeInfo(Int64);
  Made := CreateCallbackProc(@Answer, ccCdecl, Parameters, nil, [fcfStatic], nil);
  Returned := TBigCall(Made.CodeAddress)(@Buffer, 5);
  Made.Free;
  Result := Ord((Returned <> @Buffer) or (Buffer.A <> 5));
  if Result <> 0 then
    WriteLn('a callback: gave ', HexStr(@Buffer), ', got ', HexStr(Returned), ', first field ', Buffer.A);
end;
{$endif}

var
  Failures: LongInt = 0;

begin
{$ifdef CALLBACK}
  Inc(Failures, CheckCallback);
{$endif}
  Inc(Failures, RetAddrOff.Check('without optimization'));
  Inc(Failures, RetAddr1.Check('at -O1'));
  Inc(Failures, RetAddr2.Check('at -O2'));
  Inc(Failures, RetAddr3.Check('at -O3'));
  Inc(Failures, RetAddr4.Check('at -O4'));
  if Failures <> 0 then
  begin
    WriteLn('retaddr: ', Failures, ' wrong');
    Halt(1);
  end;
  WriteLn('retaddr ok');
end.
