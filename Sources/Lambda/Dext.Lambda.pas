{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
