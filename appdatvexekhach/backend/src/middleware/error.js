const { HttpError } = require('../utils/httpError');

function notFoundHandler(req, res) {
  res.status(404).json({ message: `Không tìm thấy API ${req.method} ${req.originalUrl}` });
}

// eslint-disable-next-line no-unused-vars
function errorHandler(err, _req, res, _next) {
  if (err instanceof HttpError) {
    return res.status(err.status).json({ message: err.message, code: err.code });
  }
  if (err && err.type === 'entity.parse.failed') {
    return res.status(400).json({ message: 'Dữ liệu JSON không hợp lệ' });
  }
  if (err && (err.number === 547 || err.originalError?.info?.number === 547)) return res.status(400).json({ message: 'Dữ liệu vi phạm ràng buộc cơ sở dữ liệu' });
  if (err && err.type === 'entity.too.large') return res.status(413).json({ message: 'Dữ liệu gửi lên quá lớn' });
  console.error('[ERROR]', err.message);
  return res.status(500).json({ message: 'Lỗi máy chủ, vui lòng thử lại sau' });
}

module.exports = { notFoundHandler, errorHandler };
