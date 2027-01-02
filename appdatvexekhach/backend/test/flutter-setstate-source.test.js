const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

function dartFiles(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
    const file = path.join(dir, entry.name);
    return entry.isDirectory() ? dartFiles(file) : entry.name.endsWith('.dart') ? [file] : [];
  });
}
test('Flutter không trả Future từ setState khi thay đổi FutureBuilder', () => {
  const dir = path.join(__dirname, '..', '..', 'app', 'lib');
  const errors = [];
  for (const file of dartFiles(dir)) {
    const code = fs.readFileSync(file, 'utf8');
    if (/setState\s*\(\s*\(\s*\)\s*(?:=>\s*_future\s*=|async\b)/.test(code)) {
      errors.push(path.relative(dir, file));
    }
  }
  assert.deepEqual(errors, [], 'Callback setState phải đồng bộ và trả void');
});
