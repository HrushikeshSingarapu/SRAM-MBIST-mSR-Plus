"""Golden reference model: March mSR+ (Table II) and March mSR (Table III) on a 256 x 32 SRAM with
fault injection (Table V). Used to cross-check the Verilog RTL.

Cell = one 32-bit word, values 0x00000000 / 0xFFFFFFFF (as in Figs 13-23).
"""
import sys

N = 256
ONES = 0xFFFFFFFF

# March mSR+ (Table II). (dir, [ops]); op = ('r'|'w', 0|1). dir 'up'/'down'
MSR_PLUS = [
    ('up',   [('w', 0)]),                      # S0
    ('up',   [('w', 1)]),                      # S1
    ('up',   [('r', 1), ('w', 0)]),            # S2
    ('up',   [('r', 0)]),                      # S3
    ('up',   [('r', 0)]),                      # S4
    ('up',   [('r', 0), ('w', 1)]),            # S5
    ('up',   [('r', 1), ('w', 1)]),            # S6
    ('up',   [('r', 1), ('w', 0), ('w', 1)]),  # S7
    ('down', [('r', 1), ('w', 0)]),            # S8
    ('down', [('r', 0), ('w', 1)]),            # S9
    ('down', [('r', 1)]),                      # S10
    ('down', [('r', 1)]),                      # S11
    ('down', [('r', 1), ('w', 0), ('r', 0)]),  # S12
]

# March mSR (Table III / Table VII), 13N
MSR = [
    ('up',   [('w', 0)]),
    ('up',   [('w', 1), ('r', 1), ('w', 0)]),
    ('up',   [('r', 0), ('r', 0)]),
    ('up',   [('w', 1)]),
    ('down', [('r', 1), ('w', 0), ('r', 0), ('w', 1)]),
    ('down', [('r', 1), ('r', 1)]),
]
ALGS = {'mSR+': MSR_PLUS, 'mSR': MSR}

CASES = ['NONE', 'SAF', 'TF', 'CFid', 'CFdrd', 'CFin', 'RDF_DRDF',
         'IRF', 'CFtr', 'CFwd', 'WDF']


def v2w(v):
    return ONES if v else 0


class FaultyMem:
    """Behavioural SRAM. Fault list = list of dicts. Mirrors fault_sram.v."""

    def __init__(self, faults):
        self.m = [0] * N           # deterministic power-up value
        self.f = faults

    # ---- helpers
    def _bit(self, a):
        return 1 if self.m[a] else 0

    def write(self, a, v):
        old = self._bit(a)
        new = v
        for f in self.f:
            t = f['t']
            if t == 'SA' and f['a'] == a:
                new = f['val']
            elif t == 'TF' and f['a'] == a:
                if f['dir'] == 'up' and old == 0 and v == 1:
                    new = 0
                if f['dir'] == 'down' and old == 1 and v == 0:
                    new = 1
            elif t == 'CFtr' and f['v'] == a:
                if self._bit(f['a']) == f['x']:
                    if f['dir'] == 'up' and old == 0 and v == 1:
                        new = 0
                    if f['dir'] == 'down' and old == 1 and v == 0:
                        new = 1
        self.m[a] = v2w(new)
        # aggressor-side effects (after the cell itself is written)
        for f in self.f:
            t = f['t']
            if t in ('CFid', 'CFin') and f['a'] == a:
                trig = (f['trig'] == 'up' and old == 0 and new == 1) or \
                       (f['trig'] == 'down' and old == 1 and new == 0)
                if trig:
                    if t == 'CFid':
                        self.m[f['v']] = v2w(f['force'])
                    else:
                        self.m[f['v']] ^= ONES
            elif t == 'CFwd' and f['a'] == a and v == f['x']:
                self.m[f['v']] = v2w(f['x'])
            elif t == 'WDF' and f['a'] == a and old != new:
                for vv in f['vs']:
                    self.m[vv] ^= ONES
        # SAF cells can never change, whatever coupling did
        for f in self.f:
            if f['t'] == 'SA':
                self.m[f['a']] = v2w(f['val'])

    def read(self, a):
        """Returns data_read; applies read side-effects."""
        cur = self._bit(a)
        out = cur
        for f in self.f:
            t = f['t']
            if t == 'RDF' and f['a'] == a:
                out = 1 - cur
                self.m[a] ^= ONES
            elif t == 'DRDF' and f['a'] == a:
                self.m[a] ^= ONES          # returns correct value, cell flips
            elif t == 'IRF' and f['a'] == a:
                out = 1 - cur              # wrong value, cell unchanged
            elif t == 'CFdrd' and f['a'] == a and cur == f['x']:
                if self._bit(f['v']) == f['y']:
                    self.m[f['v']] ^= ONES  # aggressor read flips victim
        return v2w(out)


def case_faults(name):
    """Fault sets for Table V, at the paper's addresses."""
    if name == 'NONE':
        return []
    if name == 'SAF':
        return [dict(t='SA', a=0x10, val=0), dict(t='SA', a=0x11, val=1)]
    if name == 'TF':
        return [dict(t='TF', a=0x08, dir='up'),    # can't store '1'
                dict(t='TF', a=0x07, dir='down')]  # can't store '0'
    if name == 'CFid':
        return [dict(t='CFid', a=0x06, v=0x07, trig='up', force=0),
                dict(t='CFid', a=0x09, v=0x08, trig='up', force=0),
                dict(t='CFid', a=0x10, v=0x11, trig='down', force=1),
                dict(t='CFid', a=0x13, v=0x12, trig='down', force=1)]
    if name == 'CFdrd':
        return cfdrd_prims()
    if name == 'CFin':
        return [dict(t='CFin', a=0x05, v=0x08, trig='up'),
                dict(t='CFin', a=0x12, v=0x09, trig='down')]
    if name == 'RDF_DRDF':
        return [dict(t='RDF', a=0x08), dict(t='DRDF', a=0x09)]
    if name == 'IRF':
        return [dict(t='IRF', a=0x0A), dict(t='IRF', a=0x0B)]
    if name == 'CFtr':
        return cftr_prims()
    if name == 'CFwd':
        return cfwd_prims()
    if name == 'WDF':
        return [dict(t='WDF', a=0x0B, vs=[0x0A, 0x0C])]
    raise ValueError(name)


# 8 CFtr primitives on the 8 Table V addresses: <x; up/down>, a<v and a>v
CFTR_PAIRS = [(0x05, 0x08, 0), (0x1F, 0x21, 1),   # a < v
              (0x12, 0x09, 0), (0x26, 0x23, 1)]   # a > v


def cftr_prims():
    out = []
    for a, v, x in CFTR_PAIRS:
        out += [dict(t='CFtr', a=a, v=v, x=x, dir='up'),
                dict(t='CFtr', a=a, v=v, x=x, dir='down')]
    return out


def cfwd_prims():
    return [dict(t='CFwd', a=a, v=v, x=x) for a, v, x in CFTR_PAIRS]


# 8 CFdrd primitives in 0x10..0x24: aggressor read of x flips victim holding y
CFDRD_PAIRS = [(0x10, 0x11, 0, 0), (0x14, 0x15, 0, 1),
               (0x18, 0x19, 1, 0), (0x1C, 0x1D, 1, 1),   # a < v
               (0x13, 0x12, 0, 0), (0x17, 0x16, 0, 1),
               (0x1B, 0x1A, 1, 0), (0x24, 0x23, 1, 1)]   # a > v


def cfdrd_prims():
    return [dict(t='CFdrd', a=a, v=v, x=x, y=y) for a, v, x, y in CFDRD_PAIRS]


def run(alg, faults):
    mem = FaultyMem(faults)
    ops = 0
    fails = []
    for s, (d, elem) in enumerate(alg):
        addrs = range(N) if d == 'up' else range(N - 1, -1, -1)
        for a in addrs:
            for k, (rw, val) in enumerate(elem):
                ops += 1
                if rw == 'w':
                    mem.write(a, val)
                else:
                    got = mem.read(a)
                    if got != v2w(val):
                        fails.append((s, a, v2w(val), got))
    return ops, fails


def main():
    alg_name = 'mSR' if '--msr' in sys.argv else 'mSR+'
    ALG = ALGS[alg_name]
    ops_per_cell = sum(len(e) for _, e in ALG)
    print(f"March {alg_name} ops per cell = {ops_per_cell}N")
    rows = []
    for c in CASES:
        ops, fails = run(ALG, case_faults(c))
        res = 'PASS' if not fails else 'FAIL'
        first = f"0x{fails[0][1]:02X}" if fails else '0xFF'
        addrs = sorted({f[1] for f in fails})
        rows.append((c, res, first, len(fails), ops, addrs))
        print(f"{c:9s} {res}  first_fail={first}  errors={len(fails):3d}  "
              f"ops={ops}  fail_addrs={[hex(x) for x in addrs]}")
    # primitive sweeps (each primitive alone)
    for name, prims in (('CFtr', cftr_prims()), ('CFdrd', cfdrd_prims()),
                        ('CFwd', cfwd_prims())):
        det = sum(1 for p in prims if run(ALG, [p])[1])
        print(f"sweep {name}: {det}/{len(prims)} primitives detected")
    if '--dump' in sys.argv:
        for c in CASES:
            _, fails = run(ALG, case_faults(c))
            for s, a, e, g in fails:
                print(f"{c} S{s} addr=0x{a:02X} exp={e:08x} got={g:08x}")


if __name__ == '__main__':
    main()
