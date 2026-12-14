import sys, wave, glob, os, array, math
src, out = sys.argv[1], sys.argv[2]
SR = 44100
SKIP = {"parry_a", "block_a", "heavy_a", "toll_slash", "swing"}   # several hits in one clip, or a flutter
rows = []
for path in sorted(glob.glob(os.path.join(src, "sfxtmp_*.wav"))):
    name = os.path.basename(path)[7:-4]
    if name in SKIP: continue
    w = wave.open(path, "rb")
    a = array.array("h"); a.frombytes(w.readframes(w.getnframes())); w.close()
    n = len(a)
    hop = SR // 200
    env = []
    for i in range(0, n - hop, hop):
        s = 0
        for x in a[i:i + hop]: s += x * x
        env.append(math.sqrt(s / hop))
    emax = max(env)
    attacks, armed, last = [], True, -999
    for i, e in enumerate(env):
        if armed and e >= 0.45 * emax and i - last >= 12:
            attacks.append(i); last = i; armed = False
        elif e < 0.20 * emax:
            armed = True
    def rise(i):
        j = i
        while j > 0 and i - j < 6 and env[j - 1] >= 0.08 * emax: j -= 1
        return j
    if name == "swing_heavy":
        st = next(i for i, e in enumerate(env) if e >= 0.10 * emax); nxt = None
    else:
        st = rise(attacks[0])
        nxt = rise(attacks[1]) - 1 if len(attacks) > 1 and (attacks[1] - attacks[0]) >= 24 else None
        if len(attacks) > 1 and nxt is None:
            # a second attack inside 120 ms belongs to the same blow; cut before the first one beyond that
            later = [x for x in attacks[1:] if x - attacks[0] >= 24]
            nxt = rise(later[0]) - 1 if later else None
    end = max(i for i, e in enumerate(env) if e >= 0.015 * emax) + 6
    if nxt is not None: end = min(end, nxt)
    s0, s1 = max(0, st * hop - 66), min(n, end * hop)
    cut = a[s0:s1]
    peak = max(1, max(abs(x) for x in cut))
    g = (32767 * 0.89) / peak
    L = len(cut)
    fade = min(int(0.06 * SR), L // 4)
    ob = array.array("h")
    for i, x in enumerate(cut):
        v = x * g
        if i < 22: v *= i / 22
        if i > L - fade: v *= max(0.0, (L - i) / fade)
        ob.append(int(max(-32767, min(32767, v))))
    # where the loudest 5 ms sits in the cut clip: the blow itself
    pk = max(range(0, L - hop, hop), key=lambda i: sum(abs(x) for x in ob[i:i + hop]))
    ww = wave.open(os.path.join(out, name + ".wav"), "wb")
    ww.setnchannels(1); ww.setsampwidth(2); ww.setframerate(SR); ww.writeframes(ob.tobytes()); ww.close()
    rows.append("%-14s len=%.2fs loudest at %.3fs  (from %.2fs of the take, %d hits in the take)" % (name, L / SR, pk / SR, s0 / SR, len(attacks)))
print("\n".join(rows))
