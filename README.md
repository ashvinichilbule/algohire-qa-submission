# Algohire QA Engineer take-home

| Deliverable | Where |
|---|---|
| Report (Parts 1, 2, 4, 6, 7) | report/report.pdf |
| Test cases (Part 3) | test-cases/test-cases.xlsx |
| API collection (Part 4) | api/collection.json, api/environment.json, api/capture-evidence.js |
| SQL (Part 5) | sql/schema.sql, sql/queries.sql |
| Evidence | evidence/ |
| Automation (bonus, Selenium Java + TestNG) | automation/ |
| Walkthrough video (under 3 min) | https://www.loom.com/share/3d02add4b3e24061b50ccdac0bc1d07d |

**Scope:** Tested the guest booking journey and contact form on automationintesting.online, and the restful-booker API (chained flow, auth, behaviour, defect checks). SQL: required queries and a data audit. Not covered: the admin area was only checked once (TC-N04), Session 2 was not done as a timed session, and 21 of the 35 test cases in the Excel file are marked Not run (14 run: 7 Pass, 7 Fail).
**Environment:** Windows 11 laptop, Google Chrome, 5-6 December 2026 (times in IST). Node 20.17.0 for the API scripts, Java 17 and Maven for the Selenium tests.

## Run the API collection
Set `username` and `password` in the environment locally; do not commit them.

    npx newman run api/collection.json -e api/environment.json --env-var username=$API_USER --env-var password=$API_PASS --folder "1 Chained flow"

Folder "3 Defect checks" asserts the expected behaviour, so a failure there is a finding.

## AI tools used
Claude drafted the test cases, collection, SQL, automation and report text, using the products' public source code.
It ran SQL on PostgreSQL 16 and the API and web UI as local builds (web backend simulated).
I verified on the live sites: I re-ran the API collection against restful-booker.herokuapp.com (chained flow passes; the defect checks and BUG-01 to BUG-06 confirmed), and I tested the website by hand on automationintesting.online (BUG-08 to BUG-15). BUG-07 I ran on PostgreSQL in DB Fiddle. The Selenium tests ran on my laptop: 3 tests, 1 expected failure (TC-I01). Claude's own local runs were not counted as evidence.
