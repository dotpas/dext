{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Testing.Design.LlvmResolve.Tests;

{$I Dext.inc}

interface

uses
  Dext.Testing.Attributes;

type
  [TestFixture('Test Explorer LLVM resolve')]
  TDextLlvmResolveTests = class
  public
    [Test]
    procedure ResolveLlvmTool_PrefersDextLlvmBinEnv;
    [Test]
    procedure ProbeLlvmMajor_MissingExe_ReturnsMinusOne;
  end;

implementation

uses
  Winapi.Windows,
  System.SysUtils,
  System.IOUtils,
  Dext.Assertions,
  Dext.Testing.Design.Coverage.Runner;

procedure TDextLlvmResolveTests.ResolveLlvmTool_PrefersDextLlvmBinEnv;
var
  Dir, Fake: string;
  Prev: string;
  Resolved: string;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-llvm-bin-test-' +
    IntToHex(Random(MaxInt), 8));
  TDirectory.CreateDirectory(Dir);
  Fake := TPath.Combine(Dir, 'llvm-cov.exe');
  TFile.WriteAllText(Fake, 'stub');
  Prev := GetEnvironmentVariable('DEXT_LLVM_BIN');
  try
    SetEnvironmentVariable(PChar('DEXT_LLVM_BIN'), PChar(Dir));
    Resolved := TDextCoverageRunner.ResolveLlvmTool('llvm-cov.exe');
    Dext.Assertions.Should(SameText(Resolved, Fake)).BeTrue;
  finally
    if Prev = '' then
      SetEnvironmentVariable(PChar('DEXT_LLVM_BIN'), nil)
    else
      SetEnvironmentVariable(PChar('DEXT_LLVM_BIN'), PChar(Prev));
    try
      TDirectory.Delete(Dir, True);
    except
    end;
  end;
end;

procedure TDextLlvmResolveTests.ProbeLlvmMajor_MissingExe_ReturnsMinusOne;
begin
  Dext.Assertions.Should(
    TDextCoverageRunner.ProbeLlvmMajor('C:\no-such-llvm-tool-xyz.exe')).Be(-1);
end;

end.
