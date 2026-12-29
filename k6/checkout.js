// Buys products through the shop and fails if checkout misses its SLO.
//   k6 run k6/checkout.js
//   k6 run -e RATE=5 -e DURATION=10m k6/checkout.js
import http from 'k6/http';
import { check, fail } from 'k6';
import { Rate, Trend } from 'k6/metrics';

const BASE_URL = (__ENV.BASE_URL || 'http://localhost:30080').replace(/\/$/, '');
const RATE = Number(__ENV.RATE || 2); // checkouts per second
const DURATION = __ENV.DURATION || '2m';
const SLO_TARGET = Number(__ENV.SLO_TARGET || 0.99); // same number as slo_target in Terraform
const P95_MS = Number(__ENV.P95_MS || 1000);

const checkoutOk = new Rate('checkout_ok');
const checkoutTime = new Trend('checkout_time', true);

export const options = {
  scenarios: {
    checkout: {
      // Starts a fixed number per second, even when the shop slows down, as real users would.
      executor: 'constant-arrival-rate',
      rate: RATE,
      timeUnit: '1s',
      duration: DURATION,
      preAllocatedVUs: Math.max(5, RATE * 2),
      maxVUs: Math.max(50, RATE * 20),
    },
  },
  thresholds: {
    checkout_ok: [`rate>=${SLO_TARGET}`],
    checkout_time: [`p(95)<${P95_MS}`],
    dropped_iterations: ['count==0'], // otherwise the test did not send the load it claims
  },
};

// Without a timeout, requests that hang are cut off at the end of the test and never counted.
const json = { headers: { 'Content-Type': 'application/json' }, timeout: '10s' };

export function setup() {
  const res = http.get(`${BASE_URL}/api/products?currencyCode=USD`);
  if (res.status !== 200) fail(`Shop not reachable at ${BASE_URL} (status ${res.status})`);
  return res.json().map((p) => p.id);
}

export default function (products) {
  const userId = `k6-${__VU}-${__ITER}-${Date.now()}`;
  const productId = products[Math.floor(Math.random() * products.length)];

  const cart = http.post(
    `${BASE_URL}/api/cart`,
    JSON.stringify({ userId, item: { productId, quantity: 1 } }),
    json
  );

  // Made-up customer. The card is a sample number from the demo's own test data.
  const res = http.post(
    `${BASE_URL}/api/checkout`,
    JSON.stringify({
      userId,
      email: 'k6@example.com',
      address: {
        streetAddress: '1 Test Street',
        zipCode: '94043',
        city: 'Mountain View',
        state: 'CA',
        country: 'United States',
      },
      userCurrency: 'USD',
      creditCard: {
        creditCardNumber: '4432-8015-6152-0454',
        creditCardExpirationMonth: 1,
        creditCardExpirationYear: 2039,
        creditCardCvv: 672,
      },
    }),
    json
  );

  checkoutOk.add(res.status === 200);
  checkoutTime.add(res.timings.duration);
  check(cart, { 'item added to cart': (r) => r.status === 200 });
  check(res, { 'order placed': (r) => r.status === 200 });
}
