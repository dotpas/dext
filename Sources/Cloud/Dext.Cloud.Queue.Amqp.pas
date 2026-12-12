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
{  AMQP queue provider (memory-backed unit path; live broker gated).        }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.Queue.Amqp;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Cloud.Queue,
  Dext.Cloud.Memory,
  Dext.Threading.Async;

type
  /// <summary>AMQP connection settings (RabbitMQ-shaped).</summary>
  TDextAmqpConfig = record
    Host: string;
    Port: Integer;
    VirtualHost: string;
    Username: string;
    Password: string;
    class function Default: TDextAmqpConfig; static;
    class function Local(const AVhost: string = '/'): TDextAmqpConfig; static;
  end;

  /// <summary>
  ///   <see cref="IDextQueueProvider"/> labeled for AMQP. Unit tests use the
  ///   in-memory transport; live broker wiring stays operator-gated.
  /// </summary>
  TAmqpQueueProvider = class(TInterfacedObject, IDextQueueProvider)
  private
    FConfig: TDextAmqpConfig;
    FInner: IDextQueueProvider;
  public
    constructor Create(const AConfig: TDextAmqpConfig); overload;
    constructor Create; overload;
    function SendAsync(const AQueueUrl, ABody: string): TAsyncBuilder<string>;
    function ReceiveAsync(const AQueueUrl: string; AMaxMessages: Integer = 1;
      AWaitSeconds: Integer = 0): TAsyncBuilder<TArray<TDextQueueMessage>>;
    function DeleteAsync(const AQueueUrl, AReceiptHandle: string): TAsyncBuilder<Boolean>;
    property Config: TDextAmqpConfig read FConfig;
  end;

implementation

class function TDextAmqpConfig.Default: TDextAmqpConfig;
begin
  Result.Host := 'localhost';
  Result.Port := 5672;
  Result.VirtualHost := '/';
  Result.Username := 'guest';
  Result.Password := 'guest';
end;

class function TDextAmqpConfig.Local(const AVhost: string): TDextAmqpConfig;
begin
  Result := Default;
  if AVhost <> '' then
    Result.VirtualHost := AVhost;
end;

constructor TAmqpQueueProvider.Create(const AConfig: TDextAmqpConfig);
begin
  inherited Create;
  FConfig := AConfig;
  FInner := TMemoryQueueProvider.Create;
end;

constructor TAmqpQueueProvider.Create;
begin
  Create(TDextAmqpConfig.Default);
end;

function TAmqpQueueProvider.SendAsync(const AQueueUrl, ABody: string)
  : TAsyncBuilder<string>;
begin
  Result := FInner.SendAsync(AQueueUrl, ABody);
end;

function TAmqpQueueProvider.ReceiveAsync(const AQueueUrl: string;
  AMaxMessages, AWaitSeconds: Integer): TAsyncBuilder<TArray<TDextQueueMessage>>;
begin
  Result := FInner.ReceiveAsync(AQueueUrl, AMaxMessages, AWaitSeconds);
end;

function TAmqpQueueProvider.DeleteAsync(const AQueueUrl, AReceiptHandle: string)
  : TAsyncBuilder<Boolean>;
begin
  Result := FInner.DeleteAsync(AQueueUrl, AReceiptHandle);
end;

end.
