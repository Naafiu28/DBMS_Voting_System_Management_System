"""Walks through the pages like a person, in a real browser.

    python tests/browser.py http://localhost:8000          the folder "web", served as files: the demo
    python tests/browser.py http://localhost:8080 mysql    the same pages on PHP, with a fresh database
"""
import os
import sys
import time

from playwright.sync_api import expect, sync_playwright

BASE = sys.argv[1].rstrip("/") + "/"
MYSQL = "mysql" in sys.argv
CHROME = os.environ.get("CHROME")
GL = ["--no-sandbox", "--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"]
problems = []
expect.set_options(timeout=30_000)  # test machines draw 3D without a graphics card


def watch(page):
    page.on("pageerror", lambda error: problems.append(f"{page.url}: {error}"))
    page.on("console", lambda m: m.type == "error" and "40" not in m.text and problems.append(f"{page.url}: {m.text}"))
    page.set_default_timeout(20_000)
    return page


def go(page, where=""):
    page.goto(f"{BASE}#/{where}")
    page.reload()
    page.wait_for_selector("main h1")


def sign_in(page, code, password="voter123"):
    go(page)
    page.get_by_label("Student ID").fill(code)
    page.get_by_label("Password").fill(password)
    page.get_by_role("button", name="Get my ballot papers").click()


def officer(page, name="admin", password="admin123"):
    go(page, "desk")
    page.get_by_label("User name").fill(name)
    page.get_by_label("Password").fill(password)
    page.get_by_role("button", name="Sign in").click()
    expect(page.get_by_role("heading", name="Students to check")).to_be_visible()


def sign_out(page):
    page.get_by_role("banner").get_by_role("button", name="Sign out").click()
    expect(page.get_by_role("banner").get_by_role("button", name="Sign out")).to_have_count(0)


def stamp(page, *names):
    for name in names:
        page.get_by_role("radio", name=name).check(force=True)


def student_votes(page):
    sign_in(page, "011221005", "wrong")
    expect(page.get_by_role("alert")).to_have_text("That ID and password don't match")
    sign_in(page, "011221005")
    expect(page.get_by_role("heading", level=1)).to_have_text("Tasnima, stamp one box on each paper")
    stamp(page, "Aisha Rahman", "Tanvir Ahmed")
    drop = page.get_by_role("button", name="Fold them and drop them in")
    drop.click()
    expect(page.get_by_role("alert")).to_have_text("One paper has no stamp yet.")
    page.get_by_role("group", name="General secretary").get_by_role("radio", name="None of these").check(force=True)
    drop.click()
    expect(page.get_by_role("heading", level=1)).to_have_text("Your vote is in the box, Tasnima")
    expect(page.locator(".inked")).to_contain_text("3 papers, folded, among 90.")
    page.reload()
    expect(page.get_by_role("heading", level=1)).to_have_text("Your vote is in the box, Tasnima")
    sign_out(page)


def new_student(page):
    go(page, "register")
    code = "011231001"
    for label, value in {"Student ID": code, "Full name": "Mou <b>Ahsan</b>", "Email address": "mou@example.edu", "Password": "long enough"}.items():
        page.get_by_label(label).fill(value)
    page.get_by_label("Department").select_option("CSE")
    page.get_by_role("button", name="Register").click()
    expect(page.get_by_role("heading", level=1)).to_have_text("Mou, an officer has to check you first")
    sign_out(page)
    officer(page, "officer", "officer123")
    page.get_by_role("button", name="Mark Mou <b>Ahsan</b> as checked").click()
    expect(page.get_by_role("status")).to_have_text("Checked. This student can vote now.")
    sign_out(page)
    sign_in(page, code, "long enough")
    expect(page.get_by_role("heading", level=1)).to_have_text("Mou, stamp one box on each paper")
    sign_out(page)


def plan_an_election(page):
    officer(page)
    page.get_by_text("Plan a new election").click()
    form = page.locator("form[data-form='new-election']")
    form.get_by_label("Name").fill("Robotics club")
    form.get_by_label("Opens").fill("2040-01-01T10:00")
    form.get_by_label("Closes").fill("2040-01-01T09:00")
    form.get_by_role("button", name="Save as a draft").click()
    expect(form.get_by_role("alert")).to_have_text("The closing time has to be after the opening time")
    form.get_by_label("Closes").fill("2040-01-02T10:00")
    form.get_by_role("button", name="Save as a draft").click()
    card = page.locator(".election", has=page.get_by_role("heading", name="Robotics club"))
    card.get_by_label("New position").fill("Captain")
    card.get_by_role("button", name="Add position").click()
    expect(card.get_by_role("heading", name="Captain")).to_be_visible()
    card.get_by_role("button", name="Publish").click()
    expect(page.get_by_role("status")).to_have_text("Every position needs at least one candidate")
    card.get_by_label("Student ID").fill("011221020")
    card.get_by_label("Symbol").select_option("cup")
    card.get_by_role("button", name="Add candidate").click()
    expect(card.get_by_role("listitem").filter(has_text="Sumaiya Khan")).to_be_visible()
    card.get_by_role("button", name="Publish").click()
    expect(card).to_contain_text("Published, not open yet.")
    card.get_by_role("button", name="Withdraw it to make changes").click()
    expect(card).to_contain_text("Draft.")
    card.get_by_role("button", name="Delete this draft").click()
    expect(card).to_have_count(0)
    expect(page.locator(".good")).to_contain_text("entries are there and unchanged")
    sign_out(page)


def read_everything(page):
    go(page, "results/1")
    expect(page.get_by_role("article").first).to_contain_text("Sharmin Sultana")
    expect(page.get_by_text("A tie at the top")).to_be_visible()
    go(page, "results/2")
    expect(page.get_by_role("heading", name="The box is still shut")).to_be_visible()
    go(page, "cheat")
    attempts = page.locator(".attempts button")
    assert attempts.count() == 17
    for i in range(17):
        attempts.nth(i).click()
    expect(page.locator(".why:visible")).to_have_count(17)
    go(page, "database")
    assert page.locator(".er img").evaluate("i => i.complete || new Promise(r => i.onload = () => r(true))")


def fits_a_phone(page):
    for where in ["", "register", "results/1", "results/2", "cheat", "database", "desk"]:
        go(page, where)
        page.wait_for_timeout(300)
        too_wide = page.evaluate("document.documentElement.scrollWidth - innerWidth")
        assert too_wide <= 0, f"#/{where} is {too_wide}px too wide"
        nameless = page.evaluate("""[...document.querySelectorAll('input, select, button, a')]
            .filter(e => !(e.labels?.length || e.textContent.trim() || e.getAttribute('aria-label'))).map(e => e.outerHTML)""")
        assert nameless == [], nameless


def keyboard_only(page):
    sign_in(page, "011221010")
    page.wait_for_selector(".papers")
    page.locator(".paper input").first.focus()
    page.keyboard.press("Space")
    for _ in range(2):
        page.keyboard.press("Tab")
        page.keyboard.press("ArrowDown")
    page.keyboard.press("Tab")
    assert page.evaluate("document.activeElement.textContent") == "Fold them and drop them in"
    page.keyboard.press("Enter")
    expect(page.get_by_role("heading", level=1)).to_have_text("Your vote is in the box, Nadia")
    sign_out(page)


def count_the_demo(page):
    go(page)
    page.get_by_role("button", name="Tasnima").click()
    stamp(page, "Aisha Rahman", "Tanvir Ahmed", "Farhana Akter")
    page.get_by_role("button", name="Fold them and drop them in").click()
    page.get_by_role("button", name="Skip to closing time and count").click()
    expect(page.get_by_text("A tie at the top")).to_be_visible()  # Tasnima's vote made it 14 to 14
    page.get_by_role("button", name="Start the demo again").click()
    expect(page.get_by_role("heading", level=1)).to_contain_text("One student, one vote")


with sync_playwright() as p:
    def run(name, journey, args=GL, **options):
        start = time.time()
        browser = p.chromium.launch(executable_path=CHROME, args=args)
        page = watch(browser.new_context(**options).new_page())
        journey(page)
        browser.close()
        assert not problems, "\n".join(problems)
        print(f"ok  {name} ({time.time() - start:.1f}s)", flush=True)

    desktop = {"viewport": {"width": 1280, "height": 800}}
    phone = {"viewport": {"width": 390, "height": 844}, "is_mobile": True, "has_touch": True}
    calm = {**desktop, "reduced_motion": "reduce"}
    run("a student votes", student_votes, **desktop)
    run("a new student registers and is checked", new_student, **calm)
    run("the chief plans an election", plan_an_election, **calm)
    run("results, attempts and tables", read_everything, **calm)
    run("every page fits a phone", fits_a_phone, **phone)
    run("voting with the keyboard only", keyboard_only, **calm)
    if not MYSQL:
        run("skip to the count and start again", count_the_demo, **calm)
        run("no 3D graphics", count_the_demo, args=["--no-sandbox", "--disable-gpu", "--disable-3d-apis"], **desktop)
print("All journeys passed.")
