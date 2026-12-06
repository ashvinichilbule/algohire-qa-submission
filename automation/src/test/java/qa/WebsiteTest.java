package qa;

import org.openqa.selenium.By;
import org.testng.Assert;
import org.testng.annotations.Test;

import java.util.Map;

public class WebsiteTest extends BaseTest {
    // Made-up data only.
    private static final String NAME = "Qa Candidate";

    @Test(description = "TC-F11: a valid contact message is acknowledged")
    public void validContactMessageIsAcknowledged() {
        String subject = "QA enquiry " + System.currentTimeMillis();
        openHome();

        type("ContactName", NAME);
        type("ContactEmail", "qa.candidate@example.com");
        type("ContactPhone", "00000000000");
        type("ContactSubject", subject);
        type("ContactDescription", "Automated test message, please ignore it. Thank you.");
        click(button("Submit"));

        By thanks = By.xpath("//h3[contains(.,'Thanks for getting in touch')]");
        Assert.assertTrue(visible(thanks).getText().contains(NAME), "name missing in thank-you");
        Assert.assertTrue(driver.findElement(By.tagName("body")).getText().contains(subject),
                "subject missing in thank-you");
    }

    @Test(description = "TC-N01: empty guest details are rejected with a message")
    public void emptyGuestDetailsAreRejected() {
        openHome();
        click(roomBookLink());
        click(By.id("doReservation"));
        click(button("Reserve Now"));

        String errors = visible(By.cssSelector(".alert-danger")).getText().toLowerCase();
        Assert.assertTrue(errors.contains("firstname"), "no first name error, got: " + errors);
        Assert.assertTrue(driver.findElements(By.xpath("//*[contains(text(),'Booking Confirmed')]")).isEmpty(),
                "booking was confirmed without guest details");
    }

    @Test(description = "TC-I01: dates on screen are the dates sent to the API")
    public void screenDatesAreSentToApi() {
        // Freeze the browser clock at 02:00 IST. That is still the previous day in UTC,
        // so a wrong time zone conversion shows up.
        String fakeClock = "const Real = Date; const now = new Real('2027-03-10T02:00:00+05:30').getTime();"
                + "window.Date = class extends Real {"
                + "  constructor(...a) { if (a.length) super(...a); else super(now); }"
                + "  static now() { return now; } };";
        driver.executeCdpCommand("Page.addScriptToEvaluateOnNewDocument", Map.of("source", fakeClock));
        openHome();

        String onScreen = visible(By.cssSelector("#booking input")).getAttribute("value");
        Assert.assertEquals(onScreen, "10/03/2027", "check-in shown on screen");
        click(button("Check Availability"));

        String requestUrl = wait.until(d -> (String) driver.executeScript(
                "const e = performance.getEntriesByType('resource')"
                        + ".find(r => r.name.includes('room?checkin=')); return e ? e.name : null;"));
        Assert.assertTrue(requestUrl.contains("checkin=2027-03-10&checkout=2027-03-11"),
                "screen showed 10/03 to 11/03 but request was: " + requestUrl);
    }

    private void type(String testId, String value) {
        visible(By.cssSelector("[data-testid='" + testId + "']")).sendKeys(value);
    }
}
