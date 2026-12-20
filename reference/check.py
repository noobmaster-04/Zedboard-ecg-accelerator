"""Compare fresh Python event predictions and archived board and RTL evidence."""
from pathlib import Path
import numpy as np
import model

root = Path(__file__).resolve().parents[1]
model.lp = model.signed(root / 'mem/lp.mem')
model.hp = model.signed(root / 'mem/hp.mem')
for case in ('fast', 'slow', 'pvc'):
    x = np.fromfile(root / 'reference/cases' / case / 'ECG.BIN', '<i2').astype(np.int64)
    model.feature_ns = 0
    model.trace, model.requests = [], []
    _, filtered = model.module_1(x)
    _, square = model.module_2(filtered)
    events = [tuple(map(int, e[1:])) for e in model.module_4(x, model.module_3(square))]
    lines = (root / 'demo/board_events' / (case + '.log')).read_text().splitlines()
    board = [tuple(map(int, row.split(',')[1:])) for row in lines if row.startswith('B,')]
    if not events or events != board or f'PASS beats {len(events)}' not in lines:
        raise SystemExit(f'{case} failed. Python predicted {len(events)} events, capture has {len(board)}.')
    print(f'{case}: {len(events)} matching events')
for stage, count in enumerate((4096,4096,4096,26,26), 1):
    def words(name):
        return [int(s, 16) for s in (root / 'verification' / name).read_text().split()]
    expected = words(f'ecg_m{stage}_expected.mem')
    actual = words(f'm{stage}_actual.hex')
    if expected != actual or len(expected) != count:
        raise SystemExit(f'M{stage} archived output failed')
    print(f'M{stage}: {count} archived comparisons passed')
