# Golaghor — SMS login codes (OTP server)

Login codes go out by SMS through **SMSBangladesh**. A small server
(`server/otp-worker`, a free Cloudflare Worker) does it, because the SMS
password and the Firebase key must never be inside the app.

```
App ── phone ──► Worker ── SMS ──► SMSBangladesh ──► user's phone
App ── phone + code ──► Worker ── checks ──► Firebase login token ──► App signs in
```

- A code is 6 digits, valid 5 minutes, works once, 5 wrong tries.
- Limits: new code after 40 s, 5 codes per phone per hour, 20 per IP per hour.
- The Firebase user is found by phone number, so old accounts keep their data.
- With `AppSecrets.otpServerUrl` empty the app uses Firebase's own phone login
  (only Firebase test numbers work on the free plan).

## Set up once (PowerShell)

You need: a free Cloudflare account, the SMSBangladesh username / password /
sender ID, and a Firebase service-account key (Firebase console → Project
settings → Service accounts → *Generate new private key*; keep the file
outside the project and never commit it).

```powershell
cd D:\Project\GolaGhor\server\otp-worker
$env:npm_config_cache = 'E:\DevCache\npm'

# 1. Sign in to Cloudflare (opens the browser).
npx wrangler login

# 2. Storage for the codes. Copy the id it prints into wrangler.toml
#    (replace PUT_KV_ID_HERE).
npx wrangler kv namespace create OTP

# 3. Secrets. Each command asks for the value; paste it and press Enter.
npx wrangler secret put SMS_USER
npx wrangler secret put SMS_PASSWORD
npx wrangler secret put SMS_FROM      # only with a masking name; else skip
#    The whole key file as one secret:
Get-Content D:\path\to\service-account.json -Raw | npx wrangler secret put FIREBASE_SERVICE_ACCOUNT

# 4. Put it online. It prints the address,
#    e.g. https://golaghor-otp.<name>.workers.dev
npx wrangler deploy
```

5. Put that address in `lib/core/config/app_secrets.dart`:
   `static const otpServerUrl = 'https://golaghor-otp.<name>.workers.dev';`
   then build the app.

### Demo numbers (optional)

To keep demo accounts that need no SMS (like the Firebase test numbers):

```powershell
npx wrangler secret put TEST_PHONES   # e.g. 8801700000001,8801700000002
npx wrangler secret put TEST_CODE     # e.g. 123456
```

## Check and debug

- Open the address in a browser: it must show `{"ok":true}`.
- `npx wrangler tail` shows live logs. `sms failed, code 105` = wrong SMS
  username / password, `106` = no SMS balance (codes are in the SMSBangladesh
  API document).
- Tests (nothing to install): `node --test test.mjs`.

## Notes

- If SMSBangladesh only accepts requests from fixed IP addresses, ask them to
  turn that off for this account: a Worker has no fixed IP.
- The Worker calls the gateway over `https` (the panel's own Server URL).
- `SMS_USER` is the "user" shown under *Credentials API* in the panel (the
  account email). `SMS_FROM` is only for an approved masking name; skip it to
  send non-masking SMS.
