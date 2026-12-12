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
{  S79 — MCP bridge: domain/DataAPI tools with auth policy.                 }
{                                                                           }
{***************************************************************************}
unit Dext.AI.MCP.Bridge;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Core.Json.NextGen,
  Dext.Collections,
  Dext.AI.MCP.Types,
  Dext.AI.MCP.Protocol,
  Dext.AI.MCP.Tools,
  Dext.AI.MCP.Server;

type
  /// <summary>Principal name attached to a bridged tool call (header/token stub).</summary>
  TMCPBridgeContext = record
    Principal: string;
    class function Anonymous: TMCPBridgeContext; static;
    class function ForPrincipal(const APrincipal: string): TMCPBridgeContext; static;
  end;

  /// <summary>Auth gate for bridged tools.</summary>
  IMCPAuthPolicy = interface
    ['{B79C0101-2222-4333-8444-555566667701}']
    function Allow(const AToolName: string; const AContext: TMCPBridgeContext): Boolean;
  end;

  /// <summary>Always allows.</summary>
  TMCPAllowAllPolicy = class(TInterfacedObject, IMCPAuthPolicy)
  public
    function Allow(const AToolName: string; const AContext: TMCPBridgeContext): Boolean;
  end;

  /// <summary>Always denies.</summary>
  TMCPDenyAllPolicy = class(TInterfacedObject, IMCPAuthPolicy)
  public
    function Allow(const AToolName: string; const AContext: TMCPBridgeContext): Boolean;
  end;

  /// <summary>Allows only listed principals (case-insensitive).</summary>
  TMCPNamedAllowPolicy = class(TInterfacedObject, IMCPAuthPolicy)
  private
    FPrincipals: IList<string>;
  public
    constructor Create(const APrincipals: TArray<string>);
    function Allow(const AToolName: string; const AContext: TMCPBridgeContext): Boolean;
  end;

  /// <summary>Domain service handler returning JSON text.</summary>
  TMCPDomainHandler = reference to function(const Args: TJsonObject;
    const AContext: TMCPBridgeContext): string; // Args may be nil

  /// <summary>DataAPI-style list/get handlers.</summary>
  TMCPDataApiListHandler = reference to function(const AFilter: string;
    const AContext: TMCPBridgeContext): string;
  TMCPDataApiGetHandler = reference to function(const AId: string;
    const AContext: TMCPBridgeContext): string;

  /// <summary>
  ///   Registers domain callbacks and DataAPI list/get tools onto an MCP server
  ///   with an auth policy. Context principal defaults to anonymous unless set
  ///   via <see cref="DefaultContext"/>.
  /// </summary>
  TMCPDomainBridge = class
  private
    FServer: TMCPServer;
    FPolicy: IMCPAuthPolicy;
    FContext: TMCPBridgeContext;
    function Wrap(const AToolName: string;
      const AHandler: TMCPDomainHandler): TMCPToolResultCallback;
  public
    constructor Create(AServer: TMCPServer; const APolicy: IMCPAuthPolicy);
    /// <summary>Registers a single domain tool.</summary>
    procedure MapTool(const AName, ADescription: string;
      const AHandler: TMCPDomainHandler); overload;
    procedure MapTool(const AName, ADescription, AParamName, AParamDesc: string;
      const AHandler: TMCPDomainHandler); overload;
    /// <summary>
    ///   Registers <c>{resource}.list</c> and <c>{resource}.get</c> tools
    ///   (DataAPI-shaped MCP surface).
    /// </summary>
    procedure MapDataApi(const AResource: string;
      const AList: TMCPDataApiListHandler;
      const AGet: TMCPDataApiGetHandler);
    property DefaultContext: TMCPBridgeContext read FContext write FContext;
    property Policy: IMCPAuthPolicy read FPolicy;
  end;

implementation

{ TMCPBridgeContext }

class function TMCPBridgeContext.Anonymous: TMCPBridgeContext;
begin
  Result.Principal := '';
end;

class function TMCPBridgeContext.ForPrincipal(const APrincipal: string): TMCPBridgeContext;
begin
  Result.Principal := APrincipal;
end;

{ TMCPAllowAllPolicy }

function TMCPAllowAllPolicy.Allow(const AToolName: string;
  const AContext: TMCPBridgeContext): Boolean;
begin
  Result := True;
end;

{ TMCPDenyAllPolicy }

function TMCPDenyAllPolicy.Allow(const AToolName: string;
  const AContext: TMCPBridgeContext): Boolean;
begin
  Result := False;
end;

{ TMCPNamedAllowPolicy }

constructor TMCPNamedAllowPolicy.Create(const APrincipals: TArray<string>);
var
  P: string;
begin
  inherited Create;
  FPrincipals := TCollections.CreateList<string>;
  for P in APrincipals do
    FPrincipals.Add(P.ToLower);
end;

function TMCPNamedAllowPolicy.Allow(const AToolName: string;
  const AContext: TMCPBridgeContext): Boolean;
begin
  Result := FPrincipals.Contains(AContext.Principal.ToLower);
end;

{ TMCPDomainBridge }

constructor TMCPDomainBridge.Create(AServer: TMCPServer;
  const APolicy: IMCPAuthPolicy);
begin
  inherited Create;
  if AServer = nil then
    raise EArgumentNilException.Create('AServer');
  FServer := AServer;
  if APolicy = nil then
    FPolicy := TMCPAllowAllPolicy.Create
  else
    FPolicy := APolicy;
  FContext := TMCPBridgeContext.Anonymous;
end;

function TMCPDomainBridge.Wrap(const AToolName: string;
  const AHandler: TMCPDomainHandler): TMCPToolResultCallback;
var
  Policy: IMCPAuthPolicy;
  Ctx: TMCPBridgeContext;
  Handler: TMCPDomainHandler;
begin
  Policy := FPolicy;
  Ctx := FContext;
  Handler := AHandler;
  Result := function(const Args: TJsonObject): TMCPToolResult
    var
      Body: string;
    begin
      if not Policy.Allow(AToolName, Ctx) then
        Exit(TMCPToolResult.Error('Forbidden: tool "' + AToolName +
          '" denied for principal "' + Ctx.Principal + '"'));
      try
        Body := Handler(Args, Ctx);
        Result := TMCPToolResult.Text(Body);
      except
        on E: Exception do
          Result := TMCPToolResult.Error(E.Message);
      end;
    end;
end;

procedure TMCPDomainBridge.MapTool(const AName, ADescription: string;
  const AHandler: TMCPDomainHandler);
begin
  if not Assigned(AHandler) then
    raise EArgumentNilException.Create('AHandler');
  FServer.Tool(AName)
    .Description(ADescription)
    .OnCallResult(Wrap(AName, AHandler));
end;

procedure TMCPDomainBridge.MapTool(const AName, ADescription, AParamName,
  AParamDesc: string; const AHandler: TMCPDomainHandler);
begin
  if not Assigned(AHandler) then
    raise EArgumentNilException.Create('AHandler');
  FServer.Tool(AName)
    .Description(ADescription)
    .Param(AParamName, AParamDesc, ptString, True)
    .OnCallResult(Wrap(AName, AHandler));
end;

procedure TMCPDomainBridge.MapDataApi(const AResource: string;
  const AList: TMCPDataApiListHandler;
  const AGet: TMCPDataApiGetHandler);
var
  ListName, GetName: string;
  ListHandler: TMCPDataApiListHandler;
  GetHandler: TMCPDataApiGetHandler;
begin
  if AResource = '' then
    raise EArgumentException.Create('AResource is required');
  if not Assigned(AList) then
    raise EArgumentNilException.Create('AList');
  if not Assigned(AGet) then
    raise EArgumentNilException.Create('AGet');

  ListName := AResource + '.list';
  GetName := AResource + '.get';
  ListHandler := AList;
  GetHandler := AGet;

  FServer.Tool(ListName)
    .Description('List ' + AResource + ' (DataAPI bridge)')
    .Param('filter', 'Optional filter expression', ptString, False)
    .OnCallResult(Wrap(ListName,
      function(const Args: TJsonObject; const AContext: TMCPBridgeContext): string
      var
        Filter: string;
      begin
        if (Args <> nil) and Args.Contains('filter') then
          Filter := Args.S['filter']
        else
          Filter := '';
        Result := ListHandler(Filter, AContext);
      end));

  FServer.Tool(GetName)
    .Description('Get ' + AResource + ' by id (DataAPI bridge)')
    .Param('id', 'Resource id', ptString, True)
    .OnCallResult(Wrap(GetName,
      function(const Args: TJsonObject; const AContext: TMCPBridgeContext): string
      var
        Id: string;
      begin
        if (Args <> nil) and Args.Contains('id') then
          Id := Args.S['id']
        else
          Id := '';
        if Id = '' then
          raise Exception.Create('id is required');
        Result := GetHandler(Id, AContext);
      end));
end;

end.
