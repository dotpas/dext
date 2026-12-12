{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextAsyncProgressTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Threading.Async,
  Dext.Threading.Progress;

type
  [TestFixture('Async Progress')]
  TDextAsyncProgressTests = class
  public
    [Test]
    procedure RunWithProgress_ReportsValuesToHandler;
  end;

implementation

{ TDextAsyncProgressTests }

procedure TDextAsyncProgressTests.RunWithProgress_ReportsValuesToHandler;
var
  Reports: TList<Integer>;
  Progress: IDextProgress<Integer>;
  Value: Integer;
begin
  Reports := TList<Integer>.Create;
  try
    Progress := TDextProgress.Create<Integer>(
      procedure(P: Integer)
      begin
        Reports.Add(P);
      end,
      False);
    Value := TAsyncTask.RunWithProgress<Integer, Integer>(
      function(P: IDextProgress<Integer>): Integer
      begin
        P.Report(25);
        P.Report(75);
        P.Report(100);
        Result := 9;
      end,
      Progress).Await;
    Dext.Assertions.Should(Value).Be(9);
    Dext.Assertions.Should(Reports.Count).Be(3);
    Dext.Assertions.Should(Reports[0]).Be(25);
    Dext.Assertions.Should(Reports[1]).Be(75);
    Dext.Assertions.Should(Reports[2]).Be(100);
  finally
    Reports.Free;
  end;
end;

end.
