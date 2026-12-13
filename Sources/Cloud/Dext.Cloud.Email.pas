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
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-16                                                      }
{                                                                           }
{  S53 — Vendor-neutral transactional email contracts.                      }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Email;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Threading.Async;

type
  /// <summary>One outbound transactional email.</summary>
  TDextEmailMessage = record
    /// <summary>From address (verified identity in SES).</summary>
    FromAddress: string;
    /// <summary>Primary recipients.</summary>
    ToAddresses: TArray<string>;
    /// <summary>Optional CC.</summary>
    CcAddresses: TArray<string>;
    /// <summary>Optional BCC.</summary>
    BccAddresses: TArray<string>;
    /// <summary>Subject line.</summary>
    Subject: string;
    /// <summary>Plain-text body (may be empty if HtmlBody is set).</summary>
    TextBody: string;
    /// <summary>HTML body (optional).</summary>
    HtmlBody: string;
    /// <summary>Optional Reply-To.</summary>
    ReplyToAddress: string;
  end;

  /// <summary>Result of a successful send.</summary>
  TDextEmailSendResult = record
    /// <summary>Provider message id (SES MessageId).</summary>
    MessageId: string;
  end;

  /// <summary>SMTP-free transactional email surface.</summary>
  IDextEmailProvider = interface
    ['{A91C2D40-5E7F-4B18-9C33-8D0A1B2E4F55}']
    /// <summary>Sends one email; returns provider message id.</summary>
    function SendAsync(const AMessage: TDextEmailMessage): TAsyncBuilder<TDextEmailSendResult>;
  end;

  /// <summary>Raised for email configuration or protocol errors.</summary>
  EDextEmailException = class(Exception);

  /// <summary>AWS SES client configuration.</summary>
  TDextSesConfig = record
    AccessKey: string;
    SecretKey: string;
    Region: string;
    /// <summary>Optional custom endpoint (LocalStack).</summary>
    Endpoint: string;
    UseSSL: Boolean;
    class function Default: TDextSesConfig; static;
    class function ForAws(const AAccessKey, ASecretKey, ARegion: string): TDextSesConfig; static;
  end;

implementation

class function TDextSesConfig.Default: TDextSesConfig;
begin
  Result.AccessKey := '';
  Result.SecretKey := '';
  Result.Region := 'us-east-1';
  Result.Endpoint := '';
  Result.UseSSL := True;
end;

class function TDextSesConfig.ForAws(const AAccessKey, ASecretKey,
  ARegion: string): TDextSesConfig;
begin
  Result := Default;
  Result.AccessKey := AAccessKey;
  Result.SecretKey := ASecretKey;
  if ARegion <> '' then
    Result.Region := ARegion;
end;

end.
