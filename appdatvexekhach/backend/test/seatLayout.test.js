const test = require('node:test');
const assert = require('node:assert');
const { seatCodes, compareSeatCodes, normalizeSeatCode } = require('../src/utils/seatLayout');

test('Xe giường nằm 34 chỗ: 17 giường tầng dưới (A) + 17 giường tầng trên (B)', () => {
  const codes = seatCodes('SLEEPER', 34);
  assert.equal(codes.length, 34);
  assert.equal(codes.filter((c) => c.startsWith('A')).length, 17);
  assert.equal(codes.filter((c) => c.startsWith('B')).length, 17);
  assert.ok(codes.includes('B17'));
  assert.ok(!codes.includes('A18'));
});

test('Limousine 9 chỗ: A1..A9', () => {
  assert.deepEqual(seatCodes('LIMOUSINE', 9), ['A1', 'A2', 'A3', 'A4', 'A5', 'A6', 'A7', 'A8', 'A9']);
});

test('Sắp xếp mã chỗ theo tầng rồi theo số', () => {
  assert.deepEqual(['B2', 'A10', 'A2', 'B1'].sort(compareSeatCodes), ['A2', 'A10', 'B1', 'B2']);
});

test('Chuẩn hoá mã chỗ', () => {
  assert.equal(normalizeSeatCode(' b3 '), 'B3');
});
