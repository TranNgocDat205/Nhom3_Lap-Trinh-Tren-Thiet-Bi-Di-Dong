// SSE: chỉ gửi tín hiệu thay đổi; dữ liệu thật vẫn lấy qua REST có phân quyền.
const clients = new Set();
const frame = (data) => 'data: ' + JSON.stringify(data) + '\n\n';

function write(client, chunk) {
  try {
    if (client.res.destroyed || client.res.writableEnded || !client.res.write(chunk)) {
      client.close();
    }
  } catch (_) {
    client.close();
  }
}

function subscribe(req, res) {
  const user = req.user;
  // Giới hạn stream mỗi tài khoản, tránh tích lũy kết nối bị bỏ quên.
  const existing = [...clients].filter(c => c.user.id === user.id);
  if (existing.length >= 8) existing[0].close();
  res.status(200).set({
    'Content-Type': 'text/event-stream; charset=utf-8',
    'Cache-Control': 'no-cache, no-store, no-transform',
    'X-Accel-Buffering': 'no',
  });
  res.flushHeaders();
  let heartbeat, expiry;
  const client = { user, res, close: () => {
    clients.delete(client);
    clearInterval(heartbeat);
    clearTimeout(expiry);
    if (!res.writableEnded && !res.destroyed) res.end();
  }};
  clients.add(client);
  res.on('close', client.close);
  res.on('error', client.close);
  // Kết nối có tuổi thọ hữu hạn: khi nối lại JWT, role, IsActive được kiểm tra lại.
  heartbeat = setInterval(() => write(client, ': heartbeat\n\n'), 15000);
  expiry = setTimeout(client.close, 60000);
  heartbeat.unref();
  expiry.unref();
  write(client, frame({ type: 'sync' }));
}

function broadcast(event, allowed = () => true) {
  const chunk = frame(event);
  for (const client of clients) {
    if (allowed(client.user)) write(client, chunk);
  }
}

// Ghế/tình trạng chuyến là thông tin công khai, không chứa mã vé, người đặt.
function tripChanged(tripId) {
  broadcast({ type: 'trip', tripId });
}
// Cho chủ đơn, nhân viên và admin; không phát mã vé hoặc dữ liệu hành khách.
function bookingChanged({ bookingId, tripId, userId }) {
  broadcast({ type: 'booking', bookingId, tripId },
    user => user.role === 'ADMIN' || user.role === 'STAFF' || user.id === userId);
}
function inboxChanged(userId) {
  broadcast({ type: 'inbox' }, user => user.role === 'STAFF' && user.id === userId);
}
function syncAll() {
  broadcast({ type: 'sync' });
}

module.exports = { subscribe, tripChanged, bookingChanged, inboxChanged, syncAll };
