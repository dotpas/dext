# Lambda.Hello — native Delphi on AWS Lambda (S80)

Minimal Function URL handler built as a Linux `bootstrap` for `provided.al2023`.

## Why native Delphi

The process is a single ELF binary. There is no JVM/.NET CLR to warm. Cold start is dominated by process load + your `initialization` units, not by a managed runtime. That is the narrative vs Node/Java/.NET managed Lambda runtimes.

## Build (Linux64)

From the repo root, with Delphi Linux64 toolchain configured:

```powershell
.\Scripts\set_env.ps1 Linux64 Release 37.0 -UseSourcePath
# Build Dext.Net.Core (or at least Core units) for Linux64, then:
msbuild Samples\Cloud\Lambda.Hello\bootstrap.dproj /t:Build /p:Config=Release /p:Platform=Linux64
```

The executable must be named `bootstrap` (no extension) at the zip root.

## Package + deploy

```powershell
.\Scripts\lambda\package-bootstrap.ps1 -BootstrapPath Output\37.0\Linux64\Release\lambda-hello\bootstrap
.\Scripts\lambda\deploy-function.ps1 -ZipPath Output\lambda\hello-bootstrap.zip -FunctionName dext-hello -Region us-east-1
```

Or with SAM:

```bash
sam deploy --template-file Samples/Cloud/Lambda.Hello/template.yaml --stack-name dext-lambda-hello --capabilities CAPABILITY_IAM --resolve-s3
```

## Local with Runtime Interface Emulator

```powershell
.\Scripts\lambda\run-rie.ps1 -BootstrapPath Output\37.0\Linux64\Release\lambda-hello\bootstrap
curl -s "http://localhost:9000/2015-03-31/functions/function/invocations" -d "{\"rawPath\":\"/health\",\"requestContext\":{\"http\":{\"method\":\"GET\",\"path\":\"/health\"}}}"
```

## Handler shapes

| Trigger | Adapter |
|---------|---------|
| Function URL / HTTP API | `TApiGatewayAdapter.WrapHttp` |
| SQS | `TSqsAdapter.Wrap` |
| EventBridge | `TEventBridgeAdapter.Wrap` |
