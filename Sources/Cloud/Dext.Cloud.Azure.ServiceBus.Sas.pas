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
{  S53 — Azure Service Bus Shared Access Signature (SAS) tokens.            }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Azure.ServiceBus.Sas;

{$I Dext.inc}

interface

uses
  System.SysUtils;

type
  /// <summary>Builds Service Bus SAS authorization tokens.</summary>
  TDextServiceBusSas = class
  public
    /// <summary>
    ///   Resource URI is typically https://{namespace}.servicebus.windows.net/{entity}.
    ///   Returns the full Authorization header value including the SharedAccessSignature prefix.
    /// </summary>
    class function BuildToken(
      const AResourceUri, AKeyName, AKey: string;
      AExpiryUtc: TDateTime): string; static;
    /// <summary>Unix epoch seconds for AUtc.</summary>
    class function ToUnixSeconds(const AUtc: TDateTime): Int64; static;
  end;

implementation

uses
  System.DateUtils,
  System.NetEncoding,
  System.Hash;

class function TDextServiceBusSas.ToUnixSeconds(const AUtc: TDateTime): Int64;
begin
  Result := DateTimeToUnix(AUtc, False);
end;

class function TDextServiceBusSas.BuildToken(const AResourceUri, AKeyName, AKey: string;
  AExpiryUtc: TDateTime): string;
var
  EncodedUri: string;
  Expiry: Int64;
  StringToSign: string;
  Signature: string;
begin
  EncodedUri := TNetEncoding.URL.Encode(AResourceUri);
  Expiry := ToUnixSeconds(AExpiryUtc);
  StringToSign := EncodedUri + #10 + IntToStr(Expiry);
  // Key is UTF-8 plain text for Service Bus policies (not Base64 account key).
  Signature := TNetEncoding.Base64.EncodeBytesToString(
    THashSHA2.GetHMACAsBytes(StringToSign, AKey, SHA256));
  Signature := TNetEncoding.URL.Encode(Signature);
  Result := Format(
    'SharedAccessSignature sr=%s&sig=%s&se=%d&skn=%s',
    [EncodedUri, Signature, Expiry, TNetEncoding.URL.Encode(AKeyName)]);
end;

end.
