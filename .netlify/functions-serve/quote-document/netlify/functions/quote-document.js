var __defProp = Object.defineProperty;
var __getOwnPropDesc = Object.getOwnPropertyDescriptor;
var __getOwnPropNames = Object.getOwnPropertyNames;
var __hasOwnProp = Object.prototype.hasOwnProperty;
var __export = (target, all) => {
  for (var name in all)
    __defProp(target, name, { get: all[name], enumerable: true });
};
var __copyProps = (to, from, except, desc) => {
  if (from && typeof from === "object" || typeof from === "function") {
    for (let key of __getOwnPropNames(from))
      if (!__hasOwnProp.call(to, key) && key !== except)
        __defProp(to, key, { get: () => from[key], enumerable: !(desc = __getOwnPropDesc(from, key)) || desc.enumerable });
  }
  return to;
};
var __toCommonJS = (mod) => __copyProps(__defProp({}, "__esModule", { value: true }), mod);

// netlify/functions/quote-document.mjs
var quote_document_exports = {};
__export(quote_document_exports, {
  handler: () => handler
});
module.exports = __toCommonJS(quote_document_exports);
var import_node_crypto = require("crypto");
var root = "https://firestore.googleapis.com/v1/projects/bajfreight-system/databases/(default)/documents";
var maxBytes = 4 * 1024 * 1024;
var roles = /* @__PURE__ */ new Set(["officer", "officer in charge", "manager", "management", "manager_officer", "manager/officer"]);
var json = (statusCode, data) => ({ statusCode, headers: {
  "content-type": "application/json",
  "cache-control": "no-store",
  "access-control-allow-origin": "*",
  "access-control-allow-headers": "authorization, content-type",
  "access-control-allow-methods": "POST, OPTIONS"
}, body: JSON.stringify(data) });
var digest = (data) => (0, import_node_crypto.createHash)("sha256").update(data).digest("hex");
var hmac = (key, data) => (0, import_node_crypto.createHmac)("sha256", key).update(data).digest();
var fetchBounded = (url, options = {}) => fetch(url, { ...options, signal: AbortSignal.timeout(3e4) });
function value(field) {
  if (field.mapValue) return Object.fromEntries(Object.entries(field.mapValue.fields || {}).map(([k, v]) => [k, value(v)]));
  if (field.arrayValue) return (field.arrayValue.values || []).map(value);
  if ("nullValue" in field) return null;
  return Object.values(field)[0];
}
async function document(path, token) {
  const response = await fetchBounded(`${root}/${path}`, { headers: { authorization: `Bearer ${token}` } });
  if (!response.ok) throw Object.assign(Error("This account cannot access the purchase requisition."), { status: response.status === 404 ? 404 : 403 });
  const data = await response.json();
  return Object.fromEntries(Object.entries(data.fields || {}).map(([k, v]) => [k, value(v)]));
}
async function r2(method, key, body, mime) {
  const account = process.env.BAJ_R2_ACCOUNT_ID;
  const access = process.env.BAJ_R2_ACCESS_KEY_ID;
  const secret = process.env.BAJ_R2_SECRET_ACCESS_KEY;
  const bucket = process.env.BAJ_R2_BUCKET_NAME || "baj";
  if (![account, access, secret, bucket].every(Boolean)) throw Object.assign(Error("The BAJ quote storage bucket has not been configured."), { status: 503 });
  const host = `${account}.r2.cloudflarestorage.com`;
  const path = "/" + [bucket, ...key.split("/")].map(encodeURIComponent).join("/");
  const timestamp = (/* @__PURE__ */ new Date()).toISOString().replace(/[:-]|\.\d{3}/g, "");
  const day = timestamp.slice(0, 8);
  const payloadHash = digest(body || Buffer.alloc(0));
  const signedHeaders = "content-type;host;x-amz-content-sha256;x-amz-date";
  const headers = `content-type:${mime}
host:${host}
x-amz-content-sha256:${payloadHash}
x-amz-date:${timestamp}
`;
  const canonical = [method, path, "", headers, signedHeaders, payloadHash].join("\n");
  const scope = `${day}/auto/s3/aws4_request`;
  const signingKey = hmac(hmac(hmac(hmac(`AWS4${secret}`, day), "auto"), "s3"), "aws4_request");
  const signature = (0, import_node_crypto.createHmac)("sha256", signingKey).update(`AWS4-HMAC-SHA256
${timestamp}
${scope}
${digest(canonical)}`).digest("hex");
  const response = await fetchBounded(`https://${host}${path}`, { method, headers: {
    "content-type": mime,
    "x-amz-content-sha256": payloadHash,
    "x-amz-date": timestamp,
    authorization: `AWS4-HMAC-SHA256 Credential=${access}/${scope}, SignedHeaders=${signedHeaders}, Signature=${signature}`
  }, ...body ? { body } : {} });
  if (!response.ok) throw Object.assign(Error("Could not access BAJ quote storage. Please try again."), { status: 502 });
  return response;
}
async function handler(event) {
  if (event.httpMethod === "OPTIONS") return json(204, {});
  if (event.httpMethod !== "POST") return json(405, { error: "Method not allowed." });
  try {
    const token = /^Bearer\s+(.+)$/i.exec(event.headers?.authorization || event.headers?.Authorization || "")?.[1];
    if (!token) return json(401, { error: "Sign in to manage quote documents." });
    const apiKey = process.env.BAJ_SMS_FIREBASE_WEB_API_KEY;
    if (!apiKey) return json(503, { error: "Quote document authentication has not been configured." });
    const authentication = await fetchBounded(`https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=${encodeURIComponent(apiKey)}`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ idToken: token })
    });
    if (!authentication.ok) return json(401, { error: "Sign in again to manage quote documents." });
    const uid = (await authentication.json()).users?.[0]?.localId;
    if (!uid) return json(401, { error: "Sign in again to manage quote documents." });
    const profile = await document(`users/${encodeURIComponent(uid)}`, token);
    if (!profile.isActive || profile.department !== "Procurement" || !roles.has(profile.role)) return json(403, { error: "An active Procurement account is required." });
    if ((event.body || "").length > maxBytes * 1.4) return json(413, { error: "Choose a document up to 4 MB." });
    let input;
    try {
      input = JSON.parse(event.body || "{}");
    } catch {
      return json(400, { error: "Invalid document request." });
    }
    if (!/^[\w-]{1,128}$/.test(input.prId || "") || !/^[\w-]{1,128}$/.test(input.quoteId || "")) return json(400, { error: "Choose a valid PR and supplier quote." });
    const request = await document(`purchaseRequisitions/${input.prId}`, token);
    const legacyPrefix = `baj-erp/pr-quotes/${input.prId}/${input.quoteId}/`;
    const prFolder = typeof request.prNumber === "string" ? request.prNumber.trim().replace(/[^\w-]/g, "-").slice(0, 128) : "";
    const prefix = prFolder ? `baj-erp/pr-quotes/${prFolder}/` : null;
    if (input.action === "open") {
      const quote = request.procurement?.quotes?.find((q) => q.id === input.quoteId);
      const attachment = quote?.document;
      const key = attachment?.objectKey;
      const legacyKey = typeof key === "string" && key.startsWith(legacyPrefix) && /^[a-f0-9]{64}-[\w. -]{1,120}$/.test(key.slice(legacyPrefix.length));
      const currentKey = typeof key === "string" && prefix && key.startsWith(`${prefix}${input.quoteId}-`) && /^[a-f0-9]{64}-[\w. -]{1,120}$/.test(key.slice(`${prefix}${input.quoteId}-`.length));
      if (!legacyKey && !currentKey) return json(404, { error: "Save this supplier quote before opening its document." });
      const response = await r2("GET", attachment.objectKey, null, "application/octet-stream");
      const bytes2 = Buffer.from(await response.arrayBuffer());
      if (bytes2.length > maxBytes) return json(413, { error: "The document is too large to open." });
      return json(200, { ...attachment, base64: bytes2.toString("base64") });
    }
    if (input.action !== "upload" || !["Submitted", "Received", "Evaluation & Selection"].includes(request.status)) return json(409, { error: "This PR is not open for supplier quote uploads." });
    if (request.managerApproval?.status !== "approved" || request.directorApproval?.status !== "approved") return json(403, { error: "The PR must be fully approved before adding quotes." });
    if (!prefix) return json(409, { error: "This PR needs a purchase request number before uploading documents." });
    if (typeof input.supplier !== "string" || !input.supplier.trim()) return json(400, { error: "Enter the supplier name before uploading a quote." });
    if (typeof input.base64 !== "string" || !/^[A-Za-z0-9+/]*={0,2}$/.test(input.base64)) return json(400, { error: "Choose a valid quote document." });
    const bytes = Buffer.from(input.base64, "base64");
    if (!bytes.length) return json(400, { error: "The document is empty. Select the original file again." });
    if (bytes.length > maxBytes) return json(413, { error: "Choose a document up to 4 MB." });
    const mime = bytes.subarray(0, 5).toString() === "%PDF-" ? "application/pdf" : bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])) ? "image/png" : bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255 ? "image/jpeg" : null;
    if (!mime) return json(400, { error: "Choose a PDF, JPG or PNG quote document." });
    const fileName = String(input.fileName || "quote").replace(/[^\w. -]/g, "_").slice(0, 120);
    const objectKey = `${prefix}${input.quoteId}-${digest(bytes)}-${fileName}`;
    await r2("PUT", objectKey, bytes, mime);
    return json(200, { document: { objectKey, fileName, mimeType: mime, size: bytes.length, uploadedAt: (/* @__PURE__ */ new Date()).toISOString() } });
  } catch (error) {
    return json(error.status || 503, { error: error.status ? error.message : "Quote document service is temporarily unavailable. Please try again." });
  }
}
// Annotate the CommonJS export names for ESM import in node:
0 && (module.exports = {
  handler
});
//# sourceMappingURL=quote-document.js.map
