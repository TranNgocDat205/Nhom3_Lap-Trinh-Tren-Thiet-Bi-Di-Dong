// Run Flutter using the same OneSignal public App ID configured on the backend.
// This script never prints the OneSignal REST API key or Firebase service account.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');

const root = path.resolve(__dirname, '..');
const appDir = path.join(root, 'app');
const backendDir = path.join(root, 'backend');

function readEnv(file) {
  const env = {};
  for (const line of fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '').split(/\r?\n/)) {
    const match = line.match(/^\s*(?:export\s+)?([A-Z_][A-Z0-9_]*)\s*=\s*(.*?)\s*$/);
    if (!match) continue;
    let value = match[2];
    if (value.startsWith('"') || value.startsWith("'")) {
      const quote = value[0];
      const end = value.lastIndexOf(quote);
      if (end > 0) value = value.slice(1, end);
    } else {
      value = value.replace(/\s+#.*$/, '').trim();
    }
    env[match[1]] = value;
  }
  return env;
}

function readJson(file) {
  return JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));
}

function check() {
  const env = readEnv(path.join(backendDir, '.env'));
  const appId = env.ONESIGNAL_APP_ID || '';
  if (!/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(appId)) {
    throw new Error('ONESIGNAL_APP_ID trong backend/.env chua hop le.');
  }
  if (!env.ONESIGNAL_REST_API_KEY) {
    throw new Error('Thieu ONESIGNAL_REST_API_KEY trong backend/.env.');
  }
  const google = readJson(path.join(appDir, 'android', 'app', 'google-services.json'));
  const account = readJson(path.join(backendDir, env.FIREBASE_SERVICE_ACCOUNT || 'firebase-service-account.json'));
  const validPackage = google.client?.some(
    client => client.client_info?.android_client_info?.package_name === 'com.example.xekhach_app'
  );
  if (!validPackage) throw new Error('Firebase Android package khong khop com.example.xekhach_app.');
  if (account.type !== 'service_account' || !account.client_email || !account.private_key ||
      account.project_id !== google.project_info?.project_id) {
    throw new Error('Firebase service account va google-services.json khong cung project hoac khong hop le.');
  }
  crypto.createPrivateKey(account.private_key);
  console.log('[OK] Firebase Android config, service account va project ID khop nhau.');
  console.log('[OK] OneSignal App ID va REST API Key da co trong backend/.env.');
  return appId;
}

function flutter(args) {
  // flutter.bat on Windows is run through cmd.exe; UUID is validated before passing it.
  const result = process.platform === 'win32'
    ? spawnSync(process.env.ComSpec || 'cmd.exe', ['/d', '/s', '/c', ['flutter', ...args].join(' ')],
      { cwd: appDir, stdio: 'inherit' })
    : spawnSync('flutter', args, { cwd: appDir, stdio: 'inherit' });
  if (result.error) throw new Error('Khong chay duoc Flutter. Kiem tra Flutter SDK va PATH.');
  return result.status ?? 1;
}

try {
  const appId = check();
  if (process.argv.includes('--check')) process.exit(0);
  const pub = flutter(['pub', 'get']);
  if (pub !== 0) process.exit(pub);
  console.log('[RUN] Khoi dong app Flutter voi OneSignal App ID tu backend/.env...');
  process.exit(flutter(['run', '--dart-define=ONESIGNAL_APP_ID=' + appId]));
} catch (error) {
  console.error('[LOI CAU HINH]', error.code === 'ENOENT'
    ? 'Thieu file cau hinh. Doc HUONG_DAN_CHAY.md.'
    : error.message);
  process.exit(1);
}
