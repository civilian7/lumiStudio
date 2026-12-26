/// <summary>Exception.RaiseOuterException: the exception being handled goes along as the InnerException of the new one.</summary>
unit OuterExceptionTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TOuterExceptionTests = class(TTestCase)
  protected
    procedure SetUp; override;
  published
    procedure Inner_IsTheHandledOne_FreedOnce;
    procedure Inner_OfAnInner;
    procedure Outside_APlainRaise;
    procedure PlainRaise_HasNoInner;
    procedure Swallowed_WhileTheInnerIsHandled;
    procedure Swallowed_ThenRaisedAgain;
    procedure RaisedAgain_KeepsItsInner;
    procedure Acquired_KeepsItsInner;
  end;

implementation

type
  ECounted = class(Exception)
  public
    destructor Destroy; override;
  end;

  EOuter = class(ECounted);

var
  Freed: Integer;

destructor ECounted.Destroy;
begin
  Inc(Freed);
  Message := 'freed';
  inherited Destroy;
end;

procedure RaiseBoth;
begin
  try
    raise ECounted.Create('cause');
  except
    on E: ECounted do
      Exception.RaiseOuterException(EOuter.Create('result'));
  end;
end;

procedure TOuterExceptionTests.SetUp;
begin
  Freed := 0;
end;

procedure TOuterExceptionTests.Inner_IsTheHandledOne_FreedOnce;
begin
  var Seen := False;
  try
    RaiseBoth;
  except
    on E: EOuter do
    begin
      Seen := True;
      Chk.AreEqual(0, Freed, 'the cause is alive');
      Chk.IsTrue(E.InnerException is ECounted, 'its class');
      Chk.AreEqual('cause', E.InnerException.Message, 'its message');
      Chk.IsTrue(E.BaseException = E.InnerException, 'the first cause');
      Chk.IsTrue(E.ToString.Contains('result') and E.ToString.Contains('cause'), 'both in the text');
    end;
  end;
  Chk.IsTrue(Seen, 'raised');
  Chk.AreEqual(2, Freed, 'both freed, once each');
end;

procedure TOuterExceptionTests.Inner_OfAnInner;
begin
  try
    try
      RaiseBoth;
    except
      Exception.ThrowOuterException(ECounted.Create('last'));
    end;
  except
    on E: ECounted do
    begin
      Chk.AreEqual('last', E.Message);
      Chk.AreEqual('result', E.InnerException.Message);
      Chk.AreEqual('cause', E.InnerException.InnerException.Message);
      Chk.AreEqual('cause', E.BaseException.Message);
    end;
  end;
  Chk.AreEqual(3, Freed, 'the three of them');
end;

procedure TOuterExceptionTests.Outside_APlainRaise;
begin
  try
    Exception.RaiseOuterException(ECounted.Create('alone'));
  except
    on E: ECounted do
    begin
      Chk.IsTrue(E.InnerException = nil, 'nothing was being handled');
      Chk.IsTrue(E.BaseException = E, 'itself');
    end;
  end;
  Chk.AreEqual(1, Freed);
end;

procedure TOuterExceptionTests.PlainRaise_HasNoInner;
begin
  try
    try
      raise ECounted.Create('first');
    except
      raise ECounted.Create('second');
    end;
  except
    on E: ECounted do
    begin
      Chk.IsTrue(E.InnerException = nil, 'as before');
      Chk.AreEqual(1, Freed, 'the first is gone');
    end;
  end;
  Chk.AreEqual(2, Freed);
end;

{ the block still handles the cause: it must be alive after the outer one is gone }
procedure TOuterExceptionTests.Swallowed_WhileTheInnerIsHandled;
begin
  try
    raise ECounted.Create('cause');
  except
    on E: ECounted do
    begin
      try
        Exception.RaiseOuterException(EOuter.Create('result'));
      except
        on Outer: EOuter do
          Chk.IsTrue(Outer.InnerException = E, 'the one being handled');
      end;
      Chk.AreEqual(1, Freed, 'the outer one only');
      Chk.AreEqual('cause', E.Message, 'still alive');
    end;
  end;
  Chk.AreEqual(2, Freed, 'and freed at the end');
end;

procedure TOuterExceptionTests.Swallowed_ThenRaisedAgain;
begin
  try
    try
      raise ECounted.Create('cause');
    except
      try
        Exception.RaiseOuterException(EOuter.Create('result'));
      except
        { let go }
      end;
      raise;
    end;
  except
    on E: ECounted do
      Chk.AreEqual('cause', E.Message, 'the first one, raised again');
  end;
  Chk.AreEqual(2, Freed);
end;

procedure TOuterExceptionTests.RaisedAgain_KeepsItsInner;
begin
  try
    try
      RaiseBoth;
    except
      raise;
    end;
  except
    on E: EOuter do
      Chk.AreEqual('cause', E.InnerException.Message);
  end;
  Chk.AreEqual(2, Freed);
end;

procedure TOuterExceptionTests.Acquired_KeepsItsInner;
begin
  var Kept: Exception := nil;
  try
    RaiseBoth;
  except
    Kept := Exception(AcquireExceptionObject);
  end;
  Chk.AreEqual(0, Freed, 'taken over');
  Chk.AreEqual('cause', Kept.InnerException.Message);
  Kept.Free;
  Chk.AreEqual(2, Freed);
end;

initialization
  RegisterTest(TOuterExceptionTests);
end.
