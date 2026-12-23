{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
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
{***************************************************************************}
{                                                                           }
{  S83 — Edge JWT validation helper for Gateway Lite.                       }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Gateway.Jwt;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.StrUtils,
  Dext.Auth.JWT,
  Dext.Auth.Identity;

type
  /// <summary>Shared Bearer JWT check used by <c>TGatewayMiddleware.RequireJwt</c>.</summary>
  TGatewayJwtAuth = class
  public
    /// <summary>
    ///   Validates <c>Authorization: Bearer …</c>. On success sets
    ///   <paramref name="APrincipal"/>; on failure fills <paramref name="AErrorJson"/>.
    /// </summary>
    class function TryValidate(const AHandler: IJwtTokenHandler;
      const AAuthorization: string; out APrincipal: IClaimsPrincipal;
      out AErrorJson: string): Boolean; static;
  end;

implementation

{ TGatewayJwtAuth }

class function TGatewayJwtAuth.TryValidate(const AHandler: IJwtTokenHandler;
  const AAuthorization: string; out APrincipal: IClaimsPrincipal;
  out AErrorJson: string): Boolean;
var
  AuthHeader, Token, UserName: string;
  Validation: TJwtValidationResult;
  Claim: TClaim;
  Identity: IIdentity;
begin
  Result := False;
  APrincipal := nil;
  AErrorJson := '';

  if AHandler = nil then
  begin
    AErrorJson := '{"error":"JWT handler not configured"}';
    Exit;
  end;

  AuthHeader := Trim(AAuthorization);
  if not StartsText('Bearer ', AuthHeader) then
  begin
    AErrorJson := '{"error":"missing or invalid Authorization Bearer token"}';
    Exit;
  end;

  Token := Trim(Copy(AuthHeader, Length('Bearer ') + 1, MaxInt));
  if Token = '' then
  begin
    AErrorJson := '{"error":"empty Bearer token"}';
    Exit;
  end;

  Validation := AHandler.ValidateToken(Token);
  if not Validation.IsValid then
  begin
    AErrorJson := '{"error":"invalid token","detail":"' +
      StringReplace(Validation.ErrorMessage, '"', '''', [rfReplaceAll]) + '"}';
    Exit;
  end;

  UserName := '';
  for Claim in Validation.Claims do
  begin
    if SameText(Claim.ClaimType, TClaimTypes.Name) or
       SameText(Claim.ClaimType, TClaimTypes.NameIdentifier) or
       SameText(Claim.ClaimType, 'sub') or
       SameText(Claim.ClaimType, 'user_id') then
    begin
      UserName := Claim.Value;
      Break;
    end;
  end;

  Identity := TClaimsIdentity.Create(UserName, 'JWT');
  APrincipal := TClaimsPrincipal.Create(Identity, Validation.Claims);
  Result := True;
end;

end.
