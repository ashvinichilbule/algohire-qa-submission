-- QA take-home Part 5. Run sql/schema.sql first (PostgreSQL). 'Now' = 2026-03-01 00:00.
-- Outputs: evidence/sql/<ID>.txt

-- ===== 1. Required queries =====

-- R1: Every room with confirmed booking count and booked value; LEFT JOIN keeps rooms with none as 0. LOWER() so the mis-cased "Confirmed" is counted.
SELECT r.id, r.room_number, r.room_type, COUNT(b.id) AS confirmed_bookings, COALESCE(SUM(b.totalprice),0) AS booked_value
FROM rooms r LEFT JOIN bookings b ON b.room_id = r.id AND LOWER(b.status) = 'confirmed'
GROUP BY r.id, r.room_number, r.room_type ORDER BY r.id;
/* Output:
id | room_number | room_type | confirmed_bookings | booked_value 
----+-------------+-----------+--------------------+--------------
  1 | 101         | Single    |                  2 |        17500
  2 | 102         | Double    |                  3 |        28000
  3 | 103         | Twin      |                  1 |         3800
  4 | 201         | Family    |                  2 |        40500
  5 | 202         | Suite     |                  0 |            0
  6 | 101         | Double    |                  1 |         4000
  7 | 203         | Single    |                  0 |            0
(7 rows)
*/

-- R2: Guests (by guest id) with more than one booking, any status. Guests 1 and 4 look like one person; see A9.
SELECT g.id, g.firstname, g.lastname, COUNT(b.id) AS bookings
FROM guests g JOIN bookings b ON b.guest_id = g.id
GROUP BY g.id, g.firstname, g.lastname HAVING COUNT(b.id) > 1 ORDER BY g.id;
/* Output:
id | firstname | lastname | bookings 
----+-----------+----------+----------
  1 | Rahul     | Verma    |        2
  2 | Meera     | Nair     |        2
  6 | Daniel    | Joseph   |        2
(3 rows)
*/

-- R3: Rooms free on the nights of 12 and 13 March; half-open ranges [checkin, checkout) overlap when checkin < 14th and checkout > 12th. Rows with reversed/zero dates (A1) cover no night.
SELECT r.id, r.room_number, r.room_type FROM rooms r
WHERE NOT EXISTS (SELECT 1 FROM bookings b WHERE b.room_id = r.id AND LOWER(b.status) = 'confirmed'
                  AND b.checkin < DATE '2026-03-14' AND b.checkout > DATE '2026-03-12')
ORDER BY r.id;
/* Output:
id | room_number | room_type 
----+-------------+-----------
  2 | 102         | Double
  3 | 103         | Twin
  4 | 201         | Family
  5 | 202         | Suite
  7 | 203         | Single
(5 rows)
*/

-- R4: Booked nights per room in March 2026, clipped to the month. COUNT counts every booked night sold (double-booked nights twice); COUNT DISTINCT shows nights actually occupied.
SELECT r.id, r.room_number, COUNT(n.night) AS nights_sold, COUNT(DISTINCT n.night) AS distinct_nights
FROM rooms r
LEFT JOIN LATERAL (
  SELECT b.id, d::date AS night FROM bookings b
  CROSS JOIN LATERAL generate_series(GREATEST(b.checkin, DATE '2026-03-01')::timestamp,
       (LEAST(b.checkout, DATE '2026-04-01') - 1)::timestamp, INTERVAL '1 day') d
  WHERE b.room_id = r.id AND LOWER(b.status) = 'confirmed') n ON TRUE
GROUP BY r.id, r.room_number ORDER BY r.id;
/* Output:
id | room_number | nights_sold | distinct_nights 
----+-------------+-------------+-----------------
  1 | 101         |           7 |               5
  2 | 102         |           3 |               3
  3 | 103         |           0 |               0
  4 | 201         |           3 |               3
  5 | 202         |           0 |               0
  6 | 101         |           1 |               1
  7 | 203         |           0 |               0
(7 rows)
*/

-- ===== 2. Data audit =====

-- A1: Checkout on or before checkin (reversed or zero-night stay).
-- Likely app bug: No server-side check that checkout is after checkin.
-- Prevention: ALTER TABLE bookings ADD CHECK (checkout > checkin);
SELECT id, room_id, checkin, checkout, totalprice, status FROM bookings WHERE checkout <= checkin ORDER BY id;
/* Output:
id | room_id |  checkin   |  checkout  | totalprice |  status   
----+---------+------------+------------+------------+-----------
  3 |       2 | 2026-03-05 | 2026-03-03 |       8000 | confirmed
  4 |       3 | 2026-03-20 | 2026-03-20 |       3800 | confirmed
(2 rows)
*/

-- A2: Overlapping confirmed bookings for the same room (double booking).
-- Likely app bug: Availability not checked at write time, or checked without a lock (two requests race).
-- Prevention: CREATE EXTENSION btree_gist; ALTER TABLE bookings ADD CONSTRAINT no_overlap EXCLUDE USING gist (room_id WITH =, daterange(checkin, checkout) WITH &&) WHERE (LOWER(status)='confirmed');  -- needs A1 rows fixed first
SELECT a.room_id, a.id AS booking_a, a.checkin, a.checkout, b.id AS booking_b, b.checkin, b.checkout
FROM bookings a JOIN bookings b ON a.room_id = b.room_id AND a.id < b.id AND a.checkin < b.checkout AND b.checkin < a.checkout
WHERE LOWER(a.status)='confirmed' AND LOWER(b.status)='confirmed' ORDER BY 1,2;
/* Output:
room_id | booking_a |  checkin   |  checkout  | booking_b |  checkin   |  checkout  
---------+-----------+------------+------------+-----------+------------+------------
       1 |         1 | 2026-03-10 | 2026-03-14 |         2 | 2026-03-12 | 2026-03-15
(1 row)
*/

-- A3: Bookings that point to a room that does not exist.
-- Likely app bug: Room id not validated, or room deleted without handling its bookings.
-- Prevention: FOREIGN KEY (room_id) REFERENCES rooms(id), room_id NOT NULL
SELECT b.id, b.room_id FROM bookings b LEFT JOIN rooms r ON r.id=b.room_id WHERE r.id IS NULL;
/* Output:
id | room_id 
----+---------
  6 |       9
(1 row)
*/

-- A4: Bookings that point to a guest that does not exist.
-- Likely app bug: Guest deleted without handling bookings, or guest id accepted from the client.
-- Prevention: FOREIGN KEY (guest_id) REFERENCES guests(id), guest_id NOT NULL
SELECT b.id, b.guest_id, b.totalprice FROM bookings b LEFT JOIN guests g ON g.id=b.guest_id WHERE g.id IS NULL;
/* Output:
id | guest_id | totalprice 
----+----------+------------
  7 |       42 |      12000
(1 row)
*/

-- A5: Status values outside the expected lower-case set.
-- Likely app bug: Different code paths write free-text status; exact-match reports silently miss the row (booking 8, value 21000).
-- Prevention: CHECK (status IN ('confirmed','cancelled'))  -- or an ENUM type
SELECT id, status FROM bookings WHERE status NOT IN ('confirmed','cancelled');
/* Output:
id |  status   
----+-----------
  8 | Confirmed
(1 row)
*/

-- A6: Stay dates earlier than the booking creation date (booked in the past).
-- Likely app bug: No past-date validation on create.
-- Prevention: CHECK (checkin >= created_at::date)
SELECT id, checkin, checkout, created_at FROM bookings WHERE checkin < created_at::date;
/* Output:
id |  checkin   |  checkout  |     created_at      
----+------------+------------+---------------------
  5 | 2026-02-10 | 2026-02-13 | 2026-02-20 12:00:00
(1 row)
*/

-- A7: Stored total does not equal nights x room price (only rows where both are computable). Some difference could be a legitimate discount or fee: confirm with product owner.
-- Likely app bug: Total taken from the client, or not recalculated after dates/room change.
-- Prevention: Compute total on the server; enforce with a trigger (a CHECK cannot read another table).
SELECT b.id, r.room_number, b.checkout-b.checkin AS nights, r.price_per_night, b.totalprice, (b.checkout-b.checkin)*r.price_per_night AS expected
FROM bookings b JOIN rooms r ON r.id=b.room_id
WHERE b.checkout > b.checkin AND r.price_per_night IS NOT NULL AND b.totalprice <> (b.checkout-b.checkin)*r.price_per_night ORDER BY b.id;
/* Output:
id | room_number | nights | price_per_night | totalprice | expected 
----+-------------+--------+-----------------+------------+----------
  8 | 201         |      3 |            6500 |      21000 |    19500
(1 row)
*/

-- A8: Rooms with missing or non-positive price.
-- Likely app bug: Admin room form accepted an empty or zero price.
-- Prevention: price_per_night INT NOT NULL CHECK (price_per_night > 0)
SELECT id, room_number, room_type, price_per_night FROM rooms WHERE price_per_night IS NULL OR price_per_night <= 0;
/* Output:
id | room_number | room_type | price_per_night 
----+-------------+-----------+-----------------
  5 | 202         | Suite     |                
  7 | 203         | Single    |               0
(2 rows)
*/

-- A9: Same person registered twice (email differs only by letter case).
-- Likely app bug: Sign-up compares email case-sensitively and does not reuse the existing guest.
-- Prevention: CREATE UNIQUE INDEX ON guests (LOWER(email));
SELECT LOWER(email) AS email, COUNT(*), array_agg(id ORDER BY id) AS guest_ids FROM guests GROUP BY LOWER(email) HAVING COUNT(*) > 1;
/* Output:
email          | count | guest_ids 
-------------------------+-------+-----------
 rahul.verma@example.com |     2 | {1,4}
(1 row)
*/

-- A10: Invalid email format.
-- Likely app bug: No email validation on input.
-- Prevention: CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')
SELECT id, firstname, email FROM guests WHERE email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$';
/* Output:
id | firstname |         email          
----+-----------+------------------------
  5 | Fatima    | fatima.khanexample.com
(1 row)
*/

-- A11: Guests with no phone number (a problem only if phone is mandatory: confirm).
-- Likely app bug: Phone optional on one entry path.
-- Prevention: phone TEXT NOT NULL
SELECT id, firstname, phone FROM guests WHERE phone IS NULL OR TRIM(phone)='';
/* Output:
id | firstname | phone 
----+-----------+-------
  3 | Arjun     | 
(1 row)
*/

-- A12: Two rooms share one room number.
-- Likely app bug: Admin create-room does not check uniqueness.
-- Prevention: UNIQUE (room_number)
SELECT room_number, COUNT(*), array_agg(id) AS room_ids FROM rooms GROUP BY room_number HAVING COUNT(*) > 1;
/* Output:
room_number | count | room_ids 
-------------+-------+----------
 101         |     2 | {1,6}
(1 row)
*/

-- A13: Same captured charge recorded more than once (guest charged twice).
-- Likely app bug: Payment retried or button double-clicked without an idempotency key.
-- Prevention: CREATE UNIQUE INDEX ON payments (booking_id) WHERE kind='charge' AND status='captured';  -- if one charge per booking; else unique idempotency key
SELECT booking_id, amount, paid_at, COUNT(*), array_agg(id) AS payment_ids FROM payments WHERE kind='charge' AND status='captured' GROUP BY booking_id, amount, paid_at HAVING COUNT(*) > 1;
/* Output:
booking_id | amount |       paid_at       | count | payment_ids 
------------+--------+---------------------+-------+-------------
          2 |   7500 | 2026-02-03 11:31:00 |     2 | {2,3}
(1 row)
*/

-- A14: Payments for a booking that does not exist.
-- Likely app bug: Payment captured although booking creation failed, or booking hard-deleted.
-- Prevention: FOREIGN KEY (booking_id) REFERENCES bookings(id)
SELECT p.id, p.booking_id, p.amount, p.status FROM payments p LEFT JOIN bookings b ON b.id=p.booking_id WHERE b.id IS NULL;
/* Output:
id | booking_id | amount |  status  
----+------------+--------+----------
  7 |         15 |   4000 | captured
(1 row)
*/

-- A15: Net captured amount greater than the booking total.
-- Likely app bug: Duplicate charge (booking 2) or amount taken from client / stale price (booking 8).
-- Prevention: Trigger comparing captured sum with totalprice inside the payment transaction.
SELECT b.id, b.totalprice, SUM(p.amount) AS captured FROM bookings b JOIN payments p ON p.booking_id=b.id
WHERE p.status='captured' AND p.kind='charge' GROUP BY b.id, b.totalprice HAVING SUM(p.amount) > b.totalprice ORDER BY b.id;
/* Output:
id | totalprice | captured 
----+------------+----------
  2 |       7500 |    15000
  8 |      21000 |    25000
(2 rows)
*/

-- A16: depositpaid = TRUE but no captured payment (part-payment is a valid deposit, so this only flags bookings with zero captured money).
-- Likely app bug: Flag set from the request or before the payment result; not reverted on failure (booking 11).
-- Prevention: Derive depositpaid from payments, or set it only in the capture transaction.
SELECT b.id, b.status, b.totalprice, (SELECT string_agg(p.status, ',') FROM payments p WHERE p.booking_id=b.id) AS payment_statuses
FROM bookings b WHERE b.depositpaid AND NOT EXISTS (SELECT 1 FROM payments p WHERE p.booking_id=b.id AND p.status='captured') ORDER BY b.id;
/* Output:
id |  status   | totalprice | payment_statuses 
----+-----------+------------+------------------
  7 | confirmed |      12000 | 
 11 | confirmed |       4000 | failed
(2 rows)
*/

-- A17: Cancelled booking still holding captured money with no refund.
-- Likely app bug: Cancel flow does not trigger a refund (confirm refund policy).
-- Prevention: Application workflow plus a daily reconciliation query; not expressible as a column constraint.
SELECT b.id, b.status, p.amount FROM bookings b JOIN payments p ON p.booking_id=b.id AND p.status='captured' AND p.kind='charge'
WHERE LOWER(b.status)='cancelled' AND NOT EXISTS (SELECT 1 FROM payments x WHERE x.booking_id=b.id AND x.kind='refund');
/* Output:
id |  status   | amount 
----+-----------+--------
  9 | cancelled |   7600
(1 row)
*/

-- A18: Messages from a guest that does not exist (cannot be answered).
-- Likely app bug: Guest deleted, or id not validated.
-- Prevention: FOREIGN KEY (guest_id) REFERENCES guests(id)
SELECT m.id, m.guest_id, m.subject, m.is_read FROM messages m LEFT JOIN guests g ON g.id=m.guest_id WHERE g.id IS NULL;
/* Output:
id | guest_id |    subject     | is_read 
----+----------+----------------+---------
  3 |       99 | Refund request | f
(1 row)
*/

-- A19: Timestamps before the guest account was created.
-- Likely app bug: Guest record re-created later, wrong clock or bad import.
-- Prevention: Trigger on insert; server-side DEFAULT now() for timestamps.
SELECT 'booking' AS kind, b.id, b.created_at, g.id AS guest_id, g.created_at AS guest_created FROM bookings b JOIN guests g ON g.id=b.guest_id WHERE b.created_at::date < g.created_at
UNION ALL SELECT 'message', m.id, m.created_at, g.id, g.created_at FROM messages m JOIN guests g ON g.id=m.guest_id WHERE m.created_at::date < g.created_at;
/* Output:
kind   | id |     created_at      | guest_id | guest_created 
---------+----+---------------------+----------+---------------
 booking |  9 | 2026-02-22 07:40:00 |        8 | 2026-02-25
 message |  4 | 2026-02-22 07:45:00 |        8 | 2026-02-25
(2 rows)
*/

-- A20: Occupants versus beds cannot be verified and the accessible flag is never captured on bookings: schema gap, listed for completeness.
-- Likely app bug: Requirements gap: guest count and accessibility need are not stored.
-- Prevention: Add guests_count and accessibility_needed columns.
SELECT column_name FROM information_schema.columns WHERE table_name='bookings' ORDER BY ordinal_position;
/* Output:
column_name 
-------------
 id
 room_id
 guest_id
 checkin
 checkout
 totalprice
 depositpaid
 status
 created_at
(9 rows)
*/

-- ===== 3. From data to API =====
-- A1 (checkout before checkin): POST /booking with checkin 2027-03-05, checkout 2027-03-03.
--   Request/response: evidence/api/BUG-01_checkout_before_checkin.txt
-- A2 (double booking): send the same POST /booking twice. The API has no room field, so this shows
--   that no availability or duplicate check exists; it cannot prove a clash on one particular room.
--   Request/response: evidence/api/SQL-API_overlapping_bookings.txt

-- ===== 4. Bug report: most serious data problem =====
-- BUG-07 in report (A2: one room sold twice for 12 and 13 March). Evidence: evidence/sql/BUG-07_double_booking.txt
