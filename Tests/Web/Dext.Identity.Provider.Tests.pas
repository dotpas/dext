{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-22                                                      }
{                                                                           }
{  Identity provider checks: 2FA, lockout, linking, refresh rotation,       }
{  redirect URI, and HTML-encoded login errors.                             }
{                                                                           }
{***************************************************************************}
unit Dext.Identity.Provider.Tests;

interface

uses
  Dext.Testing.Attributes;

type
  /// <summary>Identity provider rules that do not need a live listener.</summary>
  [TestFixture('Dext identity provider')]
  TIdentityProviderTests = class
  public
    [Test]
    procedure TwoFactor_PasswordAlone_DoesNotIssueTokens;
    [Test]
    procedure TwoFactor_WrongCode_LocksAccount;
    [Test]
    procedure LinkExternal_RequiresConfirmedEmail;
    [Test]
    procedure Refresh_Rotation_RejectsReuse;
    [Test]
    procedure Refresh_TwoInstances_OnlyOneWins;
    [Test]
    procedure RedirectUri_RequiresExactMatch;
    [Test]
    procedure LoginHtml_EncodesError;
    [Test]
    procedure Secrets_FromTwoLogins_Differ;
    [Test]
    procedure TwoFactor_CorrectPassword_DoesNotResetFailures;
    [Test]
    procedure TwoFactor_ReusedCode_IsRejected;
    [Test]
    procedure Register_RejectsPipeAndJsonEmail;
    [Test]
    procedure Refresh_BoundToClient_RejectsOtherClient;
    [Test]
    procedure Refresh_TwoThreads_OnlyOneWins;
    [Test]
    procedure Refresh_BusyLock_WaitsWithoutRaising;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.IOUtils,
  Dext.Assertions,
  Dext.Identity.Provider;

procedure TIdentityProviderTests.TwoFactor_PasswordAlone_DoesNotIssueTokens;
var
  Idp: TIdentityProvider;
  Secret: string;
  Login: TIdentityLoginResult;
  Done: TIdentityLoginResult;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Should(Idp.RegisterUser('ada@example.com', 'password-1')).BeTrue;
    Secret := Idp.EnableTwoFactor('ada@example.com');
    Login := Idp.Login('ada@example.com', 'password-1');
    Should(Login.NeedsTwoFactor).BeTrue;
    Should(Login.Ok).BeFalse;
    Should(Login.AccessToken).Be('');
    Should(Login.RefreshToken).Be('');
    Done := Idp.CompleteTwoFactor(Login.PendingTicket, Idp.TotpCode(Secret));
    Should(Done.Ok).BeTrue;
    Should(Done.AccessToken).NotBe('');
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.TwoFactor_WrongCode_LocksAccount;
var
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
  Attempt: TIdentityLoginResult;
  i: Integer;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Idp.RegisterUser('lock@example.com', 'password-1');
    Idp.EnableTwoFactor('lock@example.com');
    Login := Idp.Login('lock@example.com', 'password-1');
    for i := 1 to 5 do
      Attempt := Idp.CompleteTwoFactor(Login.PendingTicket, '000000');
    Should(Attempt.Locked).BeTrue;
    Login := Idp.Login('lock@example.com', 'password-1');
    Should(Login.Locked).BeTrue;
    Should(Login.AccessToken).Be('');
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.LinkExternal_RequiresConfirmedEmail;
var
  Idp: TIdentityProvider;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Idp.RegisterUser('link@example.com', 'password-1');
    Should(Idp.LinkExternal('link@example.com', 'google', 'sub-1')).BeFalse;
    Should(Idp.ConfirmEmail('link@example.com')).BeTrue;
    Should(Idp.LinkExternal('link@example.com', 'google', 'sub-1')).BeTrue;
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.Refresh_Rotation_RejectsReuse;
var
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
  Rotated: TIdentityLoginResult;
  Reuse: TIdentityLoginResult;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Idp.RegisterUser('rt@example.com', 'password-1');
    Login := Idp.Login('rt@example.com', 'password-1');
    Should(Login.Ok).BeTrue;
    Rotated := Idp.RotateRefresh(Login.RefreshToken);
    Should(Rotated.Ok).BeTrue;
    Should(Rotated.RefreshToken).NotBe(Login.RefreshToken);
    Reuse := Idp.RotateRefresh(Login.RefreshToken);
    Should(Reuse.Ok).BeFalse;
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.Refresh_TwoInstances_OnlyOneWins;
var
  Dir: string;
  First: TIdentityProvider;
  Second: TIdentityProvider;
  Login: TIdentityLoginResult;
  A: TIdentityLoginResult;
  B: TIdentityLoginResult;
  Wins: Integer;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  First := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Second := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  try
    First.RegisterUser('race@example.com', 'password-1');
    Login := First.Login('race@example.com', 'password-1');
    Should(Login.Ok).BeTrue;
    A := First.RotateRefresh(Login.RefreshToken);
    B := Second.RotateRefresh(Login.RefreshToken);
    Wins := 0;
    if A.Ok then
      Inc(Wins);
    if B.Ok then
      Inc(Wins);
    Should(Wins).Be(1);
  finally
    First.Free;
    Second.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityProviderTests.RedirectUri_RequiresExactMatch;
var
  Idp: TIdentityProvider;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Idp.RegisterClient('web', 'https://app.example/callback');
    Should(Idp.RedirectUriAllowed('web', 'https://app.example/callback')).BeTrue;
    Should(Idp.RedirectUriAllowed('web', 'https://app.example/callback/')).BeFalse;
    Should(Idp.RedirectUriAllowed('web', 'https://evil.example/callback')).BeFalse;
    Should(Idp.RedirectUriAllowed('web', 'https://app.example/callback?x=1')).BeFalse;
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.LoginHtml_EncodesError;
var
  Idp: TIdentityProvider;
  Html: string;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Html := Idp.LoginPageHtml('<script>alert(1)</script>');
    Should(Html.Contains('&lt;script&gt;')).BeTrue;
    Should(Html.Contains('<script>alert(1)</script>')).BeFalse;
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.Secrets_FromTwoLogins_Differ;
var
  Idp: TIdentityProvider;
  First: TIdentityLoginResult;
  Second: TIdentityLoginResult;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Idp.RegisterUser('one@example.com', 'password-1');
    First := Idp.Login('one@example.com', 'password-1');
    Second := Idp.Login('one@example.com', 'password-1');
    Should(First.RefreshToken).NotBe('');
    Should(Second.RefreshToken).NotBe(First.RefreshToken);
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.TwoFactor_CorrectPassword_DoesNotResetFailures;
var
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
  Attempt: TIdentityLoginResult;
  i: Integer;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Idp.RegisterUser('keep@example.com', 'password-1');
    Idp.EnableTwoFactor('keep@example.com');
    Login := Idp.Login('keep@example.com', 'password-1');
    Attempt := Idp.CompleteTwoFactor(Login.PendingTicket, '000000');
    Should(Attempt.Locked).BeFalse;
    Login := Idp.Login('keep@example.com', 'password-1');
    Should(Login.NeedsTwoFactor).BeTrue;
    for i := 1 to 4 do
      Attempt := Idp.CompleteTwoFactor(Login.PendingTicket, '000000');
    Should(Attempt.Locked).BeTrue;
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.TwoFactor_ReusedCode_IsRejected;
var
  Idp: TIdentityProvider;
  Secret: string;
  Code: string;
  Login: TIdentityLoginResult;
  Done: TIdentityLoginResult;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Idp.RegisterUser('once@example.com', 'password-1');
    Secret := Idp.EnableTwoFactor('once@example.com');
    Code := Idp.TotpCode(Secret);
    Login := Idp.Login('once@example.com', 'password-1');
    Done := Idp.CompleteTwoFactor(Login.PendingTicket, Code);
    Should(Done.Ok).BeTrue;
    Login := Idp.Login('once@example.com', 'password-1');
    Done := Idp.CompleteTwoFactor(Login.PendingTicket, Code);
    Should(Done.Ok).BeFalse;
    Should(Done.AccessToken).Be('');
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.Register_RejectsPipeAndJsonEmail;
var
  Idp: TIdentityProvider;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Should(Idp.RegisterUser('bad|pipe@example.com', 'password-1')).BeFalse;
    Should(Idp.RegisterUser('bad"quote@example.com', 'password-1')).BeFalse;
    Should(Idp.RegisterUser('ok@example.com', 'password-1')).BeTrue;
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.Refresh_BoundToClient_RejectsOtherClient;
var
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
  Wrong: TIdentityLoginResult;
  Rotated: TIdentityLoginResult;
begin
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!');
  try
    Idp.RegisterUser('bind@example.com', 'password-1');
    Login := Idp.Login('bind@example.com', 'password-1', 'web');
    Should(Login.Ok).BeTrue;
    Wrong := Idp.RotateRefresh(Login.RefreshToken, 'other');
    Should(Wrong.Ok).BeFalse;
    Rotated := Idp.RotateRefresh(Login.RefreshToken, 'web');
    Should(Rotated.Ok).BeTrue;
    Wrong := Idp.RotateRefresh(Rotated.RefreshToken, 'other');
    Should(Wrong.Ok).BeFalse;
  finally
    Idp.Free;
  end;
end;

procedure TIdentityProviderTests.Refresh_TwoThreads_OnlyOneWins;
var
  Dir: string;
  First: TIdentityProvider;
  Second: TIdentityProvider;
  Login: TIdentityLoginResult;
  Token: string;
  Wins: Integer;
  T1: TThread;
  T2: TThread;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-thr-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  First := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Second := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Wins := 0;
  try
    First.RegisterUser('threads@example.com', 'password-1');
    Login := First.Login('threads@example.com', 'password-1');
    Token := Login.RefreshToken;
    T1 := TThread.CreateAnonymousThread(
      procedure
      begin
        if First.RotateRefresh(Token).Ok then
          TInterlocked.Increment(Wins);
      end);
    T2 := TThread.CreateAnonymousThread(
      procedure
      begin
        if Second.RotateRefresh(Token).Ok then
          TInterlocked.Increment(Wins);
      end);
    T1.FreeOnTerminate := False;
    T2.FreeOnTerminate := False;
    T1.Start;
    T2.Start;
    T1.WaitFor;
    T2.WaitFor;
    T1.Free;
    T2.Free;
    Should(Wins).Be(1);
  finally
    First.Free;
    Second.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityProviderTests.Refresh_BusyLock_WaitsWithoutRaising;
var
  Dir: string;
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
  Holder: TFileStream;
  LockPath: string;
  Rotated: TIdentityLoginResult;
  Raised: Boolean;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-lock-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Holder := nil;
  Raised := False;
  try
    Idp.RegisterUser('busy@example.com', 'password-1');
    Login := Idp.Login('busy@example.com', 'password-1');
    LockPath := TPath.Combine(Dir, 'idp.lock');
    if not TFile.Exists(LockPath) then
      TFile.WriteAllText(LockPath, 'lock');
    Holder := TFileStream.Create(LockPath, fmOpenReadWrite or fmShareExclusive);
    TThread.CreateAnonymousThread(
      procedure
      begin
        TThread.Sleep(200);
        Holder.Free;
        Holder := nil;
      end).Start;
    try
      Rotated := Idp.RotateRefresh(Login.RefreshToken);
    except
      Raised := True;
      Rotated.Ok := False;
    end;
    Should(Raised).BeFalse;
    Should(Rotated.Ok).BeTrue;
  finally
    Holder.Free;
    Idp.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

end.
