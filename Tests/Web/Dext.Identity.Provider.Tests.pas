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
  end;

implementation

uses
  System.SysUtils,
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

end.
