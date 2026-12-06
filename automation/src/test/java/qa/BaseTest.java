package qa;

import org.openqa.selenium.*;
import org.openqa.selenium.chrome.ChromeDriver;
import org.openqa.selenium.chrome.ChromeOptions;
import org.openqa.selenium.support.ui.ExpectedConditions;
import org.openqa.selenium.support.ui.WebDriverWait;
import org.testng.ITestResult;
import org.testng.annotations.AfterMethod;
import org.testng.annotations.BeforeMethod;

import java.io.IOException;
import java.nio.file.*;
import java.time.Duration;
import java.util.Map;

public class BaseTest {
    protected static final String BASE_URL =
            System.getProperty("baseUrl", "https://automationintesting.online");

    protected ChromeDriver driver;
    protected WebDriverWait wait;

    @BeforeMethod
    public void openBrowser() {
        ChromeOptions options = new ChromeOptions();
        options.addArguments("--window-size=1366,900");
        if (Boolean.getBoolean("headless")) options.addArguments("--headless=new", "--no-sandbox");
        String binary = System.getProperty("chromeBinary");
        if (binary != null) options.setBinary(binary);

        driver = new ChromeDriver(options);
        // The expected dates in the tests assume an Indian user.
        driver.executeCdpCommand("Emulation.setTimezoneOverride", Map.of("timezoneId", "Asia/Kolkata"));
        wait = new WebDriverWait(driver, Duration.ofSeconds(20));
    }

    @AfterMethod(alwaysRun = true)
    public void closeBrowser(ITestResult result) throws IOException {
        if (driver == null) return;
        if (!result.isSuccess()) {
            Path folder = Files.createDirectories(Paths.get("target", "screenshots"));
            Files.write(folder.resolve(result.getName() + ".png"),
                    driver.getScreenshotAs(OutputType.BYTES));
        }
        driver.quit();
    }

    /** Opens the home page and waits until the room list has loaded. */
    protected void openHome() {
        driver.get(BASE_URL + "/");
        wait.until(ExpectedConditions.presenceOfElementLocated(roomBookLink()));
    }

    protected By roomBookLink() {
        return By.xpath("//*[@id='rooms']//a[contains(.,'Book now')]");
    }

    protected By button(String text) {
        return By.xpath("//button[normalize-space()='" + text + "']");
    }

    protected WebElement visible(By locator) {
        return wait.until(ExpectedConditions.visibilityOfElementLocated(locator));
    }

    /** Scrolls the element to the middle first, so the sticky header cannot cover it. */
    protected void click(By locator) {
        WebElement element = wait.until(ExpectedConditions.elementToBeClickable(locator));
        driver.executeScript("arguments[0].scrollIntoView({block:'center', behavior:'instant'});", element);
        wait.until(ExpectedConditions.elementToBeClickable(element)).click();
    }
}
