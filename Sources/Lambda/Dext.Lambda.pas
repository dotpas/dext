{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S80 — Facade for AWS Lambda custom runtime (provided.al2023).            }
{                                                                           }
{***************************************************************************}
unit Dext.Lambda;

{$I Dext.inc}

interface

uses
  Dext.Lambda.Runtime,
  Dext.Lambda.Events;

type
  TLambdaContext = Dext.Lambda.Runtime.TLambdaContext;
  TLambdaInvocation = Dext.Lambda.Runtime.TLambdaInvocation;
  ILambdaRuntimeClient = Dext.Lambda.Runtime.ILambdaRuntimeClient;
  TLambdaHandler = Dext.Lambda.Runtime.TLambdaHandler;
  TInMemoryLambdaRuntimeClient = Dext.Lambda.Runtime.TInMemoryLambdaRuntimeClient;
  THttpLambdaRuntimeClient = Dext.Lambda.Runtime.THttpLambdaRuntimeClient;
  TLambdaRuntime = Dext.Lambda.Runtime.TLambdaRuntime;
  TApiGatewayRequest = Dext.Lambda.Events.TApiGatewayRequest;
  TApiGatewayHttpHandler = Dext.Lambda.Events.TApiGatewayHttpHandler;
  TApiGatewayAdapter = Dext.Lambda.Events.TApiGatewayAdapter;
  TSqsMessage = Dext.Lambda.Events.TSqsMessage;
  TSqsMessageHandler = Dext.Lambda.Events.TSqsMessageHandler;
  TSqsAdapter = Dext.Lambda.Events.TSqsAdapter;
  TEventBridgeEvent = Dext.Lambda.Events.TEventBridgeEvent;
  TEventBridgeHandler = Dext.Lambda.Events.TEventBridgeHandler;
  TEventBridgeAdapter = Dext.Lambda.Events.TEventBridgeAdapter;

implementation

end.
