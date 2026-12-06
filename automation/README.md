# Automation (bonus): Selenium + Java + TestNG

| Test method | Test case | Checks |
|---|---|---|
| validContactMessageIsAcknowledged | TC-F11 | Contact form success path |
| emptyGuestDetailsAreRejected | TC-N01 | Booking form rejects empty guest details |
| screenDatesAreSentToApi | TC-I01 | Screen dates equal API request dates at 02:00 IST. Fails while the one-day shift exists: that failure is the finding. |

## Run
Needs JDK 17+, Maven and Google Chrome. Selenium Manager downloads the matching driver.

    mvn test
    mvn test -Dheadless=true
    mvn test -DbaseUrl=http://localhost:3003

No credentials are needed. Failure screenshots are saved in `target/screenshots`.
Tests use explicit waits (no fixed sleeps) and create their own data, because the site is shared and resets.
