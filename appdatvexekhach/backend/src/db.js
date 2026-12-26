const sql = require('mssql');
const config = require('./config');

function buildConfig(databaseOverride) {
  const c = config.db;
  const cfg = {
    server: c.server,
    database: databaseOverride || c.database,
    user: c.user,
    password: c.password,
    options: {
      encrypt: c.encrypt,
      trustServerCertificate: c.trustServerCertificate,
      useUTC: true,
    },
    pool: { max: 10, min: 0, idleTimeoutMillis: 30000 },
  };
  if (c.instanceName) {
    cfg.options.instanceName = c.instanceName;
  } else {
    cfg.port = c.port;
  }
  return cfg;
}

let poolPromise = null;

/** Lấy connection pool dùng chung cho toàn bộ app. */
function getPool() {
  if (!poolPromise) {
    poolPromise = new sql.ConnectionPool(buildConfig())
      .connect()
      .catch((err) => {
        poolPromise = null;
        throw err;
      });
  }
  return poolPromise;
}

/** Chạy một câu SQL với tham số: query('SELECT ... WHERE Id=@id', { id: [sql.Int, 5] }) */
async function query(text, params = {}, executor) {
  const target = executor || (await getPool());
  const request = target.request ? target.request() : new sql.Request(target);
  for (const [name, [type, value]] of Object.entries(params)) {
    request.input(name, type, value);
  }
  const result = await request.query(text);
  return result.recordset || [];
}

/** Chạy fn trong một transaction; tự commit hoặc rollback. */
async function withTransaction(fn) {
  const pool = await getPool();
  const tx = new sql.Transaction(pool);
  await tx.begin();
  try {
    const out = await fn(tx);
    await tx.commit();
    return out;
  } catch (err) {
    try {
      await tx.rollback();
    } catch (_) {
      // transaction có thể đã bị SQL Server tự huỷ
    }
    throw err;
  }
}

/** Lỗi vi phạm UNIQUE của SQL Server (2627: constraint, 2601: index). */
function isUniqueViolation(err) {
  const n = err && (err.number || (err.originalError && err.originalError.info && err.originalError.info.number));
  return n === 2627 || n === 2601;
}

module.exports = { sql, getPool, query, withTransaction, isUniqueViolation, buildConfig };
