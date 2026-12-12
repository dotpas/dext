{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S79 — Token streaming via Hubs (StreamItem-shaped events).               }
{                                                                           }
{***************************************************************************}
unit Dext.AI.Hubs.Streaming;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections,
  Dext.AI.Agent.Contracts,
  Dext.AI.Chat;

type
  /// <summary>One streamed token / done / error event for Hub clients.</summary>
  TAiHubStreamEvent = record
    Kind: string; // token | done | error
    Data: string;
  end;

  TAiHubStreamSink = reference to procedure(const AEvent: TAiHubStreamEvent);

  /// <summary>
  ///   Bridges <see cref="IDextAIChat"/> streaming onto Hub StreamItem callbacks.
  ///   Unit path records events without a live Hub connection.
  /// </summary>
  TDextAIHubStreamer = class
  private
    FEvents: IList<TAiHubStreamEvent>;
  public
    constructor Create;
    /// <summary>Splits <paramref name="AText"/> into token events then done.</summary>
    procedure StreamText(const AText: string; const ASink: TAiHubStreamSink = nil);
    /// <summary>Streams an AI chat answer as Hub token events.</summary>
    procedure StreamChat(const AChat: IDextAIChat; const AMessage: string;
      const ASink: TAiHubStreamSink = nil);
    property Events: IList<TAiHubStreamEvent> read FEvents;
  end;

implementation

constructor TDextAIHubStreamer.Create;
begin
  inherited Create;
  FEvents := TCollections.CreateList<TAiHubStreamEvent>;
end;

procedure TDextAIHubStreamer.StreamText(const AText: string;
  const ASink: TAiHubStreamSink);
var
  Parts: TArray<string>;
  Part: string;
  Ev: TAiHubStreamEvent;
begin
  Parts := AText.Split([' '], TStringSplitOptions.ExcludeEmpty);
  for Part in Parts do
  begin
    Ev.Kind := 'token';
    Ev.Data := Part;
    FEvents.Add(Ev);
    if Assigned(ASink) then
      ASink(Ev);
  end;
  Ev.Kind := 'done';
  Ev.Data := '';
  FEvents.Add(Ev);
  if Assigned(ASink) then
    ASink(Ev);
end;

procedure TDextAIHubStreamer.StreamChat(const AChat: IDextAIChat;
  const AMessage: string; const ASink: TAiHubStreamSink);
var
  ResultChat: TAgentResult;
begin
  if AChat = nil then
  begin
    StreamText('', ASink);
    Exit;
  end;
  ResultChat := AChat.Chat(AMessage);
  StreamText(ResultChat.FinalAnswer, ASink);
end;

end.
