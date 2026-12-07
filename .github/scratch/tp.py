"""Summarise a Time Profiler export: main-thread samples of the Tickr process in given windows."""
import sys, xml.etree.ElementTree as ET, collections, datetime
xml_path, toc_path, log_path = sys.argv[1:4]
toc = ET.parse(toc_path).getroot()
start = toc.find('.//start-date').text
t0 = datetime.datetime.fromisoformat(start.replace('Z', '+00:00')).timestamp()
marks = [l.split() for l in open(log_path) if 'SETTINGS-MARK' in l]
marks = [(m[-2], float(m[-1])) for m in marks]
windows = []
for i, (k, t) in enumerate(marks):
    if k == 'press':
        end = next((tt for kk, tt in marks[i+1:] if kk == 'shown'), t + 5)
        windows.append((t - t0, end - t0))
print('trace start', start, 'windows (s from start):', [(round(a, 2), round(b, 2)) for a, b in windows])
ids = {}
def resolve(e):
    r = e.get('ref')
    if r is not None: return ids.get(r, e)
    if e.get('id') is not None: ids[e.get('id')] = e
    for c in e: resolve(c)
    return e
root = ET.parse(xml_path).getroot()
per = [collections.Counter() for _ in windows]
tot = [collections.Counter() for _ in windows]
count = [0 for _ in windows]
for row in root.iter('row'):
    for c in row: resolve(c)
    st = row.find('sample-time'); st = ids.get(st.get('ref'), st) if st is not None else None
    if st is None: continue
    t = int(st.text) / 1e9
    w = next((i for i, (a, b) in enumerate(windows) if a <= t <= b), None)
    if w is None: continue
    th = row.find('thread'); th = ids.get(th.get('ref'), th) if th is not None else None
    fmt = th.get('fmt', '') if th is not None else ''
    if 'Main Thread' not in fmt or 'Tickr' not in fmt: continue
    bt = row.find('backtrace'); bt = ids.get(bt.get('ref'), bt) if bt is not None else None
    if bt is None: continue
    frames = []
    for f in bt.iter('frame'):
        f = ids.get(f.get('ref'), f) if f.get('ref') else f
        name = f.get('name', '?')
        b = f.find('binary'); b = ids.get(b.get('ref'), b) if b is not None and b.get('ref') else b
        frames.append(f"[{b.get('name') if b is not None else '?'}] {name}"[:160])
    if not frames: continue
    count[w] += 1
    per[w][frames[0]] += 1
    for fr in set(frames): tot[w][fr] += 1
for i, (a, b) in enumerate(windows):
    print(f'== window {i+1}: {round(b-a,3)} s, main-thread samples {count[i]} (1 ms each)')
    print('-- top self'); [print(n, k) for k, n in per[i].most_common(25)]
    print('-- top total'); [print(n, k) for k, n in tot[i].most_common(40)]
