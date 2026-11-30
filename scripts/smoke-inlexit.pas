{ %OPT=-O2 }
{ smoke-inlexit.pas: the smoke row <target>:inlexit (SMOKE_INLEXIT in toolchain.conf), compiled with the options of
  its first line. A function takes an exit while its result is in one register, and the code after the exit gives
  the result to an inlined routine, also in a finally block. Until patch 0146 of 3.3.1 and patch 0003 of 3.2.4 the
  inlined routine moved the result to a new register, and the exit returned what that register held
  (fpc-toolchain issue 24, FPC issue 41558). In 3.2.4 a class constructor also moved Self after its own
  "if Self = nil then exit", which needs implicit exceptions off to show. Prints "inlexit ok". }
{$mode objfpc}
{$modeswitch advancedrecords}
{$implicitexceptions off}
{ 3.2 has no noinline directive; it inlines only routines marked inline }
{$if FPC_FULLVERSION >= 30300}{$define HAS_NOINLINE}{$endif}
program inlexit;

type
  PObj = ^TObj;
  TObj = record
    Len: Integer;
    Data: array[0..15] of QWord;
  end;

threadvar
  TempRoots: array of QWord;
  TempTop: Integer;
  Rejected: QWord;
  Gen: Integer;

function SameEngine(G: Integer): Boolean; {$ifdef HAS_NOINLINE}noinline;{$endif}
begin
  Result := G = 7;
end;

function NewArray(A, B: Integer): PObj; {$ifdef HAS_NOINLINE}noinline;{$endif}
begin
  New(Result);
  Result^.Len := 0;
end;

procedure ArrayPush(O: PObj; V: QWord); {$ifdef HAS_NOINLINE}noinline;{$endif}
begin
  O^.Data[O^.Len] := V;
  Inc(O^.Len);
end;

function MkPtr(P: PObj): QWord; inline;
begin
  Result := PtrUInt(P) or $FFFB000000000000;
end;

function ObjOf(V: QWord): PObj; inline;
begin
  Result := PObj(PtrUInt(V and $FFFFFFFFFFFF));
end;

function IsObject(V: QWord): Boolean; inline;
begin
  Result := (V shr 48) = $FFFB;
end;

procedure PushRoot(V: QWord); inline;
begin
  TempRoots[TempTop] := V;
  Inc(TempTop);
end;

function RootAt(I: Integer): QWord; inline;
begin
  Result := TempRoots[I];
end;

procedure PopRoots(N: Integer); inline;
begin
  Dec(TempTop, N);
  if TempTop < 0 then
    Halt(2);
end;

{ the result is given to the inlined PushRoot, ahead of a loop: in the open (T1) and in a finally block (T2) }
function T1(From: Integer): QWord;
var
  I, N: Integer;
  A: PObj;
begin
  A := NewArray(0, 4);
  Result := MkPtr(A);
  if not SameEngine(Gen) or not IsObject(Rejected) then
    Exit;
  N := ObjOf(Rejected)^.Len;
  if From < 0 then
    From := 0;
  PushRoot(Result);
  for I := From to N - 1 do
    ArrayPush(ObjOf(RootAt(TempTop - 1)), ObjOf(Rejected)^.Data[I]);
  if From < N then
    ObjOf(Rejected)^.Len := From;
  Result := RootAt(TempTop - 1);
  PopRoots(1);
end;

{ the same with the inlined call in a finally block }
function T2(From: Integer): QWord;
var
  I, N: Integer;
  A: PObj;
begin
  A := NewArray(0, 4);
  Result := MkPtr(A);
  if not SameEngine(Gen) or not IsObject(Rejected) then
    Exit;
  N := ObjOf(Rejected)^.Len;
  if From < 0 then
    From := 0;
  try
    if From = 99 then
      WriteLn;
  finally
    PushRoot(Result);
  end;
  for I := From to N - 1 do
    ArrayPush(ObjOf(RootAt(TempTop - 1)), ObjOf(Rejected)^.Data[I]);
  if From < N then
    ObjOf(Rejected)^.Len := From;
  Result := RootAt(TempTop - 1);
  PopRoots(1);
end;

{ keeps values of its own in the callee-saved registers across the call }
function CheckT1: Boolean;
var
  A, B, C, D, E: QWord;
  R: QWord;
begin
  A := $AAAA; B := $BBBB; C := $CCCC; D := $DDDD; E := $EEEE;
  R := T1(0);
  Result := IsObject(R) and (ObjOf(R) <> ObjOf(Rejected));
  if not Result then
    WriteLn('inlexit FAIL: T1 returned ', HexStr(R, 16), ', not the array it made');
  R := T2(0);
  if not (IsObject(R) and (ObjOf(R) <> ObjOf(Rejected))) then
  begin
    WriteLn('inlexit FAIL: T2 returned ', HexStr(R, 16), ', not the array it made');
    Result := False;
  end;
  if A + B + C + D + E = 0 then
    WriteLn;
end;

{ FPC issue 41558: an inline method called on the result; it takes these switches to show }
{$optimization off}
{$optimization regvar}
{$objectchecks on}
type
  TBound = record
    Physical, Logical, Offset: Integer;
    procedure Init; inline;
  end;

  TAttribute = class
    FStartX: TBound;
    procedure SetStartX(AValue: TBound); virtual;
    procedure SetBounds; inline;
  end;

  THolder = class
    function Ready: Boolean; virtual;
    function Item: TAttribute;
  end;

procedure TBound.Init;
begin
end;

procedure TAttribute.SetStartX(AValue: TBound);
begin
end;

procedure TAttribute.SetBounds;
var
  B: TBound;
begin
  B.Init;
  SetStartX(B);
end;

function THolder.Ready: Boolean;
begin
  Result := False;
end;

function THolder.Item: TAttribute;
begin
  Result := nil;
  if not Ready then
    Exit;
  Result.SetBounds;
end;
{$objectchecks off}
{$optimization default}

function CheckItem: Boolean;
var
  H: THolder;
  R: TAttribute;
begin
  H := THolder.Create;
  R := H.Item;
  H.Free;
  Result := R = nil;
  if not Result then
    WriteLn('inlexit FAIL: THolder.Item returned ', HexStr(R), ', not nil');
end;

{ a constructor whose NewInstance returns nil returns nil: in 3.2.4 Self moved to the register of a parameter for the
  inherited call, after the constructor's own "if Self = nil then exit" }
type
  TBase = class
    FList: TObject;
    FName: string;
    constructor Create(AList: TObject; const AName: string);
  end;

  TSym = class(TBase)
    FBind, FTyp: Byte;
    FRefs: Integer;
    class function NewInstance: TObject; override;
    constructor Create(AList: TObject; const AName: string; ABind, ATyp: Byte);
  end;

constructor TBase.Create(AList: TObject; const AName: string);
begin
  FList := AList;
  FName := AName;
end;

class function TSym.NewInstance: TObject;
begin
  Result := nil;
end;

constructor TSym.Create(AList: TObject; const AName: string; ABind, ATyp: Byte);
begin
  inherited Create(AList, AName);
  FBind := ABind;
  FTyp := ATyp;
  FRefs := 0;
end;

function CheckCtor: Boolean;
var
  L: TObject;
  R: TSym;
begin
  L := TObject.Create;
  R := TSym.Create(L, 'x', 1, 2);
  L.Free;
  Result := R = nil;
  if not Result then
    WriteLn('inlexit FAIL: TSym.Create returned ', HexStr(R), ', not nil');
end;

var
  Ok: Boolean;
begin
  SetLength(TempRoots, 16);
  { Gen is not 7, so SameEngine fails and T1 and T2 take their exit }
  Gen := 0;
  Rejected := MkPtr(NewArray(0, 4));
  Ok := CheckT1;
  Ok := CheckItem and Ok;
  Ok := CheckCtor and Ok;
  if not Ok then
    Halt(1);
  WriteLn('inlexit ok');
end.
