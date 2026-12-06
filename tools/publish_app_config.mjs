// Tells phones about a new release: writes Firestore appConfig/android
// (latestVersionCode, latestVersionName, apkUrl, changelogBn, changelogEn).
// minVersionCode is never touched. Run by .github/workflows/release.yml.
//
//   node tools/publish_app_config.mjs <versionName> <buildNumber> <apkUrl>
//   node tools/publish_app_config.mjs --check     (sign in + read only)
//
// Needs FIREBASE_SERVICE_ACCOUNT (the service-account JSON, or its base64).
// Reads the "what is new" text from release-notes.json. Node 20+, no packages.
import { createSign } from 'node:crypto';
import { readFileSync } from 'node:fs';

const b64url = (v) => Buffer.from(v).toString('base64url');

function serviceAccount() {
  let raw = (process.env.FIREBASE_SERVICE_ACCOUNT ?? '').trim().replace(/^﻿/, '');
  if (!raw) throw new Error('FIREBASE_SERVICE_ACCOUNT is not set');
  if (!raw.startsWith('{')) {
    raw = Buffer.from(raw.replace(/[^A-Za-z0-9+/=]/g, ''), 'base64').toString('utf8');
  }
  return JSON.parse(raw.replace(/^﻿/, ''));
}

async function accessToken(sa) {
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const body = b64url(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/datastore',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 600,
    }),
  );
  const sig = createSign('RSA-SHA256').update(`${head}.${body}`).sign(sa.private_key);
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${head}.${body}.${b64url(sig)}`,
    }),
  });
  if (!r.ok) throw new Error(`Google sign-in failed: ${r.status}`);
  return (await r.json()).access_token;
}

/** The fields to write, in Firestore's REST form. */
export function fieldsFor(name, code, apkUrl, notes) {
  if (!/^\d+\.\d+\.\d+$/.test(name)) throw new Error(`bad version name: ${name}`);
  if (!/^\d+$/.test(String(code))) throw new Error(`bad build number: ${code}`);
  if (!/^https:\/\/github\.com\/.+\.apk$/.test(apkUrl)) throw new Error(`bad apk url: ${apkUrl}`);
  return {
    latestVersionCode: { integerValue: String(code) },
    latestVersionName: { stringValue: name },
    apkUrl: { stringValue: apkUrl },
    changelogBn: { stringValue: String(notes.bn ?? '') },
    changelogEn: { stringValue: String(notes.en ?? '') },
  };
}

async function main() {
  const args = process.argv.slice(2);
  const sa = serviceAccount();
  const doc =
    `https://firestore.googleapis.com/v1/projects/${sa.project_id}` +
    '/databases/(default)/documents/appConfig/android';
  const auth = { authorization: `Bearer ${await accessToken(sa)}` };

  if (args[0] === '--check') {
    const r = await fetch(doc, { headers: auth });
    if (!r.ok) throw new Error(`read failed: ${r.status}`);
    const f = (await r.json()).fields ?? {};
    console.log(
      `ok: signed in; phones are told about ${f.latestVersionName?.stringValue}` +
        ` (build ${f.latestVersionCode?.integerValue})`,
    );
    return;
  }

  const [name, code, apkUrl] = args;
  const notes = JSON.parse(readFileSync('release-notes.json', 'utf8').replace(/^﻿/, ''));
  if (notes.announce === false) {
    console.log('release-notes.json has "announce": false: phones are not told.');
    return;
  }
  const fields = fieldsFor(name, code, apkUrl, notes);

  // Never go back to an older build.
  const cur = await fetch(doc, { headers: auth });
  const live = cur.ok ? Number((await cur.json()).fields?.latestVersionCode?.integerValue ?? 0) : 0;
  if (live > Number(code)) {
    throw new Error(`phones already know build ${live}, newer than ${code}`);
  }

  const mask = Object.keys(fields)
    .map((k) => `updateMask.fieldPaths=${k}`)
    .join('&');
  const r = await fetch(`${doc}?${mask}`, {
    method: 'PATCH',
    headers: { ...auth, 'content-type': 'application/json' },
    body: JSON.stringify({ fields }),
  });
  if (!r.ok) throw new Error(`write failed: ${r.status} ${await r.text()}`);
  console.log(`Phones are now told about ${name} (build ${code}).`);
}

if (process.argv[1]?.endsWith('publish_app_config.mjs')) {
  main().catch((e) => {
    console.error(`error: ${e.message}`);
    process.exit(1);
  });
}
