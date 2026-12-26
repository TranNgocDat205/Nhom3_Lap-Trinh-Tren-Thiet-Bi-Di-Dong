/**
 * Sơ đồ chỗ của xe khách.
 *  - SLEEPER   : giường nằm 2 tầng. Tầng dưới A1..An, tầng trên B1..Bn (n = TotalSeats / 2).
 *  - LIMOUSINE : 1 tầng, ghế A1..An, mỗi hàng 2 ghế + lối đi + 1 ghế.
 *  - SEATER    : 1 tầng, ghế A1..An, mỗi hàng 2 ghế + lối đi + 2 ghế.
 * App Flutter dùng cùng quy tắc để vẽ sơ đồ.
 */
const LAYOUTS = Object.freeze({
  SLEEPER: { label: 'Giường nằm 2 tầng', floors: 2 },
  LIMOUSINE: { label: 'Limousine', floors: 1 },
  SEATER: { label: 'Ghế ngồi', floors: 1 },
});

function isValidLayout(layout) {
  return Object.prototype.hasOwnProperty.call(LAYOUTS, layout);
}

/** Danh sách mã chỗ hợp lệ của một xe. */
function seatCodes(layout, totalSeats) {
  const codes = [];
  if (layout === 'SLEEPER') {
    const perFloor = Math.floor(totalSeats / 2);
    for (let i = 1; i <= perFloor; i++) codes.push(`A${i}`);
    for (let i = 1; i <= perFloor; i++) codes.push(`B${i}`);
  } else {
    for (let i = 1; i <= totalSeats; i++) codes.push(`A${i}`);
  }
  return codes;
}

/** Chuẩn hoá mã chỗ người dùng gửi lên: " b3 " -> "B3". */
function normalizeSeatCode(code) {
  return String(code || '').trim().toUpperCase();
}

/** Sắp xếp A1, A2, ..., A10, B1, ... */
function compareSeatCodes(a, b) {
  if (a[0] !== b[0]) return a[0] < b[0] ? -1 : 1;
  return Number(a.slice(1)) - Number(b.slice(1));
}

module.exports = { LAYOUTS, isValidLayout, seatCodes, normalizeSeatCode, compareSeatCodes };
