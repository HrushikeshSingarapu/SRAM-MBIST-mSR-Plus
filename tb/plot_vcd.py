"""Render march_tb VCD dumps as ModelSim-style waveform PNGs.
usage: python3 plot_vcd.py <case.vcd> <out.png> "<title>" [zoom_center_cycles]
Top panel: whole March mSR+ run. Bottom panel: zoom around the first fail.
"""
import sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

SIGS = ['clk', 'start_test', 'data_read', 'fail', 'fail_addr', 'addr_test',
        'wren', 'data_write', 'finish_test', 'state']
BUS = {'data_read', 'fail_addr', 'addr_test', 'data_write', 'state'}
CLK_PS = 20000


def parse(path):
    ids, ts, cur_t, scope = {}, {s: [] for s in SIGS}, 0, []
    for line in open(path):
        line = line.strip()
        if not line:
            continue
        if line.startswith('$scope'):
            scope.append(line.split()[2])
        elif line.startswith('$upscope'):
            scope.pop()
        elif line.startswith('$var'):
            p = line.split()
            if scope == ['march_tb'] and p[4] in SIGS:
                ids.setdefault(p[3], []).append(p[4])
        elif line[0] == '#':
            cur_t = int(line[1:])
        elif line[0] in 'bB':
            v, i = line[1:].split()
            for s in ids.get(i, []):
                ts[s].append((cur_t, v))
        elif line[0] in '01xzXZ' and line[1:] in ids:
            for s in ids[line[1:]]:
                ts[s].append((cur_t, line[0]))
    return ts


def val_at(tr, t):
    v = tr[0][1]
    for tt, vv in tr:
        if tt > t:
            break
        v = vv
    return v


def fmt(sig, v):
    if 'x' in v or 'z' in v:
        return 'x'
    n = int(v, 2)
    if sig in ('data_read', 'data_write'):
        return f'{n:08x}'
    if sig == 'state':
        return f'S{n}'
    return f'{n:03x}'


def draw(ax, ts, t0, t1, labels):
    ax.set_facecolor('black')
    n = len(SIGS)
    for row, s in enumerate(SIGS):
        y = n - 1 - row
        tr = [(t, v) for t, v in ts[s]]
        if not tr:
            continue
        pts = [(t0, val_at(tr, t0))] + [(t, v) for t, v in tr if t0 < t < t1]
        pts.append((t1, pts[-1][1]))
        col = '#ff4040' if s == 'fail' else '#3ddc5a'
        if s not in BUS:
            if s == 'clk' and (t1 - t0) > 200 * CLK_PS:
                ax.fill_between([t0, t1], y + 0.1, y + 0.7, color='#3ddc5a',
                                lw=0)
                continue
            xs, ys = [], []
            for (ta, va), (tb, _) in zip(pts, pts[1:]):
                yv = y + (0.7 if va == '1' else 0.1)
                xs += [ta, tb]
                ys += [yv, yv]
            ax.plot(xs, ys, color=col, lw=0.9, drawstyle='default')
        else:
            for (ta, va), (tb, _) in zip(pts, pts[1:]):
                ax.plot([ta, tb], [y + 0.7, y + 0.7], color='#9fe0a0', lw=0.8)
                ax.plot([ta, tb], [y + 0.1, y + 0.1], color='#9fe0a0', lw=0.8)
                ax.plot([ta, ta], [y + 0.1, y + 0.7], color='#9fe0a0', lw=0.6)
                if labels and (tb - ta) > (t1 - t0) / 60:
                    ax.text((ta + tb) / 2, y + 0.4, fmt(s, va), color='white',
                            fontsize=6.5, ha='center', va='center',
                            family='monospace')
    ax.set_yticks([len(SIGS) - 1 - i + 0.4 for i in range(len(SIGS))])
    ax.set_yticklabels(['/march_tb/' + s for s in SIGS], family='monospace',
                       fontsize=8)
    ax.set_ylim(-0.2, len(SIGS))
    ax.set_xlim(t0, t1)
    xt = [x for x in ax.get_xticks() if t0 <= x <= t1]
    ax.set_xticks(xt)
    ax.set_xticklabels([f'{x / 1000:.0f}' for x in xt], fontsize=7)
    ax.set_xlim(t0, t1)
    ax.set_xlabel('time (ns)', fontsize=8)
    ax.grid(axis='x', color='#444444', lw=0.5)


def main():
    vcd, out, title = sys.argv[1], sys.argv[2], sys.argv[3]
    ts = parse(vcd)
    tmax = max(t for tr in ts.values() for t, _ in tr) + 4 * CLK_PS
    fails = [t for t, v in ts['fail'] if v == '1']
    fig, axes = plt.subplots(2, 1, figsize=(15, 7.2),
                             gridspec_kw={'height_ratios': [1, 1]})
    fig.patch.set_facecolor('white')
    draw(axes[0], ts, 0, tmax, labels=False)
    for t in fails:
        axes[0].axvline(t, color='#ff4040', lw=0.6, alpha=0.6)
    axes[0].set_title(title + '  (full March mSR+ run)', fontsize=10,
                      loc='left')
    if fails:
        c = fails[0]
    else:
        c = next(t for t, v in ts['finish_test'] if v == '1')
    z0, z1 = max(0, c - 12 * CLK_PS), c + 12 * CLK_PS
    draw(axes[1], ts, z0, z1, labels=True)
    axes[1].axvline(c + CLK_PS // 2, color='yellow', lw=0.8)
    axes[1].set_title('zoom: ' + ('first detected fault' if fails else
                                  'end of test (finish_test)'),
                      fontsize=10, loc='left')
    fig.tight_layout()
    fig.savefig(out, dpi=130)


if __name__ == '__main__':
    main()
