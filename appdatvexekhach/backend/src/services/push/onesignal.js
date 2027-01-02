/**
 * OneSignal qua REST API (không cần thư viện, dùng fetch có sẵn của Node 18+).
 * App gọi OneSignal.login("<id người dùng>") nên backend nhắm người nhận bằng external_id.
 *
 * Cấu hình trong .env: ONESIGNAL_APP_ID và ONESIGNAL_REST_API_KEY
 * (OneSignal Dashboard > Settings > Keys & IDs).
 */
const config = require('../../config');

const MAX_ALIASES_PER_CALL = 20000; // giới hạn include_aliases của OneSignal

function isConfigured() {
  return Boolean(config.onesignal.appId && config.onesignal.restApiKey);
}

function status() {
  return { configured: isConfigured(), error: null };
}

/** Tạo body của request gửi thông báo (tách riêng để kiểm thử). */
function buildPayload(externalIds, { title, body, data }) {
  return {
    app_id: config.onesignal.appId,
    target_channel: 'push',
    include_aliases: { external_id: externalIds.map(String) },
    // OneSignal bắt buộc có bản tiếng Anh ("en"); máy tiếng Việt sẽ hiện bản "vi"
    headings: { en: title, vi: title },
    contents: { en: body, vi: body },
    data: data || {},
    // Dùng cùng notification channel Android đã tạo bởi app.
    existing_android_channel_id: 'xekhach_transactions_v1',
    small_icon: 'ic_notification',
    priority: 10,
  };
}

/**
 * Gửi tới các người dùng có external_id trong danh sách.
 * @returns {Promise<{sent:number, failed:number, providerId?:string, error?:string}>}
 */
async function sendToUsers(userIds, message, { fetchImpl = fetch } = {}) {
  if (!isConfigured()) return { sent: 0, failed: 0, error: 'OneSignal chưa được cấu hình' };
  const ids = [...new Set(userIds.map(String))];
  let sent = 0;
  let failed = 0;
  let providerId;
  let error;
  for (let i = 0; i < ids.length; i += MAX_ALIASES_PER_CALL) {
    const chunk = ids.slice(i, i + MAX_ALIASES_PER_CALL);
    try {
      const res = await fetchImpl(config.onesignal.apiUrl, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Key ${config.onesignal.restApiKey}`,
        },
        body: JSON.stringify(buildPayload(chunk, message)),
        signal: AbortSignal.timeout(15000),
      });
      const json = await res.json().catch(() => ({}));
      if (!res.ok) {
        failed += chunk.length;
        error = describeErrors(json.errors) || `OneSignal trả lỗi HTTP ${res.status}`;
        continue;
      }
      // id rỗng: không người nào trong danh sách đang đăng ký nhận thông báo
      const invalidList = json.errors?.invalid_aliases?.external_id;
      const invalid = Array.isArray(invalidList)
        ? [...new Set(invalidList.map(String))].filter(id => chunk.includes(id))
        : [];
      if (!json.id) {
        failed += chunk.length;
        error = describeErrors(json.errors) || 'Không có thiết bị nào đăng ký nhận thông báo';
        continue;
      }
      providerId = json.id;
      sent += chunk.length - invalid.length;
      failed += invalid.length;
      if (invalid.length) error = `${invalid.length} người dùng chưa mở app/đăng nhập trên thiết bị nào`;
    } catch (_) {
      failed += chunk.length;
      error = 'Lỗi kết nối OneSignal';
    }
  }
  return { sent, failed, providerId, error };
}

function describeErrors(errors) {
  if (!errors) return null;
  if (Array.isArray(errors)) return errors.join('; ');
  if (typeof errors === 'object') return JSON.stringify(errors);
  return String(errors);
}

module.exports = { isConfigured, status, sendToUsers, buildPayload };
