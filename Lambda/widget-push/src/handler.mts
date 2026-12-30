import { sign } from "node:crypto";
import { connect } from "node:http2";
import { GetParameterCommand, SSMClient } from "@aws-sdk/client-ssm";
import type { APIGatewayProxyStructuredResultV2, LambdaFunctionURLEvent } from "aws-lambda";

type Request = Pick<LambdaFunctionURLEvent, "body" | "isBase64Encoded">;

const APNS_KEY_PARAMETER = requiredSetting("APNS_KEY_PARAMETER");
const APNS_KEY_ID = requiredSetting("APNS_KEY_ID");
const APNS_TEAM_ID = requiredSetting("APNS_TEAM_ID");
const APNS_TOPIC = requiredSetting("APNS_TOPIC");
const APNS_ORIGIN = requiredSetting("APNS_ORIGIN");

const JWT_LIFETIME_SECONDS = 40 * 60;
const APNS_TIMEOUT_MS = 5000;

const ssm = new SSMClient({});
let cachedJwt: { value: string; issuedAt: number } | undefined;

// Asks APNs to reload the Duffy widgets on the watch that owns the posted token.
// Never log the token, so that nothing identifying a device is kept.
export async function handler(event: Request): Promise<APIGatewayProxyStructuredResultV2> {
  const token = readToken(event);
  if (!token) return { statusCode: 400 };

  try {
    const { status, reason } = await sendPush(token, await providerJwt());
    console.log(JSON.stringify({ status, reason }));

    if (status === 200) return { statusCode: 204 };
    // The token no longer works, so the phone should forget it
    if (status === 410) return { statusCode: 410 };
    // Sign a new JWT next time in case the key was replaced
    if (status === 403) cachedJwt = undefined;
  } catch (error) {
    console.error(error);
  }
  return { statusCode: 502 };
}

function requiredSetting(name: string): string {
  const value = process.env[name];
  if (!value) throw new Error(`${name} is not set`);
  return value;
}

function readToken({ body, isBase64Encoded }: Request): string | undefined {
  try {
    const { token } = JSON.parse(Buffer.from(body ?? "", isBase64Encoded ? "base64" : "utf8").toString());
    return typeof token === "string" && /^[0-9a-f]{64,400}$/i.test(token) ? token : undefined;
  } catch {
    return undefined;
  }
}

// Apple wants each JWT reused for 20 to 60 minutes
async function providerJwt(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedJwt && now - cachedJwt.issuedAt < JWT_LIFETIME_SECONDS) return cachedJwt.value;

  const { Parameter } = await ssm.send(new GetParameterCommand({ Name: APNS_KEY_PARAMETER, WithDecryption: true }));
  if (!Parameter?.Value) throw new Error(`${APNS_KEY_PARAMETER} is empty`);

  const encode = (value: object) => Buffer.from(JSON.stringify(value)).toString("base64url");
  const unsigned = `${encode({ alg: "ES256", kid: APNS_KEY_ID })}.${encode({ iss: APNS_TEAM_ID, iat: now })}`;
  const signature = sign("sha256", Buffer.from(unsigned), { key: Parameter.Value, dsaEncoding: "ieee-p1363" });

  cachedJwt = { value: `${unsigned}.${signature.toString("base64url")}`, issuedAt: now };
  return cachedJwt.value;
}

// APNs requires HTTP/2, which fetch doesn't use by default
function sendPush(token: string, jwt: string): Promise<{ status: number; reason?: string }> {
  return new Promise((resolve, reject) => {
    const session = connect(APNS_ORIGIN);
    // Covers connecting as well as waiting for a response
    const timeout = setTimeout(() => session.destroy(new Error("APNs timed out")), APNS_TIMEOUT_MS);
    session.on("close", () => clearTimeout(timeout));
    session.on("error", reject);

    const request = session.request({
      ":method": "POST",
      ":path": `/3/device/${token}`,
      authorization: `bearer ${jwt}`,
      "apns-push-type": "widgets",
      "apns-topic": APNS_TOPIC,
    });
    let status = 0;
    let body = "";
    request.setEncoding("utf8");
    request.on("response", (headers) => (status = Number(headers[":status"])));
    request.on("data", (chunk) => (body += chunk));
    request.on("end", () => resolve({ status, reason: readReason(body) }));
    request.on("error", reject);
    request.on("close", () => {
      session.close();
      reject(new Error("APNs closed the request without answering"));
    });
    request.end(JSON.stringify({ aps: { "content-changed": true } }));
  });
}

function readReason(body: string): string | undefined {
  try {
    return JSON.parse(body).reason;
  } catch {
    return undefined;
  }
}
