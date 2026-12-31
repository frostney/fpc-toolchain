{ %OPT=-O2 }
{ smoke-toarray.pas: the smoke row <target>:toarray (SMOKE_TOARRAY in toolchain.conf). When a collection of
  Generics.Collections could not make its enumerator, ToArray freed an enumerator that it never had, and crashed with an
  access violation in place of the exception (patch 0408, 3.2.4's patch 0056, issue #268). Here a collection raises an
  exception, and the memory manager refuses each allocation of ToArray in turn. Prints "toarray ok", or what came and
  exits with 1. }
{$mode delphi}
program toarray;

uses
  SysUtils, Generics.Collections;

type
  ENoEnumerator = class(Exception);

  TNoEnumerator = class(TEnumerable<Integer>)
  protected
    function DoGetEnumerator: TEnumerator<Integer>; override;
  public
    function ToArrayOf(ACount: SizeInt): TArray<Integer>;
  end;

  TMakeArray = procedure;

var
  Failed: Boolean = False;
  Old, Refusing: TMemoryManager;
  Left: Integer = 0;          { this allocation from now is refused; 0: none }
  Refused: Boolean;
  Source: TNoEnumerator;
  Open_: TDictionary<Integer, Integer>;
  Cuckoo: TCuckooD4<Integer, Integer>;

{ leaves something other than nil where the next routine has its variables }
procedure FillStack;
var
  Filler: array[0..4095] of Byte;
begin
  FillChar(Filler, SizeOf(Filler), $11);
end;

function TNoEnumerator.DoGetEnumerator: TEnumerator<Integer>;
begin
  Result := nil;
  raise ENoEnumerator.Create('no enumerator');
end;

function TNoEnumerator.ToArrayOf(ACount: SizeInt): TArray<Integer>;
begin
  FillStack;
  Result := ToArrayImpl(ACount);
end;

{ raises like the heap does; what the exception needs is there, since Left is 0 by then }
procedure RefuseNow;
begin
  if Left = 0 then
    Exit;
  Dec(Left);
  if Left > 0 then
    Exit;
  Refused := True;
  raise EOutOfMemory.Create('refused');
end;

function RefusingGetMem(Size: PtrUInt): Pointer;
begin
  RefuseNow;
  Result := Old.GetMem(Size);
end;

function RefusingAllocMem(Size: PtrUInt): Pointer;
begin
  RefuseNow;
  Result := Old.AllocMem(Size);
end;

procedure Raises(const AName: string; AMake: TMakeArray; AExpected: ExceptClass);
var
  Got: string;
begin
  Got := 'nothing';
  try
    FillStack;
    AMake;
  except
    on E: Exception do
      Got := E.ClassName;
  end;
  if Got = AExpected.ClassName then
    Exit;
  WriteLn(AName, ' raises ', Got);
  Failed := True;
end;

{ every allocation of AMake is refused once; AMake must need at least two, its array and its enumerator }
procedure Refuse(const AName: string; AMake: TMakeArray);
var
  At, Count: Integer;
  Got: string;
begin
  At := 1;
  Count := 0;
  repeat
    Got := '';
    Refused := False;
    FillStack;
    Left := At;
    try
      AMake;
    except
      on E: Exception do
        Got := E.ClassName;
    end;
    Left := 0;
    if Refused then
    begin
      Inc(Count);
      if Got <> 'EOutOfMemory' then
      begin
        WriteLn(AName, ' without its allocation ', At, ' raises "', Got, '"');
        Failed := True;
      end;
    end;
    Inc(At);
  until not Refused;
  if Count < 2 then
  begin
    WriteLn(AName, ' made ', Count, ' allocations');
    Failed := True;
  end;
end;

procedure SourceToArray; begin Source.ToArray; end;
procedure SourceToArrayOf; begin Source.ToArrayOf(2); end;
procedure OpenKeys; begin Open_.Keys.ToArray; end;
procedure OpenPtr; begin Open_.Ptr.ToArray; end;
procedure CuckooValues; begin Cuckoo.Values.ToArray; end;
procedure CuckooPtr; begin Cuckoo.Ptr.ToArray; end;

begin
  Source := TNoEnumerator.Create;
  Raises('ToArray', SourceToArray, ENoEnumerator);
  Raises('ToArrayImpl', SourceToArrayOf, ENoEnumerator);

  Open_ := TDictionary<Integer, Integer>.Create;
  Open_.Add(1, 2);
  Cuckoo := TCuckooD4<Integer, Integer>.Create;
  Cuckoo.Add(1, 2);
  { the collections themselves are made at their first use }
  OpenKeys;
  OpenPtr;
  CuckooValues;
  CuckooPtr;
  GetMemoryManager(Old);
  Refusing := Old;
  Refusing.GetMem := RefusingGetMem;
  Refusing.AllocMem := RefusingAllocMem;
  SetMemoryManager(Refusing);
  Refuse('Keys.ToArray', OpenKeys);
  Refuse('Ptr.ToArray', OpenPtr);
  Refuse('the Values.ToArray of a cuckoo dictionary', CuckooValues);
  Refuse('the Ptr.ToArray of a cuckoo dictionary', CuckooPtr);
  SetMemoryManager(Old);
  if Failed then
    Halt(1);
  WriteLn('toarray ok');
end.
