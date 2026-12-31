import assert from "node:assert/strict";
import { generateKeyPairSync, verify } from "node:crypto";
import { createServer, type IncomingHttpHeaders } from "node:http2";
import type { AddressInfo } from "node:net";
import { after, beforeEach, mock, test } from "node:test";
import { SSMClient } from "@aws-sdk/client-ssm";

// A stand-in for APNs, and a key made up for each run
const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "prime256v1" });
const received: { headers: IncomingHttpHeaders; body: string }[] = [];
let reply: { status: number; body?: string } | "hang up" | "stall" = { status: 200 };

const apns = createServer();
apns.on("stream", (stream, headers) => {
  let body = "";
  stream.on("error", () => {});
  stream.on("data", (chunk) => (body += chunk));
  stream.on("end", () => {
    received.push({ headers, body });
    if (reply === "stall") return;
    if (reply === "hang up") return stream.session?.destroy();
    stream.respond({ ":status": reply.status });
    stream.end(reply.body);
  });
});
await new Promise<void>((resolve) => apns.listen(0, "127.0.0.1", resolve));
after(() => apns.close());

Object.assign(process.env, {
  APNS_KEY_PARAMETER: "/test/key",
  APNS_KEY_ID: "TESTKEYID0",
  APNS_TEAM_ID: "TESTTEAM00",
  APNS_TOPIC: "com.example.test.push-type.widgets",
  APNS_ORIGIN: `http://127.0.0.1:${(apns.address() as AddressInfo).port}`,
  AWS_REGION: "us-east-1",
});

const loadKey = mock.method(SSMClient.prototype, "send", async () => ({
  Parameter: { Value: privateKey.export({ type: "pkcs8", format: "pem" }) },
}));
const log = mock.method(console, "log", () => {});
const logError = mock.method(console, "error", () => {});

const { handler } = await import("../src/handler.mts");
const token = "ab".repeat(80);
const post = (value: unknown) => handler({ body: JSON.stringify(value), isBase64Encoded: false });

beforeEach(() => {
  received.length = 0;
  reply = { status: 200 };
  log.mock.resetCalls();
  logError.mock.resetCalls();
});

test("sends a widget push with a valid signature", async () => {
  assert.deepEqual(await post({ token }), { statusCode: 204 });

  const [{ headers, body }] = received;
  assert.equal(headers[":method"], "POST");
  assert.equal(headers[":path"], `/3/device/${token}`);
  assert.equal(headers["apns-push-type"], "widgets");
  assert.equal(headers["apns-topic"], "com.example.test.push-type.widgets");
  assert.deepEqual(JSON.parse(body), { aps: { "content-changed": true } });

  const [header, claims, signature] = headers.authorization!.replace("bearer ", "").split(".");
  assert.deepEqual(JSON.parse(Buffer.from(header, "base64url").toString()), { alg: "ES256", kid: "TESTKEYID0" });
  assert.equal(JSON.parse(Buffer.from(claims, "base64url").toString()).iss, "TESTTEAM00");
  const key = { key: publicKey, dsaEncoding: "ieee-p1363" as const };
  assert.ok(verify("sha256", Buffer.from(`${header}.${claims}`), key, Buffer.from(signature, "base64url")));
});

test("accepts a base64 encoded body", async () => {
  const body = Buffer.from(JSON.stringify({ token })).toString("base64");
  assert.deepEqual(await handler({ body, isBase64Encoded: true }), { statusCode: 204 });
});

test("rejects anything that isn't a token without calling APNs", async () => {
  for (const value of [null, {}, { token: 5 }, { token: "" }, { token: "../../x" }, { token: `${token}/x` }, { token: "a".repeat(401) }]) {
    assert.deepEqual(await post(value), { statusCode: 400 });
  }
  assert.deepEqual(await handler({ body: undefined, isBase64Encoded: false }), { statusCode: 400 });
  assert.deepEqual(await handler({ body: "not json", isBase64Encoded: false }), { statusCode: 400 });
  assert.equal(received.length, 0);
});

test("tells the phone when a token has expired", async () => {
  reply = { status: 410, body: '{"reason":"Unregistered"}' };
  assert.deepEqual(await post({ token }), { statusCode: 410 });
});

test("reuses the signed JWT until APNs refuses it", async () => {
  await post({ token });
  const loads = loadKey.mock.callCount();
  await post({ token });
  assert.equal(loadKey.mock.callCount(), loads);
  assert.equal(received[0].headers.authorization, received[1].headers.authorization);

  reply = { status: 403, body: '{"reason":"InvalidProviderToken"}' };
  assert.deepEqual(await post({ token }), { statusCode: 502 });
  reply = { status: 200 };
  assert.deepEqual(await post({ token }), { statusCode: 204 });
  assert.equal(loadKey.mock.callCount(), loads + 1);
});

test("reports a failure when APNs hangs up or never answers", async () => {
  reply = "hang up";
  assert.deepEqual(await post({ token }), { statusCode: 502 });
  reply = "stall";
  assert.deepEqual(await post({ token }), { statusCode: 502 });
});

test("never logs the token", async () => {
  await post({ token });
  reply = { status: 400, body: '{"reason":"BadDeviceToken"}' };
  await post({ token });
  reply = "hang up";
  await post({ token });
  const logged = [...log.mock.calls, ...logError.mock.calls].flatMap((call) => call.arguments.map(String)).join();
  assert.match(logged, /BadDeviceToken/);
  assert.ok(!logged.includes(token));
});
