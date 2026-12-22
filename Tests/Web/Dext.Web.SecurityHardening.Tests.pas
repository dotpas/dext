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
{  Hardening checks: CSPRNG, header guards, chunked bare LF, JWT alg,       }
{  DataAPI authentication default, and gateway Authorization forwarding.    }
{                                                                           }
{***************************************************************************}
unit Dext.Web.SecurityHardening.Tests;

interface

uses
  Dext.Testing.Attributes;

type
  /// <summary>Security hardening checks that do not need a live listener.</summary>
  [TestFixture('Dext security hardening')]
  TSecurityHardeningTests = class
  public
    [Test]
    procedure Csprng_Bytes_AreNotAllZero;
    [Test]
    procedure UuidV7_TwoValues_Differ;
    [Test]
    procedure HeaderHasCtl_RejectsCrLf;
    [Test]
    procedure SafeDownloadFileName_StripsQuotesAndSeparators;
    [Test]
    procedure QueryPairRejected_StopsAtTheCap;
    [Test]
    procedure ChunkedBareLf_IsBadRequest;
    [Test]
    procedure Jwt_HeaderAlgMustMatchConfiguredAlgorithm;
    [Test]
    procedure Jwt_PemSecretIsRejectedForHs256;
    [Test]
    procedure DataApi_RequireAuthentication_DefaultsToTrue;
    [Test]
    procedure Gateway_DoesNotForwardAuthorizationByDefault;
  end;

implementation

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Security.Csprng,
  Dext.Http.Safety,
  Dext.Types.UUID,
  Dext.Server.Iocp.HttpParser,
  Dext.Auth.JWT,
  Dext.Web.DataApi,
  Dext.Web.Gateway;

procedure TSecurityHardeningTests.Csprng_Bytes_AreNotAllZero;
var
  Bytes: TBytes;
  i: Integer;
  Any: Boolean;
begin
  Bytes := RandomBytes(32);
  Should(Length(Bytes)).Be(32);
  Any := False;
  for i := 0 to High(Bytes) do
    if Bytes[i] <> 0 then
      Any := True;
  Should(Any).BeTrue;
end;

procedure TSecurityHardeningTests.UuidV7_TwoValues_Differ;
var
  First, Second: TUUID;
begin
  First := TUUID.NewV7;
  Second := TUUID.NewV7;
  Should(First.ToString).NotBe(Second.ToString);
end;

procedure TSecurityHardeningTests.HeaderHasCtl_RejectsCrLf;
begin
  Should(HeaderHasCtl('X-Test', 'ok')).BeFalse;
  Should(HeaderHasCtl('X-Test', 'bad'#13#10'Injected: 1')).BeTrue;
  Should(HeaderHasCtl('X-Test'#10, 'ok')).BeTrue;
end;

procedure TSecurityHardeningTests.SafeDownloadFileName_StripsQuotesAndSeparators;
begin
  Should(SafeDownloadFileName('report.pdf')).Be('report.pdf');
  Should(SafeDownloadFileName('a"b/c:d')).Be('a_b_c_d');
  Should(SafeDownloadFileName('x'#13#10'y')).Be('xy');
end;

procedure TSecurityHardeningTests.QueryPairRejected_StopsAtTheCap;
begin
  Should(QueryPairRejected(0, 'a', 'b')).BeFalse;
  Should(QueryPairRejected(MaxQueryPairs, 'a', 'b')).BeTrue;
  Should(QueryPairRejected(1, StringOfChar('k', MaxQueryValueChars + 1), 'v')).BeTrue;
end;

procedure TSecurityHardeningTests.ChunkedBareLf_IsBadRequest;
var
  Raw: TBytes;
  Decoded: TBytes;
  FramingEnd: Integer;
begin
  Raw := TEncoding.ASCII.GetBytes('3'#10'abc'#10'0'#10#10);
  Should(Ord(TDextHttpChunked.TryDecode(Raw, 0, Length(Raw), Decoded, FramingEnd)))
    .Be(Ord(hcrBadRequest));
end;

procedure TSecurityHardeningTests.Jwt_HeaderAlgMustMatchConfiguredAlgorithm;
var
  Hs: IJwtTokenHandler;
  Rs: IJwtTokenHandler;
  Token: string;
  Validation: TJwtValidationResult;
  Options: TJwtOptions;
begin
  Hs := TJwtTokenHandler.Create('hardening-secret-key', '', '', 60);
  Token := Hs.GenerateToken([TClaim.Create('sub', '1')]);
  Options := TJwtOptions.Create;
  Options.Algorithm := 'RS256';
  Options.PublicKey := '{"n":"AQAB","e":"AQAB"}';
  Rs := TJwtTokenHandler.Create(Options);
  Validation := Rs.ValidateToken(Token);
  Should(Validation.IsValid).BeFalse;
end;

procedure TSecurityHardeningTests.Jwt_PemSecretIsRejectedForHs256;
var
  Signer: IJwtTokenHandler;
  Verifier: IJwtTokenHandler;
  Token: string;
  Validation: TJwtValidationResult;
begin
  Signer := TJwtTokenHandler.Create(
    '-----BEGIN PUBLIC KEY-----'#10'abc'#10'-----END PUBLIC KEY-----', '', '', 60);
  Token := Signer.GenerateToken([TClaim.Create('sub', '1')]);
  Verifier := TJwtTokenHandler.Create(
    '-----BEGIN PUBLIC KEY-----'#10'abc'#10'-----END PUBLIC KEY-----', '', '', 60);
  Validation := Verifier.ValidateToken(Token);
  Should(Validation.IsValid).BeFalse;
end;

procedure TSecurityHardeningTests.DataApi_RequireAuthentication_DefaultsToTrue;
var
  Options: TDataApiOptions;
begin
  Options := TDataApiOptions.Create;
  try
    Should(Options.RequireAuthentication).BeTrue;
  finally
    Options.Free;
  end;
end;

procedure TSecurityHardeningTests.Gateway_DoesNotForwardAuthorizationByDefault;
var
  Options: TGatewayOptions;
begin
  Options := TGatewayOptions.Default;
  Should(Options.ForwardAuthorization).BeFalse;
  Options := TGatewayBuilder.Create.ForwardAuthorization.Build;
  Should(Options.ForwardAuthorization).BeTrue;
end;

end.
