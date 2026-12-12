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
{  S79 — Token streaming helpers (SSE framing + chunk emission).            }
{                                                                           }
{***************************************************************************}
unit Dext.AI.Streaming;

{$I Dext.inc}

interface

uses
  System.SysUtils;

type
  /// <summary>Called once per streamed token. Final empty call is not used —
  /// callers observe completion via the returned <c>TAgentResult</c>.</summary>
  TAITokenCallback = reference to procedure(const AToken: string);

  /// <summary>SSE framing and word-chunk emission for AI chat streaming.</summary>
  TDextAIStream = class
  public
    /// <summary>Splits text into whitespace-separated tokens (keeps separators
    /// attached to the following word where practical).</summary>
    class function Tokenize(const AText: string): TArray<string>; static;
    /// <summary>Invokes <paramref name="AOnToken"/> for each token in order.</summary>
    class procedure EmitTokens(const AText: string; const AOnToken: TAITokenCallback); static;
    class function EscapeJson(const AText: string): string; static;
    class function FormatSseEvent(const AEvent, AData: string): string; static;
    class function FormatTokenEvent(const AToken: string): string; static;
    class function FormatDoneEvent(const AAnswer: string; ASuccess: Boolean;
      AIterations: Integer; const AError: string = ''): string; static;
    class function FormatErrorEvent(const AError: string): string; static;
  end;

implementation

{ TDextAIStream }

class function TDextAIStream.EscapeJson(const AText: string): string;
begin
  Result := AText.Replace('\', '\\', [rfReplaceAll])
    .Replace('"', '\"', [rfReplaceAll])
    .Replace(#13#10, '\n', [rfReplaceAll])
    .Replace(#10, '\n', [rfReplaceAll])
    .Replace(#13, '\n', [rfReplaceAll]);
end;

class function TDextAIStream.Tokenize(const AText: string): TArray<string>;
var
  List: TArray<string>;
  Start, Index, Len: Integer;
  Ch: Char;
  Count: Integer;
begin
  SetLength(List, 0);
  Len := Length(AText);
  if Len = 0 then
    Exit(List);

  Start := 1;
  Count := 0;
  Index := 1;
  while Index <= Len do
  begin
    Ch := AText[Index];
    if (Ch = ' ') or (Ch = #9) or (Ch = #10) or (Ch = #13) then
    begin
      if Index > Start then
      begin
        Inc(Count);
        SetLength(List, Count);
        List[Count - 1] := Copy(AText, Start, Index - Start);
      end;
      // Keep a single space token so clients can reconstruct spacing.
      if Ch = ' ' then
      begin
        Inc(Count);
        SetLength(List, Count);
        List[Count - 1] := ' ';
      end;
      Start := Index + 1;
    end;
    Inc(Index);
  end;
  if Start <= Len then
  begin
    Inc(Count);
    SetLength(List, Count);
    List[Count - 1] := Copy(AText, Start, Len - Start + 1);
  end;
  Result := List;
end;

class procedure TDextAIStream.EmitTokens(const AText: string;
  const AOnToken: TAITokenCallback);
var
  Tokens: TArray<string>;
  Token: string;
begin
  if not Assigned(AOnToken) then
    Exit;
  Tokens := Tokenize(AText);
  for Token in Tokens do
    if Token <> '' then
      AOnToken(Token);
end;

class function TDextAIStream.FormatSseEvent(const AEvent, AData: string): string;
begin
  Result := 'event: ' + AEvent + #10 + 'data: ' + AData + #10#10;
end;

class function TDextAIStream.FormatTokenEvent(const AToken: string): string;
begin
  Result := FormatSseEvent('token',
    Format('{"token":"%s"}', [EscapeJson(AToken)]));
end;

class function TDextAIStream.FormatDoneEvent(const AAnswer: string;
  ASuccess: Boolean; AIterations: Integer; const AError: string): string;
begin
  if ASuccess then
    Result := FormatSseEvent('done',
      Format('{"answer":"%s","success":true,"iterations":%d}',
        [EscapeJson(AAnswer), AIterations]))
  else
    Result := FormatSseEvent('done',
      Format('{"answer":"","success":false,"error":"%s","iterations":%d}',
        [EscapeJson(AError), AIterations]));
end;

class function TDextAIStream.FormatErrorEvent(const AError: string): string;
begin
  Result := FormatSseEvent('error',
    Format('{"error":"%s"}', [EscapeJson(AError)]));
end;

end.
