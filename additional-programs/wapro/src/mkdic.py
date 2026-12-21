# SKK-JISYO.S (EUC-JP) → WAPRO.DIC (Shift_JIS)
#   先頭に目印 "WAPRO-DIC"、続いて元の辞書の著作権・GPL の説明 (; で始まる行)、
#   そのあとに「読み /候補1/候補2/」の行。
#   美咲フォントに入っていない字 (第二水準など) を含む候補と、注釈 (;...) は除く。
import sys

src, dst = sys.argv[1], sys.argv[2]
lines = open(src, 'rb').read().decode('euc_jp').split('\n')

def kuten_ok(ch):
    try:
        b = ch.encode('shift_jis')
    except UnicodeEncodeError:
        return False
    if len(b) == 1:
        return 0x20 <= b[0] < 0x7F
    s1, s2 = b
    if s1 >= 0xE0: s1 -= 0x40
    ku = (s1 - 0x81) * 2 + (2 if s2 >= 0x9F else 1)
    return 1 <= ku <= 8 or 16 <= ku <= 47

head, body = [], []
dropped_c = dropped_e = 0
for l in lines:
    if l.startswith(';'):
        if not body: head.append(l)
        continue
    if not l.strip(): continue
    key, rest = l.split(' ', 1)
    if not all(kuten_ok(c) for c in key):
        dropped_e += 1; continue
    cands = []
    for c in rest.strip().strip('/').split('/'):
        c = c.split(';')[0]
        if not c or c.startswith('(') or not all(kuten_ok(x) for x in c):
            dropped_c += 1; continue
        if c not in cands: cands.append(c)
    if not cands:
        dropped_e += 1; continue
    body.append(key + ' /' + '/'.join(cands) + '/')

head = [h for h in head if 'okuri-ari' not in h]
head.insert(0, ';; Wa-pro dictionary: converted from SKK-JISYO.S (GPL-2+) to Shift_JIS.')
out = b'WAPRO-DIC\n' + '\n'.join(head + body).encode('shift_jis') + b'\n'
open(dst, 'wb').write(out)
print('entries', len(body), 'dropped entries', dropped_e, 'dropped cands', dropped_c, 'bytes', len(out))
assert len(out) <= 63 * 1024 + 512
