// A month as calendar cells, weeks from Monday. Pure functions, no QML.

// The cells for a month (`month` 0–11): a blank (day 0) for each weekday
// before the 1st, then each day; `today` marks the day given (0 = none)...
function monthCells(year, month, today) {
    // getDay(): Sunday 0 … Saturday 6 → Monday first: Monday 0 … Sunday 6...
    const blanks = (new Date(year, month, 1).getDay() + 6) % 7;
    // Day 0 of next month is this month's last day...
    const days = new Date(year, month + 1, 0).getDate();
    const cells = [];
    for (let i = 0; i < blanks; i++) cells.push({ day: 0, today: false });
    for (let d = 1; d <= days; d++) cells.push({ day: d, today: d === today });
    return cells;
}

// Guarded: `module` doesn't exist in QML's JS engine...
if (typeof module !== "undefined") {
    module.exports = { monthCells };
}

// ---- Self-check (run: node modules/timekeeping/Calendar.js) ----

function runSelfCheck() {
    // November 2026 starts on a Sunday: six blanks, then 30 days...
    const nov = monthCells(2026, 10, 25);
    assertEqual([nov.length, nov[5].day, nov[6].day, nov[nov.length - 1].day], [36, 0, 1, 30], "Nov 2026");
    assertEqual(nov.filter(c => c.today).map(c => c.day), [25], "today marked");
    // June 2026 starts on a Monday: no blanks...
    assertEqual(monthCells(2026, 5, 0)[0].day, 1, "Jun 2026: no blanks");
    // February 2028 (leap year) has 29 days...
    const feb = monthCells(2028, 1, 0);
    assertEqual(feb[feb.length - 1].day, 29, "leap February");
    console.log("Calendar self-check passed");
}

function assertEqual(actual, expected, label) {
    if (JSON.stringify(actual) !== JSON.stringify(expected)) throw new Error(`[Calendar self-check] ${label}: got ${JSON.stringify(actual)}, expected ${JSON.stringify(expected)}`);
}

// Only when run directly with node...
if (typeof require !== "undefined" && require.main === module) {
    runSelfCheck();
}
