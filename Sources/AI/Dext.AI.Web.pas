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
{  S79 — MapAIChat / MapAIChatStream endpoint helpers.                      }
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
  Dext.AI.Agent.Contracts,
  Dext.AI.Streaming;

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
    /// <summary>
    ///   Maps <c>POST {path}</c> that streams SSE events:
    ///   <c>token</c>, then <c>done</c> (or <c>error</c>).
    /// </summary>
    class function MapAIChatStream(const AApp: IApplicationBuilder;
      const APath: string = '/ai/chat/stream'): IApplicationBuilder; static;
  end;

implementation

uses
  System.JSON,
  Dext.DI.Core,
  Dext.Web.Indy;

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

procedure ConfigureChatSse(const AResponse: IHttpResponse);
begin
  AResponse.SetContentType('text/event-stream; charset=utf-8');
  AResponse.AddHeader('Cache-Control', 'no-cache');
  AResponse.AddHeader('Connection', 'keep-alive');
  AResponse.AddHeader('X-Accel-Buffering', 'no');
end;

procedure BeginChatSse(const AResponse: IHttpResponse);
begin
  ConfigureChatSse(AResponse);
  if AResponse is TDextIndyHttpResponse then
    TDextIndyHttpResponse(AResponse).BeginStreamingResponse;
end;

procedure WriteSseAndFlush(const AResponse: IHttpResponse; const APayload: string);
begin
  AResponse.Write(APayload);
  AResponse.Flush;
end;

procedure EndChatSse(const AResponse: IHttpResponse);
begin
  if AResponse is TDextIndyHttpResponse then
    TDextIndyHttpResponse(AResponse).EndStreamingResponse;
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
          [TDextAIStream.EscapeJson(AgentResult.FinalAnswer), AgentResult.Iterations])
      else
        Payload := Format('{"answer":"","success":false,"error":"%s","iterations":%d}',
          [TDextAIStream.EscapeJson(AgentResult.ErrorMsg), AgentResult.Iterations]);
      Results.Json(Payload).Execute(AContext);
    end);
end;

class function TDextAIWebExtensions.MapAIChatStream(const AApp: IApplicationBuilder;
  const APath: string): IApplicationBuilder;
var
  Path: string;
begin
  if AApp = nil then
    raise EArgumentNilException.Create('AApp');
  Path := APath;
  if Path = '' then
    Path := '/ai/chat/stream';

  Result := AApp.MapPost(Path,
    procedure(AContext: IHttpContext)
    var
      Chat: IDextAIChat;
      Body: string;
      Message: string;
      AgentResult: TAgentResult;
      Response: IHttpResponse;
    begin
      Response := AContext.Response;
      Chat := TDextServices.GetService<IDextAIChat>(AContext.Services);
      if Chat = nil then
      begin
        BeginChatSse(Response);
        try
          WriteSseAndFlush(Response,
            TDextAIStream.FormatErrorEvent('IDextAIChat not registered. Call AddDextAI.'));
        finally
          EndChatSse(Response);
        end;
        Exit;
      end;

      Body := ReadRequestBody(AContext);
      Message := ExtractMessage(Body);
      if Message = '' then
      begin
        BeginChatSse(Response);
        try
          WriteSseAndFlush(Response,
            TDextAIStream.FormatErrorEvent('JSON body must include message'));
        finally
          EndChatSse(Response);
        end;
        Exit;
      end;

      BeginChatSse(Response);
      try
        AgentResult := Chat.ChatStream(Message,
          procedure(const AToken: string)
          begin
            WriteSseAndFlush(Response, TDextAIStream.FormatTokenEvent(AToken));
          end);

        WriteSseAndFlush(Response,
          TDextAIStream.FormatDoneEvent(AgentResult.FinalAnswer, AgentResult.Success,
            AgentResult.Iterations, AgentResult.ErrorMsg));
      finally
        EndChatSse(Response);
      end;
    end);
end;

end.
