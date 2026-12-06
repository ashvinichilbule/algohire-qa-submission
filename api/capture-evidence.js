// Saves real request/response pairs to ../evidence/api/. Node 18+.
// Usage:  node capture-evidence.js        (set API_USER and API_PASS first)
const fs = require('fs'), path = require('path');
const BASE = process.env.BASE_URL || 'https://restful-booker.herokuapp.com';
const { API_USER, API_PASS } = process.env;
if (!API_USER || !API_PASS) { console.error('Set API_USER and API_PASS'); process.exit(1); }
const OUT = path.join(__dirname, '..', 'evidence', 'api');
fs.mkdirSync(OUT, { recursive: true });
const JSON_H = { 'Content-Type': 'application/json', Accept: 'application/json' };
const BASIC = 'Basic ' + Buffer.from(`${API_USER}:${API_PASS}`).toString('base64');
const booking = (over = {}) => ({ firstname: 'Qatest', lastname: 'Candidate', totalprice: 450, depositpaid: true,
  bookingdates: { checkin: '2027-03-10', checkout: '2027-03-14' }, ...over });
let log = [];

async function call(method, url, { headers = JSON_H, body } = {}) {
  const raw = body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body);
  const started = Date.now();
  const res = await fetch(BASE + url, { method, headers, body: raw });
  const text = await res.text();
  const safe = { ...headers };
  if (safe.Authorization) safe.Authorization = 'Basic <redacted>';
  log.push([`Time: ${new Date().toISOString()}  (${Date.now() - started} ms)`, `> ${method} ${BASE}${url}`,
    ...Object.entries(safe).map(([k, v]) => `> ${k}: ${v}`), raw ? `> body: ${raw.replace(API_PASS, '<redacted>')}` : '',
    `< ${res.status} ${res.statusText}`, `< content-type: ${res.headers.get('content-type')}`, `< body: ${text}`, ''].filter(Boolean).join('\n'));
  try { return { status: res.status, json: JSON.parse(text) }; } catch { return { status: res.status }; }
}
const create = async (over) => (await call('POST', '/booking', { body: booking(over) })).json?.bookingid;
const dates = (checkin, checkout) => ({ bookingdates: { checkin, checkout } });

const cases = {
  'BUG-01_checkout_before_checkin': () => create(dates('2027-03-05', '2027-03-03')),
  'BUG-02_partial_date_patch_destroys_checkout': async () => {
    const id = await create(dates('2027-05-10', '2027-05-12'));
    await call('PATCH', `/booking/${id}`, { headers: { ...JSON_H, Authorization: BASIC }, body: { bookingdates: { checkin: '2027-05-11' } } });
    await call('GET', `/booking/${id}`);
  },
  'BUG-03_xml_depositpaid_false_saved_true': () => call('POST', '/booking', {
    headers: { 'Content-Type': 'text/xml', Accept: 'application/xml' },
    body: '<booking><firstname>Qatest</firstname><lastname>Candidate</lastname><totalprice>100</totalprice><depositpaid>false</depositpaid><bookingdates><checkin>2027-01-01</checkin><checkout>2027-01-02</checkout></bookingdates></booking>' }),
  'BUG-04_missing_fields_500': () => call('POST', '/booking', { body: { firstname: 'Qatest' } }),
  'BUG-05_wrong_types_accepted': () => create({ totalprice: 'abc', depositpaid: 'false' }),
  'BUG-06_checkin_filter_excludes_equal_date': async () => {
    const id = await create({ firstname: 'Filtertest', ...dates('2031-06-15', '2031-06-18') });
    console.log('  BUG-06 booking id', id);
    await call('GET', '/booking?firstname=Filtertest&checkin=2031-06-15');
    await call('GET', '/booking?firstname=Filtertest&checkout=2031-06-01');
  },
  'DOC-01_bad_credentials_200': () => call('POST', '/auth', { body: { username: API_USER, password: 'not-the-password' } }),
  'SQL-API_overlapping_bookings': async () => { await create(); await create(); },
  'EXTRA_negative_price': () => create({ totalprice: -500 }),
  'EXTRA_unparseable_dates': () => create(dates('abc', 'xyz')),
};

(async () => {
  for (const [name, run] of Object.entries(cases)) {
    log = [];
    try { await run(); } catch (e) { log.push('ERROR: ' + e.message); }
    fs.writeFileSync(path.join(OUT, name + '.txt'), log.join('\n'));
    console.log(name, '->', log.map(l => (l.match(/^< (\d{3})/m) || [])[1]).join(', '));
  }
  console.log('Saved to', OUT, '- READ each file and confirm it matches the report.');
})();
