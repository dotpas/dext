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
{  S53 — AWS SQS provider (Query API + SigV4).                              }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Queue.Sqs;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Cloud.Queue,
  Dext.Threading.Async;

type
  /// <summary>SQS queue provider using the Query protocol and SigV4.</summary>
  TDextSqsQueueProvider = class(TInterfacedObject, IDextQueueProvider)
  private
    FConfig: TDextSqsConfig;
    function Scheme: string;
    function HostName: string;
    function BaseUrl: string;
    function FormEncode(const AName, AValue: string): string;
    function SignPost(const AFormBody: string): TAsyncBuilder<string>;
  public
    constructor Create(const AConfig: TDextSqsConfig);
    function SendAsync(const AQueueUrl, ABody: string): TAsyncBuilder<string>;
    function ReceiveAsync(const AQueueUrl: string; AMaxMessages: Integer = 1;
      AWaitSeconds: Integer = 0): TAsyncBuilder<TArray<TDextQueueMessage>>;
    function DeleteAsync(const AQueueUrl, AReceiptHandle: string): TAsyncBuilder<Boolean>;
    /// <summary>Parses ReceiveMessage XML (also used by unit tests).</summary>
    class function ParseReceiveMessages(const AXml: string): TArray<TDextQueueMessage>; static;
    class function ExtractTag(const AXml, ATag: string): string; static;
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

function TDextSqsQueueProvider.Scheme: string;
begin
  if FConfig.UseSSL then
    Result := 'https'
  else
    Result := 'http';
end;

function TDextSqsQueueProvider.HostName: string;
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
    Result := Format('sqs.%s.amazonaws.com', [FConfig.Region]);
end;

function TDextSqsQueueProvider.BaseUrl: string;
begin
  Result := Format('%s://%s', [Scheme, HostName]);
end;

function TDextSqsQueueProvider.FormEncode(const AName, AValue: string): string;
begin
  Result := TNetEncoding.URL.Encode(AName) + '=' + TNetEncoding.URL.Encode(AValue);
end;

constructor TDextSqsQueueProvider.Create(const AConfig: TDextSqsConfig);
begin
  inherited Create;
  FConfig := AConfig;
  if FConfig.Region = '' then
    FConfig.Region := 'us-east-1';
  if FConfig.AccessKey = '' then
    raise EDextQueueException.Create('SQS AccessKey is required');
  if FConfig.SecretKey = '' then
    raise EDextQueueException.Create('SQS SecretKey is required');
end;

function TDextSqsQueueProvider.SignPost(const AFormBody: string): TAsyncBuilder<string>;
var
  Request: TSigV4Request;
  Signed: TSigV4SignResult;
  Extra: IDictionary<string, string>;
  BodyBytes: TBytes;
  BodyStream: TBytesStream;
  Pair: TPair<string, string>;
  Client: TRestClient;
  Builder: TRestRequest;
  FormBody: string;
begin
  FormBody := AFormBody;
  BodyBytes := TEncoding.UTF8.GetBytes(FormBody);
  Extra := TCollections.CreateDictionary<string, string>;
  Extra.AddOrSetValue('content-type', 'application/x-www-form-urlencoded; charset=utf-8');

  Request.Method := 'POST';
  Request.CanonicalUri := '/';
  Request.CanonicalQueryString := '';
  Request.Host := HostName;
  Request.Region := FConfig.Region;
  Request.Service := 'sqs';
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
          raise EDextQueueException.CreateFmt('SQS HTTP %d: %s',
            [Resp.StatusCode, Resp.ContentString]);
        Result := Resp.ContentString;
      end);
end;

class function TDextSqsQueueProvider.ExtractTag(const AXml, ATag: string): string;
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

class function TDextSqsQueueProvider.ParseReceiveMessages(
  const AXml: string): TArray<TDextQueueMessage>;
var
  Remaining: string;
  BlockStart, BlockEnd: Integer;
  Block: string;
  Msg: TDextQueueMessage;
  List: TArray<TDextQueueMessage>;
begin
  SetLength(List, 0);
  Remaining := AXml;
  while True do
  begin
    BlockStart := Pos('<Message>', Remaining);
    if BlockStart = 0 then
      Break;
    BlockEnd := Pos('</Message>', Remaining);
    if BlockEnd = 0 then
      Break;
    Block := Copy(Remaining, BlockStart, BlockEnd - BlockStart + Length('</Message>'));
    Delete(Remaining, 1, BlockEnd + Length('</Message>') - 1);
    Msg := Default(TDextQueueMessage);
    Msg.MessageId := ExtractTag(Block, 'MessageId');
    Msg.ReceiptHandle := ExtractTag(Block, 'ReceiptHandle');
    Msg.Body := TNetEncoding.HTML.Decode(ExtractTag(Block, 'Body'));
    List := List + [Msg];
  end;
  Result := List;
end;

function TDextSqsQueueProvider.SendAsync(const AQueueUrl, ABody: string): TAsyncBuilder<string>;
var
  Form: string;
begin
  Form := FormEncode('Action', 'SendMessage') + '&' +
    FormEncode('Version', '2012-11-05') + '&' +
    FormEncode('QueueUrl', AQueueUrl) + '&' +
    FormEncode('MessageBody', ABody);
  Result := SignPost(Form)
    .ThenBy<string>(
      function(Xml: string): string
      begin
        Result := ExtractTag(Xml, 'MessageId');
        if Result = '' then
          raise EDextQueueException.Create('SQS SendMessage missing MessageId');
      end);
end;

function TDextSqsQueueProvider.ReceiveAsync(const AQueueUrl: string; AMaxMessages,
  AWaitSeconds: Integer): TAsyncBuilder<TArray<TDextQueueMessage>>;
var
  Form: string;
  MaxMessages: Integer;
  WaitSeconds: Integer;
begin
  MaxMessages := AMaxMessages;
  if MaxMessages < 1 then
    MaxMessages := 1;
  if MaxMessages > 10 then
    MaxMessages := 10;
  WaitSeconds := AWaitSeconds;
  if WaitSeconds < 0 then
    WaitSeconds := 0;
  Form := FormEncode('Action', 'ReceiveMessage') + '&' +
    FormEncode('Version', '2012-11-05') + '&' +
    FormEncode('QueueUrl', AQueueUrl) + '&' +
    FormEncode('MaxNumberOfMessages', IntToStr(MaxMessages)) + '&' +
    FormEncode('WaitTimeSeconds', IntToStr(WaitSeconds));
  Result := SignPost(Form)
    .ThenBy<TArray<TDextQueueMessage>>(
      function(Xml: string): TArray<TDextQueueMessage>
      begin
        Result := ParseReceiveMessages(Xml);
      end);
end;

function TDextSqsQueueProvider.DeleteAsync(const AQueueUrl,
  AReceiptHandle: string): TAsyncBuilder<Boolean>;
var
  Form: string;
begin
  Form := FormEncode('Action', 'DeleteMessage') + '&' +
    FormEncode('Version', '2012-11-05') + '&' +
    FormEncode('QueueUrl', AQueueUrl) + '&' +
    FormEncode('ReceiptHandle', AReceiptHandle);
  Result := SignPost(Form)
    .ThenBy<Boolean>(
      function(Xml: string): Boolean
      begin
        Result := True;
      end);
end;

end.
