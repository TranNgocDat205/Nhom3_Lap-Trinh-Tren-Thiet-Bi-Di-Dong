class HttpError extends Error {
  constructor(status, message, code) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const badRequest = (msg) => new HttpError(400, msg, 'BAD_REQUEST');
const unauthorized = (msg = 'Bạn chưa đăng nhập') => new HttpError(401, msg, 'UNAUTHORIZED');
const forbidden = (msg = 'Bạn không có quyền thực hiện thao tác này') => new HttpError(403, msg, 'FORBIDDEN');
const notFound = (msg = 'Không tìm thấy dữ liệu') => new HttpError(404, msg, 'NOT_FOUND');
const conflict = (msg) => new HttpError(409, msg, 'CONFLICT');

module.exports = { HttpError, badRequest, unauthorized, forbidden, notFound, conflict };
