// Prueba de carga de 5 minutos contra /api/products
// Uso: k6 run -e BASE_URL=http://<dns-del-alb> load-test/k6.js
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.BASE_URL;
if (!BASE_URL) throw new Error('Falta -e BASE_URL=http://<dns-del-alb>');

export const options = {
  stages: [
    { duration: '30s', target: 30 }, // subida
    { duration: '4m', target: 60 }, // carga sostenida
    { duration: '30s', target: 0 }, // bajada
  ],
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<2000'],
  },
};

export default function () {
  const res = http.get(`${BASE_URL}/api/products`);
  check(res, { 'status 200': (r) => r.status === 200 });
}
