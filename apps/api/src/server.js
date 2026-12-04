'use strict';

const express = require('express');
const { Pool } = require('pg');

const PORT = Number(process.env.PORT || 3000);
const VERSION = process.env.APP_VERSION || 'dev';

const pool = new Pool({
  host: process.env.DB_HOST,
  port: Number(process.env.DB_PORT || 5432),
  database: process.env.DB_NAME,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  max: Number(process.env.DB_POOL_MAX || 5),
  connectionTimeoutMillis: 2000,
});

// Si PostgreSQL se reinicia, las conexiones inactivas fallan; no se debe caer el proceso
pool.on('error', (err) => log('error', 'conexion a la base de datos perdida', { error: err.message }));

// Logs en JSON para consultarlos facilmente en CloudWatch
function log(level, msg, extra = {}) {
  console.log(JSON.stringify({ time: new Date().toISOString(), level, msg, version: VERSION, ...extra }));
}

const app = express();
app.disable('x-powered-by');
app.use(express.json({ limit: '10kb' }));

app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    if (req.path === '/healthz' || req.path === '/readyz') return;
    log('info', 'request', {
      method: req.method,
      path: req.path,
      status: res.statusCode,
      ms: Date.now() - start,
      pod: process.env.HOSTNAME,
    });
  });
  next();
});

// Liveness: solo el proceso. No depende de la base de datos.
app.get('/healthz', (req, res) => res.json({ status: 'ok' }));

// Readiness: el pod recibe trafico solo si puede consultar la base de datos
app.get('/readyz', async (req, res) => {
  try {
    await pool.query('SELECT 1');
    res.json({ status: 'ready' });
  } catch (err) {
    log('warn', 'base de datos no disponible', { error: err.message });
    res.status(503).json({ status: 'not-ready' });
  }
});

app.get('/api/products', async (req, res) => {
  const { rows } = await pool.query(
    'SELECT id, name, price::float AS price, created_at FROM products ORDER BY id DESC LIMIT 100',
  );
  res.json({ version: VERSION, pod: process.env.HOSTNAME, products: rows });
});

app.post('/api/products', async (req, res) => {
  const name = typeof req.body?.name === 'string' ? req.body.name.trim() : '';
  const price = Number(req.body?.price);
  if (!name || name.length > 120 || !Number.isFinite(price) || price < 0 || price > 1000000) {
    return res.status(400).json({ error: 'Se requiere name (1-120 caracteres) y price (0 a 1000000)' });
  }
  const { rows } = await pool.query(
    'INSERT INTO products (name, price) VALUES ($1, $2) RETURNING id, name, price::float AS price, created_at',
    [name, price],
  );
  res.status(201).json({ version: VERSION, product: rows[0] });
});

app.use((err, req, res, _next) => {
  const status = err.status || 500;
  log('error', 'error en la peticion', { error: err.message, status });
  res.status(status).json({ error: status < 500 ? 'Peticion invalida' : 'Error interno' });
});

const server = app.listen(PORT, () => log('info', 'api escuchando', { port: PORT }));
// Mayor que el idle timeout del ALB (60 s) para evitar errores 502
server.keepAliveTimeout = 65000;
server.headersTimeout = 66000;

// Apagado ordenado: termina las peticiones en curso antes de salir
function shutdown(signal) {
  log('info', 'apagando', { signal });
  server.close(async () => {
    await pool.end();
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10000).unref();
}
process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
