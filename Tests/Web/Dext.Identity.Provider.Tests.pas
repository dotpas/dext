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
    [Test]
    procedure Refresh_BusyLock_PastFiveSeconds;
    [Test]
    procedure Refresh_DotPath_SharesLock;
    [Test]
    procedure TwoFactor_SameCode_AcceptedOnceAcrossInstances;
    [Test]
    procedure Login_ParallelWrongPasswords_LockAcrossInstances;
    [Test]
    procedure DiskClient_SecretName_IsNotAClient;
    [Test]
    procedure Refresh_BusyLock_ReturnsBusyAndKeepsToken;
    [Test]
    procedure Refresh_AbandonedWait_DoesNotConsume;
    [Test]
    procedure Refresh_ConcurrentDifferentUsers_AllSucceed;
    [Test]
    procedure Login_ParkScope_WaitsOnceWithoutStoreDeferred;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  System.SyncObjs,
  System.Threading,
  System.IOUtils,
{$IFDEF POSIX}
  Posix.Base,
{$ENDIF}
  Dext.Assertions,
  Dext.Identity.Provider,
  Dext.Server.BlockingWait;

{$IFDEF POSIX}
const
  LockExclusive = 2;

function posix_flock(fd: Integer; operation: Integer): Integer; cdecl;
  external libc name 'flock';
{$ENDIF}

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
  Releaser: TThread;
  Watch: TStopwatch;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-lock-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Holder := nil;
  Releaser := nil;
  Raised := False;
  try
    Idp.RegisterUser('busy@example.com', 'password-1');
    Login := Idp.Login('busy@example.com', 'password-1');
    LockPath := TPath.Combine(Dir, 'idp.lock');
    if not TFile.Exists(LockPath) then
      TFile.WriteAllText(LockPath, 'lock');
    Holder := TFileStream.Create(LockPath, fmOpenReadWrite or fmShareExclusive);
{$IFDEF POSIX}
    if posix_flock(Integer(Holder.Handle), LockExclusive) <> 0 then
      raise Exception.Create('Cannot take the identity store lock');
{$ENDIF}
    Releaser := TThread.CreateAnonymousThread(
      procedure
      begin
        TThread.Sleep(200);
        Holder.Free;
      end);
    Releaser.FreeOnTerminate := False;
    Releaser.Start;
    Watch := TStopwatch.StartNew;
    try
      Rotated := Idp.RotateRefresh(Login.RefreshToken);
    except
      Raised := True;
      Rotated.Ok := False;
    end;
    Releaser.WaitFor;
    Holder := nil;
    Should(Raised).BeFalse;
    Should(Rotated.Ok).BeTrue;
    Should(Watch.ElapsedMilliseconds >= 150).BeTrue;
  finally
    if Releaser <> nil then
    begin
      Releaser.WaitFor;
      Releaser.Free;
    end;
    Holder.Free;
    Idp.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityProviderTests.Refresh_BusyLock_PastFiveSeconds;
var
  Dir: string;
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
  Holder: TFileStream;
  LockPath: string;
  Rotated: TIdentityLoginResult;
  Raised: Boolean;
  Releaser: TThread;
  Watch: TStopwatch;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-lock5-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Holder := nil;
  Releaser := nil;
  Raised := False;
  try
    Idp.RegisterUser('busy5@example.com', 'password-1');
    Login := Idp.Login('busy5@example.com', 'password-1');
    LockPath := TPath.Combine(Dir, 'idp.lock');
    if not TFile.Exists(LockPath) then
      TFile.WriteAllText(LockPath, 'lock');
    Holder := TFileStream.Create(LockPath, fmOpenReadWrite or fmShareExclusive);
{$IFDEF POSIX}
    if posix_flock(Integer(Holder.Handle), LockExclusive) <> 0 then
      raise Exception.Create('Cannot take the identity store lock');
{$ENDIF}
    Releaser := TThread.CreateAnonymousThread(
      procedure
      begin
        TThread.Sleep(5200);
        Holder.Free;
      end);
    Releaser.FreeOnTerminate := False;
    Releaser.Start;
    Watch := TStopwatch.StartNew;
    try
      Rotated := Idp.RotateRefresh(Login.RefreshToken);
    except
      Raised := True;
      Rotated.Ok := False;
    end;
    Releaser.WaitFor;
    Holder := nil;
    Should(Raised).BeFalse;
    Should(Rotated.Ok).BeTrue;
    Should(Rotated.ErrorCode).NotBe('invalid_grant');
    Should(Watch.ElapsedMilliseconds >= 5000).BeTrue;
  finally
    if Releaser <> nil then
    begin
      Releaser.WaitFor;
      Releaser.Free;
    end;
    Holder.Free;
    Idp.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityProviderTests.Refresh_DotPath_SharesLock;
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
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-dot-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  First := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Second := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir + PathDelim + '.');
  Wins := 0;
  try
    First.RegisterUser('dot@example.com', 'password-1');
    Login := First.Login('dot@example.com', 'password-1');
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

procedure TIdentityProviderTests.TwoFactor_SameCode_AcceptedOnceAcrossInstances;
var
  Dir: string;
  First: TIdentityProvider;
  Second: TIdentityProvider;
  Secret: string;
  Code: string;
  Login: TIdentityLoginResult;
  Ticket: string;
  Wins: Integer;
  T1: TThread;
  T2: TThread;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-totp-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  First := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Second := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Wins := 0;
  try
    First.RegisterUser('shared@example.com', 'password-1');
    Secret := First.EnableTwoFactor('shared@example.com');
    Login := First.Login('shared@example.com', 'password-1');
    Ticket := Login.PendingTicket;
    Code := First.TotpCode(Secret);
    T1 := TThread.CreateAnonymousThread(
      procedure
      begin
        if First.CompleteTwoFactor(Ticket, Code).Ok then
          TInterlocked.Increment(Wins);
      end);
    T2 := TThread.CreateAnonymousThread(
      procedure
      begin
        if Second.CompleteTwoFactor(Ticket, Code).Ok then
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

procedure TIdentityProviderTests.Login_ParallelWrongPasswords_LockAcrossInstances;
var
  Dir: string;
  Providers: array[0..4] of TIdentityProvider;
  i: Integer;
  Login: TIdentityLoginResult;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-fail-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  for i := 0 to 4 do
    Providers[i] := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  try
    Providers[0].RegisterUser('many@example.com', 'password-1');
    TParallel.For(0, 4,
      procedure(Index: Integer)
      begin
        Providers[Index].Login('many@example.com', 'wrong-password');
      end);
    Login := Providers[0].Login('many@example.com', 'password-1');
    Should(Login.Locked).BeTrue;
    Should(Login.Ok).BeFalse;
  finally
    for i := 0 to 4 do
      Providers[i].Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityProviderTests.DiskClient_SecretName_IsNotAClient;
var
  Dir: string;
  Writer: TIdentityProvider;
  Reader: TIdentityProvider;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-cli-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  Writer := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  try
    Writer.RegisterClient('svc', 'https://app.example/callback');
    Writer.RegisterClientSecret('svc', 'svc-secret');
  finally
    Writer.Free;
  end;
  Reader := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  try
    Should(Reader.ClientRegistered('svc')).BeTrue;
    Should(Reader.ClientRegistered('secret-svc')).BeFalse;
    Should(Reader.ClientSecretMatches('svc', 'svc-secret')).BeTrue;
  finally
    Reader.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityProviderTests.Refresh_BusyLock_ReturnsBusyAndKeepsToken;
var
  Dir: string;
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
  Holder: TFileStream;
  LockPath: string;
  Rotated: TIdentityLoginResult;
  Email: string;
  BoundClient: string;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-busy-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Holder := nil;
  try
    Idp.RegisterUser('hold@example.com', 'password-1');
    Login := Idp.Login('hold@example.com', 'password-1');
    LockPath := TPath.Combine(Dir, 'idp.lock');
    if not TFile.Exists(LockPath) then
      TFile.WriteAllText(LockPath, 'lock');
    Holder := TFileStream.Create(LockPath, fmOpenReadWrite or fmShareExclusive);
{$IFDEF POSIX}
    if posix_flock(Integer(Holder.Handle), LockExclusive) <> 0 then
      raise Exception.Create('Cannot take the identity store lock');
{$ENDIF}
    Rotated := Idp.RotateRefresh(Login.RefreshToken);
    Should(Rotated.Ok).BeFalse;
    Should(Rotated.ErrorCode).Be('store_busy');
    Should(Idp.InspectRefresh(Login.RefreshToken, Email, BoundClient)).BeTrue;
  finally
    Holder.Free;
    Idp.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityProviderTests.Refresh_AbandonedWait_DoesNotConsume;
var
  Dir: string;
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
  Holder: TFileStream;
  LockPath: string;
  Rotated: TIdentityLoginResult;
  Email: string;
  BoundClient: string;
  Started: UInt64;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-abandon-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Holder := nil;
  try
    Idp.RegisterUser('leave@example.com', 'password-1');
    Login := Idp.Login('leave@example.com', 'password-1');
    LockPath := TPath.Combine(Dir, 'idp.lock');
    if not TFile.Exists(LockPath) then
      TFile.WriteAllText(LockPath, 'lock');
    Holder := TFileStream.Create(LockPath, fmOpenReadWrite or fmShareExclusive);
{$IFDEF POSIX}
    if posix_flock(Integer(Holder.Handle), LockExclusive) <> 0 then
      raise Exception.Create('Cannot take the identity store lock');
{$ENDIF}
    Started := TThread.GetTickCount64;
    Rotated := Idp.RotateRefresh(Login.RefreshToken, '',
      function: Boolean
      begin
        Result := TThread.GetTickCount64 - Started < 200;
      end);
    Should(Rotated.Ok).BeFalse;
    Should(Rotated.ErrorCode).Be('store_busy');
    Should(Idp.InspectRefresh(Login.RefreshToken, Email, BoundClient)).BeTrue;
  finally
    Holder.Free;
    Idp.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityProviderTests.Refresh_ConcurrentDifferentUsers_AllSucceed;
var
  Dir: string;
  Providers: array[0..7] of TIdentityProvider;
  Tokens: array[0..7] of string;
  OkCount: Integer;
  BusyCount: Integer;
  i: Integer;
  Login: TIdentityLoginResult;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-conc-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  OkCount := 0;
  BusyCount := 0;
  for i := 0 to 7 do
    Providers[i] := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  try
    for i := 0 to 7 do
    begin
      Providers[0].RegisterUser('user' + IntToStr(i) + '@example.com', 'password-1');
      Login := Providers[i].Login('user' + IntToStr(i) + '@example.com', 'password-1');
      Should(Login.Ok).BeTrue;
      Tokens[i] := Login.RefreshToken;
    end;
    TParallel.For(0, 7,
      procedure(Index: Integer)
      var
        Rotated: TIdentityLoginResult;
      begin
        Rotated := Providers[Index].RotateRefresh(Tokens[Index]);
        if Rotated.Ok then
          TInterlocked.Increment(OkCount)
        else if Rotated.ErrorCode = 'store_busy' then
          TInterlocked.Increment(BusyCount);
      end);
    Should(BusyCount).Be(0);
    Should(OkCount).Be(8);
  finally
    for i := 0 to 7 do
      Providers[i].Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityProviderTests.Login_ParkScope_WaitsOnceWithoutStoreDeferred;
var
  Dir: string;
  Idp: TIdentityProvider;
  Holder: TFileStream;
  LockPath: string;
  Deadline: UInt64;
  Raised: Boolean;
  Login: TIdentityLoginResult;
  Releaser: TThread;
  Watch: TStopwatch;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-idp-park-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  Idp := TIdentityProvider.Create('idp-test-secret-key-32chars!!', Dir);
  Holder := nil;
  Releaser := nil;
  Raised := False;
  Deadline := 0;
  Login.Ok := False;
  Login.ErrorCode := '';
  try
    Idp.RegisterUser('park@example.com', 'password-1');
    LockPath := TPath.Combine(Dir, 'idp.lock');
    if not TFile.Exists(LockPath) then
      TFile.WriteAllText(LockPath, 'lock');
    Holder := TFileStream.Create(LockPath, fmOpenReadWrite or fmShareExclusive);
{$IFDEF POSIX}
    if posix_flock(Integer(Holder.Handle), LockExclusive) <> 0 then
      raise Exception.Create('Cannot take the identity store lock');
{$ENDIF}
    Releaser := TThread.CreateAnonymousThread(
      procedure
      begin
        TThread.Sleep(200);
        Holder.Free;
      end);
    Releaser.FreeOnTerminate := False;
    Releaser.Start;
    BeginBlockingWaitScope(Deadline);
    Watch := TStopwatch.StartNew;
    try
      try
        Login := Idp.Login('park@example.com', 'password-1');
      except
        on E: Exception do
          Raised := True;
      end;
    finally
      EndBlockingWaitScope;
    end;
    Releaser.WaitFor;
    Holder := nil;
    Should(Raised).BeFalse;
    Should(Login.Ok).BeTrue;
    Should(Login.ErrorCode).NotBe('store_deferred');
    Should(Watch.ElapsedMilliseconds >= 150).BeTrue;
    Should(Deadline <> 0).BeTrue;
  finally
    if Releaser <> nil then
    begin
      Releaser.WaitFor;
      Releaser.Free;
    end;
    Holder.Free;
    Idp.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

end.
