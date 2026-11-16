{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S79 — MapAIChat endpoint helper.                                         }
{                                                                           }
{***************************************************************************}
unit Dext.AI.Web;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Web.Interfaces,
  Dext.Web.Builder,
  Dext.Web.Results,
  Dext.DI.Interfaces,
  Dext.AI.Chat,
  Dext.AI.Agent.Contracts;

type
  /// <summary>Application builder helpers for AI HTTP endpoints.</summary>
  TDextAIWebExtensions = class
  public
    /// <summary>
    ///   Maps <c>POST {path}</c> expecting JSON <c>{"message":"..."}</c> and
    ///   answering with <c>{"answer":"...","success":true}</c> via <see cref="IDextAIChat"/>.
    /// </summary>
    class function MapAIChat(const AApp: IApplicationBuilder;
      const APath: string = '/ai/chat'): IApplicationBuilder; static;
  end;

implementation

uses
  System.JSON,
  Dext.DI.Core;

function ReadRequestBody(AContext: IHttpContext): string;
var
  Stream: TStream;
  Bytes: TBytes;
begin
  Result := '';
  Stream := AContext.Request.Body;
  if (Stream = nil) or (Stream.Size = 0) then
    Exit;
  Stream.Position := 0;
  SetLength(Bytes, Stream.Size - Stream.Position);
  if Length(Bytes) = 0 then
    Exit;
  Stream.ReadBuffer(Bytes[0], Length(Bytes));
  Result := TEncoding.UTF8.GetString(Bytes);
end;

function ExtractMessage(const ABody: string): string;
var
  Root: TJSONValue;
  Obj: TJSONObject;
  Value: TJSONValue;
begin
  Result := '';
  if Trim(ABody) = '' then
    Exit;
  Root := TJSONObject.ParseJSONValue(ABody);
  if Root = nil then
    Exit;
  try
    if Root is TJSONObject then
    begin
      Obj := TJSONObject(Root);
      if Obj.TryGetValue('message', Value) then
        Result := Value.Value
      else if Obj.TryGetValue('prompt', Value) then
        Result := Value.Value
      else if Obj.TryGetValue('input', Value) then
        Result := Value.Value;
    end;
  finally
    Root.Free;
  end;
end;

function JsonEscape(const AText: string): string;
begin
  Result := AText.Replace('\', '\\', [rfReplaceAll])
    .Replace('"', '\"', [rfReplaceAll])
    .Replace(#13#10, '\n', [rfReplaceAll])
    .Replace(#10, '\n', [rfReplaceAll])
    .Replace(#13, '\n', [rfReplaceAll]);
end;

{ TDextAIWebExtensions }

class function TDextAIWebExtensions.MapAIChat(const AApp: IApplicationBuilder;
  const APath: string): IApplicationBuilder;
var
  Path: string;
begin
  if AApp = nil then
    raise EArgumentNilException.Create('AApp');
  Path := APath;
  if Path = '' then
    Path := '/ai/chat';

  Result := AApp.MapPost(Path,
    procedure(AContext: IHttpContext)
    var
      Chat: IDextAIChat;
      Body: string;
      Message: string;
      AgentResult: TAgentResult;
      Payload: string;
    begin
      Chat := TDextServices.GetService<IDextAIChat>(AContext.Services);
      if Chat = nil then
      begin
        Results.StatusCode(500, '{"error":"IDextAIChat not registered. Call AddDextAI."}')
          .Execute(AContext);
        Exit;
      end;

      Body := ReadRequestBody(AContext);
      Message := ExtractMessage(Body);
      if Message = '' then
      begin
        Results.StatusCode(400, '{"error":"JSON body must include message"}')
          .Execute(AContext);
        Exit;
      end;

      AgentResult := Chat.Chat(Message);
      if AgentResult.Success then
        Payload := Format('{"answer":"%s","success":true,"iterations":%d}',
          [JsonEscape(AgentResult.FinalAnswer), AgentResult.Iterations])
      else
        Payload := Format('{"answer":"","success":false,"error":"%s","iterations":%d}',
          [JsonEscape(AgentResult.ErrorMsg), AgentResult.Iterations]);
      Results.Json(Payload).Execute(AContext);
    end);
end;

end.
