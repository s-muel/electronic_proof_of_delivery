import test from 'node:test';
import assert from 'node:assert/strict';
import { handler } from '../netlify/functions/quote-document.mjs';

test('quote documents require Procurement access and remain linked to their PR and supplier quote', async (t) => {
  const savedFetch = global.fetch;
  const configuration = {
    BAJ_SMS_FIREBASE_WEB_API_KEY: 'test-key', BAJ_R2_ACCOUNT_ID: 'test-account',
    BAJ_R2_ACCESS_KEY_ID: 'test-access', BAJ_R2_SECRET_ACCESS_KEY: 'test-secret', BAJ_R2_BUCKET_NAME: 'baj-test',
  };
  const previous = Object.fromEntries(Object.keys(configuration).map((key) => [key, process.env[key]]));
  Object.assign(process.env, configuration);
  t.after(() => {
    global.fetch = savedFetch;
    for (const [key, value] of Object.entries(previous)) { if (value === undefined) delete process.env[key]; else process.env[key] = value; }
  });
  const field = (value) => value === null ? { nullValue: null }
    : typeof value === 'boolean' ? { booleanValue: value }
    : Array.isArray(value) ? { arrayValue: { values: value.map(field) } }
    : typeof value === 'object' ? { mapValue: { fields: Object.fromEntries(Object.entries(value).map(([key, value]) => [key, field(value)])) } }
    : { stringValue: String(value) };
  const document = (data) => ({ fields: field(data).mapValue.fields });
  let profile = { role: 'officer', department: 'Transport', isActive: true };
  let request = { prNumber: 'BAJ/PR/26/0001', status: 'Submitted', managerApproval: { status: 'approved' }, directorApproval: { status: 'approved' } };
  let storageCalls = 0;
  let storedKey;
  const pdf = Buffer.from('%PDF-1.7 test-quote');
  global.fetch = async (url, options = {}) => {
    const target = String(url);
    if (target.includes('accounts:lookup')) return Response.json({ users: [{ localId: 'user-1' }] });
    if (target.endsWith('/users/user-1')) return Response.json(document(profile));
    if (target.endsWith('/purchaseRequisitions/pr-1')) return Response.json(document(request));
    if (target.includes('r2.cloudflarestorage.com')) {
      storageCalls++;
      assert.match(options.headers.authorization, /^AWS4-HMAC-SHA256 Credential=test-access/);
      if (options.method === 'PUT') {
        assert.equal(options.headers['content-type'], 'application/pdf');
        assert.deepEqual(options.body, pdf);
        storedKey = decodeURIComponent(new URL(target).pathname).replace('/baj-test/', '');
        return new Response(null, { status: 200 });
      }
      return new Response(pdf, { status: 200 });
    }
    throw Error('Unexpected request');
  };
  const send = (payload, headers = { authorization: 'Bearer test-token' }) => handler({ httpMethod: 'POST', headers, body: JSON.stringify(payload) });
  const upload = { action: 'upload', prId: 'pr-1', quoteId: 'quote-1', supplier: 'Supplier A', fileName: 'quote.pdf', base64: pdf.toString('base64') };
  assert.equal((await send(upload, {})).statusCode, 401);
  assert.equal((await send(upload)).statusCode, 403);
  assert.equal(storageCalls, 0);
  profile.department = 'Procurement';
  request.status = 'Pending Approvals';
  assert.equal((await send(upload)).statusCode, 409);
  request.status = 'Submitted';
  assert.equal((await send({ ...upload, supplier: '' })).statusCode, 400);
  const emptyUpload = await send({ ...upload, base64: '' });
  assert.equal(emptyUpload.statusCode, 400);
  assert.match(JSON.parse(emptyUpload.body).error, /empty/);
  assert.equal((await send({ ...upload, base64: Buffer.from('invalid-file').toString('base64') })).statusCode, 400);
  const response = await send(upload);
  assert.equal(response.statusCode, 200);
  const attachment = JSON.parse(response.body).document;
  assert.equal(attachment.objectKey, storedKey);
  assert.match(storedKey, /^baj-erp\/pr-quotes\/BAJ-PR-26-0001\/quote-1-[a-f0-9]{64}-quote.pdf$/);
  request.procurement = { quotes: [{ id: 'quote-1', supplier: 'Supplier A', document: attachment }] };
  const opened = await send({ action: 'open', prId: 'pr-1', quoteId: 'quote-1' });
  assert.equal(opened.statusCode, 200);
  assert.equal(JSON.parse(opened.body).base64, pdf.toString('base64'));
  request.procurement.quotes[0].document.objectKey = `baj-erp/pr-quotes/pr-1/quote-1/${'a'.repeat(64)}-legacy.pdf`;
  assert.equal((await send({ action: 'open', prId: 'pr-1', quoteId: 'quote-1' })).statusCode, 200);
  request.procurement.quotes[0].document.objectKey = storedKey.replace('BAJ-PR-26-0001', 'BAJ-PR-26-0002');
  assert.equal((await send({ action: 'open', prId: 'pr-1', quoteId: 'quote-1' })).statusCode, 404);
  const before = storageCalls;
  assert.equal((await send({ action: 'open', prId: 'pr-1', quoteId: 'another-quote' })).statusCode, 404);
  request.procurement.quotes[0].document.objectKey = 'baj-erp/pr-quotes/pr-1/quote-1/../../private.pdf';
  assert.equal((await send({ action: 'open', prId: 'pr-1', quoteId: 'quote-1' })).statusCode, 404);
  assert.equal(storageCalls, before);
});
