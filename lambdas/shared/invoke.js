'use strict';
// Comunicación entre Lambdas por invocación directa (sin colas SQS).
const { LambdaClient, InvokeCommand } = require('@aws-sdk/client-lambda');
const lambda = new LambdaClient({});

async function invokeAsync(fnName, payload) {
  if (!fnName) return;
  try {
    await lambda.send(new InvokeCommand({
      FunctionName: fnName,
      InvocationType: 'Event',
      Payload: Buffer.from(JSON.stringify(payload)),
    }));
  } catch (e) {
    console.error('invokeAsync falló', fnName, e.message); // no debe romper el flujo principal
  }
}

async function invokeSync(fnName, payload) {
  const r = await lambda.send(new InvokeCommand({
    FunctionName: fnName,
    InvocationType: 'RequestResponse',
    Payload: Buffer.from(JSON.stringify(payload)),
  }));
  const out = r.Payload ? JSON.parse(Buffer.from(r.Payload).toString('utf8')) : null;
  if (r.FunctionError) throw new Error(`Lambda ${fnName}: ${JSON.stringify(out)}`);
  return out;
}

module.exports = { invokeAsync, invokeSync };
