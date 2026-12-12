{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextCloudQueueTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Cloud.Queue,
  Dext.Cloud.Queue.Sqs;

type
  [TestFixture('Cloud Queue SQS')]
  TDextCloudQueueTests = class
  public
    [Test]
    procedure ParseReceiveMessages_ReadsBatch;
    [Test]
    procedure SqsConfig_ForAws_SetsRegion;
  end;

implementation

{ TDextCloudQueueTests }

procedure TDextCloudQueueTests.ParseReceiveMessages_ReadsBatch;
var
  Xml: string;
  Messages: TArray<TDextQueueMessage>;
begin
  Xml :=
    '<ReceiveMessageResponse><ReceiveMessageResult>' +
    '<Message><MessageId>id-1</MessageId><ReceiptHandle>rh-1</ReceiptHandle>' +
    '<Body>hello</Body></Message>' +
    '<Message><MessageId>id-2</MessageId><ReceiptHandle>rh-2</ReceiptHandle>' +
    '<Body>world</Body></Message>' +
    '</ReceiveMessageResult></ReceiveMessageResponse>';
  Messages := TDextSqsQueueProvider.ParseReceiveMessages(Xml);
  Dext.Assertions.Should(Length(Messages)).Be(2);
  Dext.Assertions.Should(Messages[0].MessageId).Be('id-1');
  Dext.Assertions.Should(Messages[0].ReceiptHandle).Be('rh-1');
  Dext.Assertions.Should(Messages[0].Body).Be('hello');
  Dext.Assertions.Should(Messages[1].MessageId).Be('id-2');
end;

procedure TDextCloudQueueTests.SqsConfig_ForAws_SetsRegion;
var
  Config: TDextSqsConfig;
begin
  Config := TDextSqsConfig.ForAws('AKIA', 'secret', 'sa-east-1');
  Dext.Assertions.Should(Config.Region).Be('sa-east-1');
  Dext.Assertions.Should(Config.UseSSL).BeTrue;
end;

end.
