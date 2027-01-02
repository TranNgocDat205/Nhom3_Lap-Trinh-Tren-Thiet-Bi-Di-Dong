/**
 * Firebase Cloud Messaging (FCM) qua thư viện firebase-admin.
 * Backend gửi thẳng tới token FCM của từng điện thoại (token do app gửi lên sau khi đăng nhập).
 *
 * Cấu hình: FIREBASE_SERVICE_ACCOUNT=./firebase-service-account.json trong .env
 * (Firebase Console > Project settings > Service accounts > Generate new private key).
 * Thiếu cấu hình thì isConfigured() = false và mọi lệnh gửi được bỏ qua.
 */
const fs = require('fs');
const path = require('path');
const config = require('../../config');

const MAX_TOKENS_PER_CALL = 500; // giới hạn của sendEachForMulticast

// Mã lỗi cho biết token không còn dùng được (gỡ app, xoá dữ liệu...) -> xoá khỏi CSDL
const INVALID_TOKEN_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

let messaging = null;
let initError = null;
let initialized = false;

function resolveServiceAccountPath() {
  const p = config.firebase.serviceAccountPath;
  if (!p) return null;
  return path.isAbsolute(p) ? p : path.resolve(__dirname, '..', '..', '..', p);
}

function init() {
  if (initialized) return messaging;
  initialized = true;
  const file = resolveServiceAccountPath();
  if (!file) return null;
  if (!fs.existsSync(file)) {
    initError = `Chưa có file ${file}`;
    return null;
  }
  try {
    const serviceAccount = JSON.parse(fs.readFileSync(file, 'utf-8'));
    // Chỉ nạp firebase-admin khi thật sự dùng, để backend khởi động nhanh khi chưa cấu hình
    const { initializeApp, cert, getApps } = require('firebase-admin/app');
    const { getMessaging } = require('firebase-admin/messaging');
    const app = getApps().length ? getApps()[0] : initializeApp({ credential: cert(serviceAccount) });
    messaging = getMessaging(app);
    console.log(`[FCM] Đã nạp service account của project "${serviceAccount.project_id}"`);
  } catch (err) {
    initError = err.message;
    console.error(`[FCM] Không đọc được ${file}: ${err.message}`);
  }
  return messaging;
}

function isConfigured() {
  return Boolean(init());
}

function status() {
  init();
  return { configured: Boolean(messaging), error: initError };
}

/** FCM chỉ nhận data là chuỗi. */
function stringifyData(data = {}) {
  return Object.fromEntries(
    Object.entries(data)
      .filter(([, v]) => v !== undefined && v !== null)
      .map(([k, v]) => [k, String(v)]),
  );
}

/** Tạo nội dung tin nhắn FCM (tách riêng để kiểm thử). */
function buildMessage(tokens, { title, body, data }) {
  return {
    tokens,
    notification: { title, body },
    data: stringifyData(data),
    android: {
      priority: 'high',
      notification: {
        sound: 'default',
        channelId: 'xekhach_transactions_v1',
        icon: 'ic_notification',
        visibility: 'private',
      },
    },
  };
}

/**
 * Trả lại token được FCM chấp nhận, không chỉ tổng số thiết bị.
 * Giữ kết quả các batch trước nếu batch sau lỗi để fallback không gửi lại cho người đã thành công.
 */
async function sendToTokens(tokens, message, { messagingImpl } = {}) {
  const unique = [...new Set(tokens.filter(Boolean))];
  const m = messagingImpl || init();
  if (!m) return { sent: 0, failed: unique.length, successfulTokens: [], invalidTokens: [], error: 'FCM chưa được cấu hình' };
  const successfulTokens = [];
  const invalidTokens = [];
  let lastError;
  for (let i = 0; i < unique.length; i += MAX_TOKENS_PER_CALL) {
    const chunk = unique.slice(i, i + MAX_TOKENS_PER_CALL);
    try {
      const res = await m.sendEachForMulticast(buildMessage(chunk, message));
      chunk.forEach((token, idx) => {
        const r = res.responses[idx];
        if (r?.success) { successfulTokens.push(token); return; }
        const code = r?.error?.code;
        lastError = code || 'FCM không xác nhận gửi thành công';
        if (INVALID_TOKEN_CODES.has(code)) invalidTokens.push(token);
      });
    } catch (err) {
      // Ghi nhận cả batch chưa xác nhận, tiếp tục batch sau.
      lastError = err.code || 'Lỗi kết nối hoặc xác thực Firebase';
    }
  }
  const sent = successfulTokens.length;
  const failed = unique.length - sent;
  return { sent, failed, successfulTokens, invalidTokens, error: failed ? lastError : undefined };
}

module.exports = { isConfigured, status, sendToTokens, buildMessage, stringifyData };
