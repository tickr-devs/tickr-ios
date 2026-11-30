"""Summarizes a Time Profiler export (xctrace export of the time-profile table) for one process's
main thread: busy bursts (samples closer than GAP_NS) and, for each long burst, the frames that
take most of it. Only symbol names and times are printed."""
import collections
import sys
import xml.etree.ElementTree as ET

GAP_NS = 30_000_000  # samples further apart than 30 ms start a new burst
LONG_NS = 100_000_000  # bursts of at least 100 ms are broken down
TOP = 25  # frames listed per long burst


def main(path, process):
    ids = {}
    rows = []
    for _, el in ET.iterparse(path, events=("end",)):
        if "id" in el.attrib:
            ids[el.attrib["id"]] = el
        if el.tag == "row":
            rows.append(el)

    def res(el):
        return ids.get(el.attrib["ref"], el) if el is not None and "ref" in el.attrib else el

    samples = []
    for row in rows:
        thread = res(row.find("thread"))
        if thread is None:
            continue
        fmt = thread.attrib.get("fmt", "")
        proc = res(thread.find("process"))
        pfmt = proc.attrib.get("fmt", "") if proc is not None else ""
        if process not in pfmt or "Main Thread" not in fmt:
            continue
        t = int(res(row.find("sample-time")).text)
        weight = res(row.find("weight"))
        w = int(weight.text) if weight is not None and weight.text else 1_000_000
        col = next((c for c in row if "backtrace" in c.tag), None)
        col = res(col)
        if col is not None and col.tag != "backtrace":
            col = res(col.find("backtrace"))
        frames = []
        if col is not None:
            for f in col.findall("frame"):
                f = res(f)
                frames.append(f.attrib.get("name", "?"))
        if not samples and not frames:
            print("first row:", [(c.tag, c.attrib) for c in row])
        samples.append((t, w, frames))
    samples.sort()
    print(f"main-thread samples: {len(samples)}")
    bursts, cur = [], []
    for s in samples:
        if cur and s[0] - cur[-1][0] > GAP_NS:
            bursts.append(cur)
            cur = []
        cur.append(s)
    if cur:
        bursts.append(cur)
    for b in bursts:
        span = b[-1][0] - b[0][0]
        busy = sum(s[1] for s in b)
        if busy < LONG_NS:
            continue
        print(f"\n== burst at {b[0][0] / 1e9:.3f} s, {span / 1e6:.0f} ms long, {busy / 1e6:.0f} ms busy")
        incl = collections.Counter()
        leaf = collections.Counter()
        for _, w, frames in b:
            for name in set(frames):
                incl[name] += w
            if frames:
                leaf[frames[0]] += w
        print(" inclusive:")
        for name, w in incl.most_common(TOP):
            print(f"  {w / 1e6:7.0f} ms  {name[:160]}")
        print(" self:")
        for name, w in leaf.most_common(10):
            print(f"  {w / 1e6:7.0f} ms  {name[:160]}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
