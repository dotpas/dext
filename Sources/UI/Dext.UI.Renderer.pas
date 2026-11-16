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
{  S86 — Renderer contract + in-memory renderer for tests.                  }
{                                                                           }
{***************************************************************************}
unit Dext.UI.Renderer;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections,
  Dext.UI.Widgets;

type
  /// <summary>Which concrete UI backend AddDextUI should register.</summary>
  TDextUiBackend = (
    ubMemory,
    ubVcl
    // ubFmx, ubSkia, ubWeb — reserved
  );

  /// <summary>Pluggable backend for a <see cref="TUiWidget"/> tree.</summary>
  IDextUiRenderer = interface
    ['{A8A28601-8600-4B11-9C01-ABCDEF000086}']
    /// <summary>
    ///   Mounts <paramref name="ARoot"/> into <paramref name="AHost"/>.
    ///   For VCL, host is a <c>TWinControl</c>; memory renderer ignores host.
    /// </summary>
    procedure Mount(AHost: TObject; ARoot: TUiWidget);
    /// <summary>Backend name (<c>memory</c>, <c>vcl</c>, …).</summary>
    function BackendName: string;
    /// <summary>Debug/description of the last mounted tree (memory) or host name.</summary>
    function Describe: string;
  end;

  /// <summary>
  ///   Captures a textual tree — the mandatory test/fallback renderer so unused
  ///   VCL/FMX packages are not required to validate the DSL.
  /// </summary>
  TMemoryUiRenderer = class(TInterfacedObject, IDextUiRenderer)
  private
    FDescription: string;
    procedure AppendNode(const ABuilder: TStringBuilder; ANode: TUiWidget; ADepth: Integer);
  public
    procedure Mount(AHost: TObject; ARoot: TUiWidget);
    function BackendName: string;
    function Describe: string;
  end;

implementation

{ TMemoryUiRenderer }

function TMemoryUiRenderer.BackendName: string;
begin
  Result := 'memory';
end;

function TMemoryUiRenderer.Describe: string;
begin
  Result := FDescription;
end;

procedure TMemoryUiRenderer.AppendNode(const ABuilder: TStringBuilder; ANode: TUiWidget;
  ADepth: Integer);
var
  Indent: string;
  Index: Integer;
  KindName: string;
begin
  if ANode = nil then
    Exit;
  Indent := StringOfChar(' ', ADepth * 2);
  case ANode.Kind of
    uwColumn: KindName := 'Column';
    uwRow: KindName := 'Row';
    uwText: KindName := 'Text';
    uwButton: KindName := 'Button';
    uwTextField: KindName := 'TextField';
    uwList: KindName := 'List';
  else
    KindName := 'Widget';
  end;

  ABuilder.Append(Indent).Append(KindName);
  if ANode.Caption <> '' then
    ABuilder.Append('("').Append(ANode.Caption).Append('")');
  if ANode.Key <> '' then
    ABuilder.Append('[').Append(ANode.Key).Append(']');
  if ANode.ClickId <> '' then
    ABuilder.Append('{').Append(ANode.ClickId).Append('}');
  ABuilder.AppendLine;

  if ANode.Kind = uwList then
    for Index := 0 to High(ANode.Items) do
      ABuilder.Append(Indent).Append('  - ').AppendLine(ANode.Items[Index]);

  for Index := 0 to ANode.Children.Count - 1 do
    AppendNode(ABuilder, ANode.Children[Index], ADepth + 1);
end;

procedure TMemoryUiRenderer.Mount(AHost: TObject; ARoot: TUiWidget);
var
  Builder: TStringBuilder;
begin
  Builder := TStringBuilder.Create;
  try
    AppendNode(Builder, ARoot, 0);
    FDescription := Builder.ToString.Trim;
  finally
    Builder.Free;
  end;
end;

end.
