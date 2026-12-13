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
{  S53 — AWS SES provider (Query API SendEmail + SigV4).                    }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Email.Ses;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Cloud.Email,
  Dext.Threading.Async;

type
  /// <summary>SES email provider using the Query protocol and SigV4.</summary>
  TDextSesEmailProvider = class(TInterfacedObject, IDextEmailProvider)
  private
    FConfig: TDextSesConfig;
    function Scheme: string;
    function HostName: string;
    function BaseUrl: string;
    function SignPost(const AFormBody: string): TAsyncBuilder<string>;
  public
    constructor Create(const AConfig: TDextSesConfig);
    function SendAsync(const AMessage: TDextEmailMessage): TAsyncBuilder<TDextEmailSendResult>;
    class function FormEncode(const AName, AValue: string): string; static;
    class function AppendAddresses(const APrefix: string; const AAddresses: TArray<string>;
      var AForm: string): Integer; static;
    /// <summary>Extracts a simple XML tag value (tests + MessageId).</summary>
    class function ExtractTag(const AXml, ATag: string): string; static;
    /// <summary>Builds the form body for SendEmail (tests).</summary>
    class function BuildSendEmailForm(const AMessage: TDextEmailMessage): string; static;
  end;

implementation

uses
  System.DateUtils,
  System.NetEncoding,
  System.StrUtils,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Cloud.Aws.SigV4,
  Dext.Net.RestClient,
  Dext.Net.RestRequest;

function TDextSesEmailProvider.Scheme: string;
begin
  if FConfig.UseSSL then
    Result := 'https'
  else
    Result := 'http';
end;

function TDextSesEmailProvider.HostName: string;
var
  Endpoint: string;
begin
  Endpoint := Trim(FConfig.Endpoint);
  Endpoint := StringReplace(Endpoint, 'https://', '', [rfIgnoreCase]);
  Endpoint := StringReplace(Endpoint, 'http://', '', [rfIgnoreCase]);
  while Endpoint.EndsWith('/') do
    SetLength(Endpoint, Length(Endpoint) - 1);
  if Endpoint <> '' then
    Result := Endpoint
  else
    Result := Format('email.%s.amazonaws.com', [FConfig.Region]);
end;

function TDextSesEmailProvider.BaseUrl: string;
begin
  Result := Format('%s://%s', [Scheme, HostName]);
end;

class function TDextSesEmailProvider.FormEncode(const AName, AValue: string): string;
begin
  Result := TNetEncoding.URL.Encode(AName) + '=' + TNetEncoding.URL.Encode(AValue);
end;

constructor TDextSesEmailProvider.Create(const AConfig: TDextSesConfig);
begin
  inherited Create;
  FConfig := AConfig;
  if FConfig.Region = '' then
    FConfig.Region := 'us-east-1';
  if FConfig.AccessKey = '' then
    raise EDextEmailException.Create('SES AccessKey is required');
  if FConfig.SecretKey = '' then
    raise EDextEmailException.Create('SES SecretKey is required');
end;

class function TDextSesEmailProvider.AppendAddresses(const APrefix: string;
  const AAddresses: TArray<string>; var AForm: string): Integer;
var
  i: Integer;
  Addr: string;
begin
  Result := 0;
  for i := 0 to High(AAddresses) do
  begin
    Addr := Trim(AAddresses[i]);
    if Addr = '' then
      Continue;
    Inc(Result);
    if AForm <> '' then
      AForm := AForm + '&';
    AForm := AForm + FormEncode(Format('%s.member.%d', [APrefix, Result]), Addr);
  end;
end;

class function TDextSesEmailProvider.BuildSendEmailForm(
  const AMessage: TDextEmailMessage): string;
var
  Form: string;
  Count: Integer;
begin
  Form := FormEncode('Action', 'SendEmail') + '&' +
    FormEncode('Version', '2010-12-01') + '&' +
    FormEncode('Source', AMessage.FromAddress) + '&' +
    FormEncode('Message.Subject.Data', AMessage.Subject) + '&' +
    FormEncode('Message.Subject.Charset', 'UTF-8');
  if AMessage.TextBody <> '' then
  begin
    Form := Form + '&' + FormEncode('Message.Body.Text.Data', AMessage.TextBody);
    Form := Form + '&' + FormEncode('Message.Body.Text.Charset', 'UTF-8');
  end;
  if AMessage.HtmlBody <> '' then
  begin
    Form := Form + '&' + FormEncode('Message.Body.Html.Data', AMessage.HtmlBody);
    Form := Form + '&' + FormEncode('Message.Body.Html.Charset', 'UTF-8');
  end;
  if AMessage.ReplyToAddress <> '' then
    Form := Form + '&' + FormEncode('ReplyToAddresses.member.1', AMessage.ReplyToAddress);
  Count := AppendAddresses('Destination.ToAddresses', AMessage.ToAddresses, Form);
  if Count = 0 then
    raise EDextEmailException.Create('SES SendEmail requires at least one To address');
  AppendAddresses('Destination.CcAddresses', AMessage.CcAddresses, Form);
  AppendAddresses('Destination.BccAddresses', AMessage.BccAddresses, Form);
  Result := Form;
end;

function TDextSesEmailProvider.SignPost(const AFormBody: string): TAsyncBuilder<string>;
var
  Request: TSigV4Request;
  Signed: TSigV4SignResult;
  Extra: IDictionary<string, string>;
  BodyBytes: TBytes;
  BodyStream: TBytesStream;
  Pair: TPair<string, string>;
  Client: TRestClient;
  Builder: TRestRequest;
begin
  BodyBytes := TEncoding.UTF8.GetBytes(AFormBody);
  Extra := TCollections.CreateDictionary<string, string>;
  Extra.AddOrSetValue('content-type', 'application/x-www-form-urlencoded; charset=utf-8');

  Request.Method := 'POST';
  Request.CanonicalUri := '/';
  Request.CanonicalQueryString := '';
  Request.Host := HostName;
  Request.Region := FConfig.Region;
  Request.Service := 'ses';
  Request.AccessKey := FConfig.AccessKey;
  Request.SecretKey := FConfig.SecretKey;
  Request.RequestTimeUtc := TTimeZone.Local.ToUniversalTime(Now);
  Request.PayloadHashHex := TDextAwsSigV4.HashPayloadHex(BodyBytes);
  Request.ExtraHeaders := Extra;
  Signed := TDextAwsSigV4.Sign(Request);

  BodyStream := TBytesStream.Create(BodyBytes);
  Client := RestClient(BaseUrl).AllowSelfSigned(not FConfig.UseSSL);
  Builder := Client.Request(hmPOST, '/');
  for Pair in Signed.Headers do
  begin
    if SameText(Pair.Key, 'host') then
      Continue;
    Builder := Builder.Header(Pair.Key, Pair.Value);
  end;
  Builder := Builder.Body(BodyStream, True);
  Result := Builder.Execute
    .ThenBy<string>(
      function(Resp: IRestResponse): string
      begin
        if (Resp.StatusCode < 200) or (Resp.StatusCode >= 300) then
          raise EDextEmailException.CreateFmt('SES HTTP %d: %s',
            [Resp.StatusCode, Resp.ContentString]);
        Result := Resp.ContentString;
      end);
end;

class function TDextSesEmailProvider.ExtractTag(const AXml, ATag: string): string;
var
  OpenTag, CloseTag: string;
  StartPos, EndPos: Integer;
begin
  OpenTag := '<' + ATag + '>';
  CloseTag := '</' + ATag + '>';
  StartPos := Pos(OpenTag, AXml);
  if StartPos = 0 then
    Exit('');
  StartPos := StartPos + Length(OpenTag);
  EndPos := PosEx(CloseTag, AXml, StartPos);
  if EndPos = 0 then
    Exit('');
  Result := Copy(AXml, StartPos, EndPos - StartPos);
end;

function TDextSesEmailProvider.SendAsync(
  const AMessage: TDextEmailMessage): TAsyncBuilder<TDextEmailSendResult>;
var
  Form: string;
begin
  if Trim(AMessage.FromAddress) = '' then
    raise EDextEmailException.Create('SES FromAddress is required');
  if (AMessage.TextBody = '') and (AMessage.HtmlBody = '') then
    raise EDextEmailException.Create('SES TextBody or HtmlBody is required');
  Form := BuildSendEmailForm(AMessage);
  Result := SignPost(Form)
    .ThenBy<TDextEmailSendResult>(
      function(Xml: string): TDextEmailSendResult
      begin
        Result.MessageId := ExtractTag(Xml, 'MessageId');
        if Result.MessageId = '' then
          raise EDextEmailException.Create('SES SendEmail missing MessageId');
      end);
end;

end.
