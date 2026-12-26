const express = require('express');
const cors = require('cors');
const { notFoundHandler, errorHandler } = require('./middleware/error');

const app = express();
app.set('trust proxy', true);
app.use(cors());
app.use(express.json({ limit: '100kb' }));
// Express 5 để req.body = undefined khi request không có body
app.use((req, _res, next) => {
  if (req.body === undefined) req.body = {};
  next();
});

// Log ngắn gọn từng request
app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    const url = req.originalUrl.replace(/vnp_SecureHash=[^&]+/, 'vnp_SecureHash=***');
    console.log(`${req.method} ${url} -> ${res.statusCode} (${Date.now() - start}ms)`);
  });
  next();
});

app.get('/api/health', (_req, res) => res.json({ ok: true, time: new Date().toISOString() }));

app.use('/api/auth', require('./routes/auth'));
app.use('/api/trips', require('./routes/trips'));
app.use('/api/bookings', require('./routes/bookings'));
app.use('/api/payments', require('./routes/payments'));
app.use('/api/staff', require('./routes/staff'));
app.use('/api/admin', require('./routes/admin'));

app.use(notFoundHandler);
app.use(errorHandler);

module.exports = app;
