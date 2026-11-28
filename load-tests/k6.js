import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  scenarios: {
    burst: { executor: 'ramping-arrival-rate', startRate: 100, timeUnit: '1s',
      preAllocatedVUs: 200, maxVUs: 1000,
      stages: [{ target: 500, duration: '30s' }, { target: 1000, duration: '60s' }, { target: 100, duration: '30s' }] }
  },
  thresholds: { http_req_failed: ['rate<0.02'], http_req_duration: ['p(95)<500'] }
};

export default function () {
  const seat = 1 + (__VU % 20);
  const res = http.post('http://localhost:5000/holds', JSON.stringify({
    show_id: 1, user_id: 10000 + __VU, seat_ids: [seat]
  }), { headers: { 'Content-Type': 'application/json' } });
  check(res, { 'response received': r => r.status === 201 || r.status === 409 });
  sleep(0.05);
}
