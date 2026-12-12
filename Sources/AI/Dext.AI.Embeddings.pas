{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S79/S82 — Embeddings contract + deterministic memory stub (no cloud).    }
{                                                                           }
{***************************************************************************}
unit Dext.AI.Embeddings;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.DI.Interfaces,
  Dext.DI.Core;

type
  /// <summary>Produces dense vectors for text (RAG / vector search).</summary>
  IDextEmbeddings = interface
    ['{B79E0101-2222-4333-8444-555566667801}']
    /// <summary>Embedding dimensionality.</summary>
    function GetDimensions: Integer;
    /// <summary>Embeds one string into a float vector.</summary>
    function Embed(const AText: string): TArray<Double>;
    property Dimensions: Integer read GetDimensions;
  end;

  /// <summary>
  ///   Deterministic bag-of-hashes embedding for unit tests and local RAG stubs.
  ///   Not a production model — swap via DI for a live provider later.
  /// </summary>
  THashEmbeddings = class(TInterfacedObject, IDextEmbeddings)
  private
    FDimensions: Integer;
  public
    constructor Create(ADimensions: Integer = 32);
    function GetDimensions: Integer;
    function Embed(const AText: string): TArray<Double>;
  end;

  /// <summary>DI helpers for embeddings.</summary>
  TDextEmbeddingsExtensions = class
  public
    /// <summary>Registers <see cref="THashEmbeddings"/> as <see cref="IDextEmbeddings"/>.</summary>
    class function AddDextEmbeddings(const AServices: IServiceCollection;
      ADimensions: Integer = 32): IServiceCollection; static;
  end;

implementation

uses
  System.Character,
  System.Math,
  System.TypInfo;

{ THashEmbeddings }

constructor THashEmbeddings.Create(ADimensions: Integer);
begin
  inherited Create;
  if ADimensions < 4 then
    ADimensions := 4;
  FDimensions := ADimensions;
end;

function THashEmbeddings.GetDimensions: Integer;
begin
  Result := FDimensions;
end;

function THashEmbeddings.Embed(const AText: string): TArray<Double>;
var
  Tokens: TArray<string>;
  Token: string;
  Current: string;
  Ch: Char;
  Hash: Cardinal;
  Idx: Integer;
  Norm: Double;
  I: Integer;
  List: TArray<string>;
  Count: Integer;
begin
  SetLength(Result, FDimensions);
  for I := 0 to High(Result) do
    Result[I] := 0;

  Current := '';
  Count := 0;
  SetLength(List, 0);
  for Ch in AText.ToLower do
  begin
    if Ch.IsLetterOrDigit then
      Current := Current + Ch
    else if Current <> '' then
    begin
      SetLength(List, Count + 1);
      List[Count] := Current;
      Inc(Count);
      Current := '';
    end;
  end;
  if Current <> '' then
  begin
    SetLength(List, Count + 1);
    List[Count] := Current;
  end;
  Tokens := List;

  for Token in Tokens do
  begin
    Hash := 2166136261;
    for I := 1 to Length(Token) do
      Hash := (Hash xor Ord(Token[I])) * 16777619;
    Idx := Integer(Hash mod Cardinal(FDimensions));
    Result[Idx] := Result[Idx] + 1.0;
    // lightly spread to neighbor for smoother cosine
    Result[(Idx + 1) mod FDimensions] := Result[(Idx + 1) mod FDimensions] + 0.25;
  end;

  Norm := 0;
  for I := 0 to High(Result) do
    Norm := Norm + Result[I] * Result[I];
  Norm := Sqrt(Norm);
  if Norm > 0 then
    for I := 0 to High(Result) do
      Result[I] := Result[I] / Norm;
end;

{ TDextEmbeddingsExtensions }

class function TDextEmbeddingsExtensions.AddDextEmbeddings(
  const AServices: IServiceCollection; ADimensions: Integer): IServiceCollection;
begin
  if AServices = nil then
    raise EArgumentNilException.Create('AServices');
  AServices.AddSingleton(
    TServiceType.FromInterface(TypeInfo(IDextEmbeddings)),
    THashEmbeddings.Create(ADimensions));
  Result := AServices;
end;

end.
