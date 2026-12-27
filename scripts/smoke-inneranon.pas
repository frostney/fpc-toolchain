{ smoke-inneranon.pas: the smoke row <target>:inneranon (SMOKE_INNERANON in toolchain.conf). A named routine inside an
  anonymous function used a wrong address for the variables of the routine around the anonymous function, when that
  was converted to a function reference (issue #170). Reads and writes local variables, parameters and Self in such
  routines, one and two levels deep, also after the outer routine has returned. Prints "inneranon ok". }
{$mode objfpc}{$h+}
{$modeswitch advancedrecords}{$modeswitch anonymousfunctions}{$modeswitch functionreferences}
{$modeswitch nestedprocvars}
program inneranon;

type
  TProc = reference to procedure;
  TCount = reference to function: LongInt;
  TStep = reference to function(Depth: LongInt): LongInt;
  TEvent = procedure of object;
  TNestedProc = procedure is nested;

  TBig = record
    A, B, C: Int64;
    Name: string;
  end;

  TPoint = record
    X: LongInt;
    procedure Move;
  end;

  TShape = class
    X: LongInt;
    procedure Grow;
    procedure Change;
    procedure ChangeTwice;
    procedure ChangeNamed;
    procedure ChangeEvent;
    function Later: TCount;
  end;

var
  Failures: LongInt;

procedure Check(Right: Boolean; const What: string);
begin
  if Right then
    Exit;
  Inc(Failures);
  WriteLn('wrong: ', What);
end;

{ another frame between the caller and the function }
procedure Run(const Proc: TProc);
var
  Room: array[0..63] of LongInt;
begin
  FillChar(Room, SizeOf(Room), $55);
  Proc();
  Check(Room[63] = $55555555, 'the frame of Run');
end;

procedure RunNested(Proc: TNestedProc);
begin
  Proc();
end;

procedure RunEvent(Event: TEvent);
begin
  Event();
end;

procedure TPoint.Move;
begin
  Run(procedure
    procedure Inner;
    begin
      Inc(X, 3);
    end;
    begin
      Inner;
    end);
end;

procedure TShape.Grow;
begin
  Inc(X, 10);
end;

procedure TShape.Change;
begin
  Run(procedure
    procedure Inner;
    begin
      X := X + 1;
      Self.Grow;
    end;
    begin
      Inner;
    end);
end;

procedure TShape.ChangeTwice;
var
  Number: LongInt;
begin
  Number := 1;
  Run(procedure
    procedure Inner;
      procedure Innermost;
      begin
        Inc(Number);
        Inc(X, Number);
      end;
    begin
      Innermost;
      Run(procedure
        procedure Other;
        begin
          Inc(Number);
          Inc(X, Number);
        end;
        begin
          Other;
        end);
    end;
    begin
      Inner;
    end);
  Check(Number = 3, 'number in a method');
end;

{ a named routine that becomes a function reference }
procedure TShape.ChangeNamed;
var
  Number: LongInt;

  procedure Named;
  var
    Own: LongInt;

    procedure Inner;
    begin
      Inc(Number);
      Inc(Own, Number);
      Inc(X, Own);
    end;

  begin
    Own := 5;
    Inner;
    Inner;
    Check(Own = 4 + 2 * Number, 'own variable of a named routine');
  end;

begin
  Number := 1;
  Run(@Named);
  Check(Number = 3, 'number of a named routine');
  Named;
  Check(Number = 5, 'number of a named routine, called by name');
end;

procedure TShape.ChangeEvent;
begin
  RunEvent(procedure
    procedure Inner;
    begin
      Inc(X, 4);
    end;
    begin
      Inner;
    end);
end;

function TShape.Later: TCount;
begin
  Result := function: LongInt
    function Inner: LongInt;
    begin
      Inc(X);
      Result := X;
    end;
    begin
      Result := Inner;
    end;
end;

function Counter(Start: LongInt; const Name: string; Big: TBig): TCount;
var
  Steps: LongInt;
  Text: string;
begin
  Steps := 0;
  Text := Name;
  Result := function: LongInt
    var
      Own: LongInt;

    procedure Inner(By: LongInt);
      procedure Innermost;
      begin
        Inc(Steps, By);
        Text := Text + 'x';
        Inc(Big.C);
      end;
    begin
      Innermost;
      Inc(Own, By);
    end;

    begin
      Own := 100;
      Inner(2);
      Inner(3);
      Check(Text[1] = 'n', 'text');
      Result := Start + Steps + Own + Length(Text) + Big.C;
    end;
end;

{ the routine inside calls itself and the one around it }
function Sum(Limit: LongInt): LongInt;
var
  Total: LongInt;

  function Named(Depth: LongInt): LongInt;

    procedure Inner(Times: LongInt);
    begin
      Inc(Total, Depth);
      if Times > 1 then
        Inner(Times - 1)
      else if Depth < Limit then
        Named(Depth + 1);
    end;

  begin
    Inner(2);
    Result := Total;
  end;

var
  Step: TStep;
begin
  Total := 0;
  Step := @Named;
  Result := Step(1);
end;

{ a function in a function, with a named routine in each }
procedure Deep(Parameter: LongInt);
var
  Number: LongInt;
begin
  Number := 0;
  Run(procedure
    var
      Middle: LongInt;

    procedure First;
    begin
      Inc(Number, Parameter);
      Inc(Middle);
    end;

    begin
      Middle := 1;
      First;
      Run(procedure
        procedure Second;
        begin
          Inc(Number, Middle);
          Inc(Middle);
        end;
        begin
          Second;
          Second;
        end);
      First;
      Check(Middle = 5, 'middle');
    end);
  Check(Number = 2 * Parameter + 5, 'number');
  RunNested(procedure
    procedure Inner;
    begin
      Number := 7;
    end;
    begin
      Inner;
    end);
  Check(Number = 7, 'nested');
end;

generic function Double<T>(Value: T): T;
var
  Sum: T;
begin
  Sum := Value;
  Run(procedure
    procedure Inner;
    begin
      Sum := Sum + Value;
    end;
    begin
      Inner;
    end);
  Result := Sum;
end;

{ an exception leaves the routine inside }
procedure Leave;
var
  Number: LongInt;
begin
  Number := 1;
  Run(procedure
    procedure Inner;
    begin
      try
        Number := 2;
        raise TObject.Create;
      finally
        Inc(Number);
      end;
    end;
    begin
      try
        Inner;
      except
        Inc(Number, 10);
      end;
    end);
  Check(Number = 13, 'exception');
end;

var
  Shape: TShape;
  Point: TPoint;
  Big: TBig;
  Count, Other, Later: TCount;

begin
  Shape := TShape.Create;
  Shape.Change;
  Check(Shape.X = 11, 'Self');
  Shape.X := 0;
  Shape.ChangeTwice;
  Check(Shape.X = 5, 'Self, two levels');
  Shape.X := 0;
  Shape.ChangeNamed;
  Check(Shape.X = 40, 'Self in a named routine');
  Shape.X := 0;
  Shape.ChangeEvent;
  Check(Shape.X = 4, 'Self of a method pointer');
  Later := Shape.Later();
  Check((Later() = 5) and (Later() = 6) and (Shape.X = 6), 'Self afterwards');
  Point.X := 1;
  Point.Move;
  Check(Point.X = 4, 'Self of a record');
  Big := Default(TBig);
  Big.C := 1000;
  Count := Counter(10000, 'name', Big);
  Other := Counter(20000, 'n', Big);
  Check(Count() = 10000 + 5 + 105 + 6 + 1002, 'first call afterwards');
  Check(Other() = 20000 + 5 + 105 + 3 + 1002, 'another function');
  Check(Count() = 10000 + 10 + 105 + 8 + 1004, 'second call afterwards');
  Check(Sum(3) = 12, 'recursion');
  Deep(20);
  Check(specialize Double<LongInt>(21) = 42, 'generic');
  Check(specialize Double<string>('ab') = 'abab', 'generic, string');
  Leave;
  Count := nil;
  Other := nil;
  Later := nil;
  Shape.Free;
  if Failures <> 0 then
    Halt(1);
  WriteLn('inneranon ok');
end.
