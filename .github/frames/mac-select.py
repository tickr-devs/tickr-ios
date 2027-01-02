"""Write the tests of mac-tests.txt into the scheme, so that only they run."""
import pathlib
import re

here = pathlib.Path(__file__).resolve().parent
lines = (here / "mac-tests.txt").read_text().splitlines()
tests = [line.strip() for line in lines if line.strip() and not line.startswith("#")]
if tests:
    path = here.parents[1] / "apps/macos/TickrMac.xcodeproj/xcshareddata/xcschemes/Tickr macOS.xcscheme"
    chosen = "".join(f'<Test Identifier = "{test}"></Test>' for test in tests)
    text, count = re.subn(
        r"(<TestableReference)(.*?)(</TestableReference>)",
        lambda m: f'{m[1]} useTestSelectionWhitelist = "YES"{m[2]}<SelectedTests>{chosen}</SelectedTests>{m[3]}',
        path.read_text(), flags=re.S)
    if count != 1:
        raise SystemExit("the scheme does not have one test target")
    path.write_text(text)
