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
{  S53 — SendGrid transactional email (v3 mail/send).                       }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Email.SendGrid;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Cloud.Email,
  Dext.Threading.Async;

type
  /// <summary>SendGrid API configuration.</summary>
  TDextSendGridConfig = record
    /// <summary>API key (Bearer).</summary>
    ApiKey: string;
    /// <summary>Host without scheme (default api.sendgrid.com).</summary>
    Endpoint: string;
    UseSSL: Boolean;
    class function Default: TDextSendGridConfig; static;
    class function ForApiKey(const AApiKey: string): TDextSendGridConfig; static;
  end;

  /// <summary>SendGrid mail/send provider.</summary>
  TDextSendGridEmailProvider = class(TInterfacedObject, IDextEmailProvider)
  private
    FConfig: TDextSendGridConfig;
    function Scheme: string;
    function HostName: string;
    function BaseUrl: string;
  public
    constructor Create(const AConfig: TDextSendGridConfig);
    function SendAsync(const AMessage: TDextEmailMessage): TAsyncBuilder<TDextEmailSendResult>;
    /// <summary>Builds v3 mail/send JSON (tests).</summary>
    class function BuildMailSendJson(const AMessage: TDextEmailMessage): string; static;
    class function JsonEscape(const AValue: string): string; static;
  end;

implementation

uses
  System.StrUtils,
  Dext.Net.RestClient,
  Dext.Net.RestRequest;

class function TDextSendGridConfig.Default: TDextSendGridConfig;
begin
  Result.ApiKey := '';
  Result.Endpoint := 'api.sendgrid.com';
  Result.UseSSL := True;
end;

class function TDextSendGridConfig.ForApiKey(const AApiKey: string): TDextSendGridConfig;
begin
  Result := Default;
  Result.ApiKey := AApiKey;
end;

class function TDextSendGridEmailProvider.JsonEscape(const AValue: string): string;
begin
  Result := StringReplace(AValue, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
  Result := StringReplace(Result, #13#10, '\n', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '\n', [rfReplaceAll]);
  Result := StringReplace(Result, #13, '\n', [rfReplaceAll]);
  Result := StringReplace(Result, #9, '\t', [rfReplaceAll]);
end;

class function TDextSendGridEmailProvider.BuildMailSendJson(
  const AMessage: TDextEmailMessage): string;
var
  i: Integer;
  Addr: string;
  ToJson: string;
  CcJson: string;
  BccJson: string;
  ContentJson: string;
  Personalization: string;
begin
  if Trim(AMessage.FromAddress) = '' then
    raise EDextEmailException.Create('SendGrid FromAddress is required');
  if (AMessage.TextBody = '') and (AMessage.HtmlBody = '') then
    raise EDextEmailException.Create('SendGrid TextBody or HtmlBody is required');

  ToJson := '';
  for i := 0 to High(AMessage.ToAddresses) do
  begin
    Addr := Trim(AMessage.ToAddresses[i]);
    if Addr = '' then
      Continue;
    if ToJson <> '' then
      ToJson := ToJson + ',';
    ToJson := ToJson + '{"email":"' + JsonEscape(Addr) + '"}';
  end;
  if ToJson = '' then
    raise EDextEmailException.Create('SendGrid requires at least one To address');

  CcJson := '';
  for i := 0 to High(AMessage.CcAddresses) do
  begin
    Addr := Trim(AMessage.CcAddresses[i]);
    if Addr = '' then
      Continue;
    if CcJson <> '' then
      CcJson := CcJson + ',';
    CcJson := CcJson + '{"email":"' + JsonEscape(Addr) + '"}';
  end;

  BccJson := '';
  for i := 0 to High(AMessage.BccAddresses) do
  begin
    Addr := Trim(AMessage.BccAddresses[i]);
    if Addr = '' then
      Continue;
    if BccJson <> '' then
      BccJson := BccJson + ',';
    BccJson := BccJson + '{"email":"' + JsonEscape(Addr) + '"}';
  end;

  Personalization := '{"to":[' + ToJson + ']';
  if CcJson <> '' then
    Personalization := Personalization + ',"cc":[' + CcJson + ']';
  if BccJson <> '' then
    Personalization := Personalization + ',"bcc":[' + BccJson + ']';
  Personalization := Personalization + '}';

  ContentJson := '';
  if AMessage.TextBody <> '' then
    ContentJson := '{"type":"text/plain","value":"' + JsonEscape(AMessage.TextBody) + '"}';
  if AMessage.HtmlBody <> '' then
  begin
    if ContentJson <> '' then
      ContentJson := ContentJson + ',';
    ContentJson := ContentJson +
      '{"type":"text/html","value":"' + JsonEscape(AMessage.HtmlBody) + '"}';
  end;

  Result :=
    '{"personalizations":[' + Personalization + '],' +
    '"from":{"email":"' + JsonEscape(AMessage.FromAddress) + '"},' +
    '"subject":"' + JsonEscape(AMessage.Subject) + '",' +
    '"content":[' + ContentJson + ']';
  if AMessage.ReplyToAddress <> '' then
    Result := Result + ',"reply_to":{"email":"' + JsonEscape(AMessage.ReplyToAddress) + '"}';
  Result := Result + '}';
end;

function TDextSendGridEmailProvider.Scheme: string;
begin
  if FConfig.UseSSL then
    Result := 'https'
  else
    Result := 'http';
end;

function TDextSendGridEmailProvider.HostName: string;
var
  Endpoint: string;
begin
  Endpoint := Trim(FConfig.Endpoint);
  Endpoint := StringReplace(Endpoint, 'https://', '', [rfIgnoreCase]);
  Endpoint := StringReplace(Endpoint, 'http://', '', [rfIgnoreCase]);
  while Endpoint.EndsWith('/') do
    SetLength(Endpoint, Length(Endpoint) - 1);
  if Endpoint = '' then
    Endpoint := 'api.sendgrid.com';
  Result := Endpoint;
end;

function TDextSendGridEmailProvider.BaseUrl: string;
begin
  Result := Format('%s://%s', [Scheme, HostName]);
end;

constructor TDextSendGridEmailProvider.Create(const AConfig: TDextSendGridConfig);
begin
  inherited Create;
  FConfig := AConfig;
  if FConfig.Endpoint = '' then
    FConfig.Endpoint := 'api.sendgrid.com';
  if FConfig.ApiKey = '' then
    raise EDextEmailException.Create('SendGrid ApiKey is required');
end;

function TDextSendGridEmailProvider.SendAsync(
  const AMessage: TDextEmailMessage): TAsyncBuilder<TDextEmailSendResult>;
var
  Body: string;
  Client: TRestClient;
  Builder: TRestRequest;
begin
  Body := BuildMailSendJson(AMessage);
  Client := RestClient(BaseUrl).AllowSelfSigned(not FConfig.UseSSL);
  Builder := Client.Request(hmPOST, '/v3/mail/send')
    .Header('Authorization', 'Bearer ' + FConfig.ApiKey)
    .JsonBody(Body);
  Result := Builder.Execute
    .ThenBy<TDextEmailSendResult>(
      function(Resp: IRestResponse): TDextEmailSendResult
      var
        MsgId: string;
      begin
        if (Resp.StatusCode < 200) or (Resp.StatusCode >= 300) then
          raise EDextEmailException.CreateFmt('SendGrid HTTP %d: %s',
            [Resp.StatusCode, Resp.ContentString]);
        MsgId := Resp.GetHeader('X-Message-Id');
        if MsgId = '' then
          MsgId := Resp.GetHeader('x-message-id');
        Result.MessageId := MsgId;
      end);
end;

end.
