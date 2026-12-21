# Wa-pro ver.1 試作 第一段階: データ生成
#   font.bin   : 美咲ゴシック 8x8, JIS 1-8区(非漢字) + 16-47区(第一水準), 40区x94点x8バイト
#   data.inc   : 常駐字形(ASCII 21h-7Eh, 特製 80h-8Fh), 割り当て枠表, Shift_JIS 文字列, 見本ページ
import sys

BDF = sys.argv[1]
OUT = sys.argv[2]

# ---------------------------------------------------------------- BDF
glyphs = {}
with open(BDF, encoding='latin-1') as f:
    lines = f.read().split('\n')
ascent = 6
i = 0
while i < len(lines):
    l = lines[i]
    if l.startswith('FONT_ASCENT'):
        ascent = int(l.split()[1])
    if l.startswith('STARTCHAR'):
        enc = None; bbx = None; bm = []
        i += 1
        while not lines[i].startswith('ENDCHAR'):
            t = lines[i]
            if t.startswith('ENCODING'):
                enc = int(t.split()[1])
            elif t.startswith('BBX'):
                bbx = list(map(int, t.split()[1:]))
            elif t == 'BITMAP':
                i += 1
                while not lines[i].startswith('ENDCHAR'):
                    bm.append(int(lines[i], 16)); i += 1
                break
            i += 1
        w, h, xo, yo = bbx
        cell = [0] * 8
        top = ascent - (yo + h)
        for r, v in enumerate(bm):
            nbytes = (w + 7) // 8
            v = v << (8 * (1 - nbytes)) if nbytes == 1 else v >> 8 * (nbytes - 1)
            y = top + r
            if 0 <= y < 8:
                cell[y] = (v >> xo) & 0xFF
        glyphs[enc] = cell
    i += 1

def glyph_of_char(ch):
    return glyphs.get(ord(ch))

# ---------------------------------------------------------------- JIS -> font.bin
def kuten_to_sjis(ku, ten):
    j1, j2 = ku + 0x20, ten + 0x20
    s1 = ((j1 + 1) >> 1) + (0x70 if j1 <= 0x5E else 0xB0)
    if j1 & 1:
        s2 = j2 + (0x1F if j2 <= 0x5F else 0x20)
    else:
        s2 = j2 + 0x7E
    return bytes([s1, s2])

KUS = list(range(1, 9)) + list(range(16, 48))
font = bytearray()
have = 0
for ku in KUS:
    for ten in range(1, 95):
        g = None
        sj = kuten_to_sjis(ku, ten)
        for codec in ('shift_jis', 'cp932'):
            try:
                ch = sj.decode(codec)
            except UnicodeDecodeError:
                continue
            g = glyph_of_char(ch)
            if g: break
        if g:
            have += 1
        font += bytes(g or [0] * 8)
assert len(font) == 40 * 94 * 8
open(OUT + '/font.bin', 'wb').write(font)
print('font.bin', len(font), 'bytes,', have, 'glyphs')

# ---------------------------------------------------------------- data.inc
out = []
def db(label, bs):
    out.append(label + ':')
    bs = list(bs)
    for k in range(0, len(bs), 16):
        out.append('        db ' + ','.join('%03Xh' % b for b in bs[k:k + 16]))

# 常駐 ASCII 21h-7Eh: 全角の字形(縦2倍で見栄えをそろえる)
asc = []
for c in range(0x21, 0x7F):
    g = glyph_of_char(chr(0xFF01 + c - 0x21)) or glyph_of_char(chr(c))
    if c == 0x7E: g = glyph_of_char('\uFF5E') or glyph_of_char('~')
    asc += g
db('res_ascii', asc)

def digits3x5(d):
    return {0: [7, 5, 5, 5, 7], 1: [2, 6, 2, 2, 7], 2: [7, 1, 7, 4, 7], 3: [7, 1, 7, 1, 7]}[d]

def two(d1, d2):
    a, b = digits3x5(d1), digits3x5(d2)
    return [0, 0, 0] + [(a[r] << 5) | (b[r] << 1) for r in range(5)]

custom = {
    0x80: [0, 0, 0, 0x10, 0, 0, 0, 0],                    # 空きマスの点
    0x81: [0, 0x04, 0x04, 0x24, 0x7C, 0x20, 0, 0],        # 改行マーク ↲
    0x82: [0, 0, 0, 0, 0x10, 0x38, 0x7C, 0],              # ▲ (5字ごと)
    0x83: [0, 0, 0, 0, 0, 0x10, 0x10, 0],                 # ルーラーの目盛り
    0x84: two(1, 0), 0x85: two(2, 0), 0x86: two(3, 0),    # 10 20 30
    0x87: glyph_of_char('■'), 0x88: glyph_of_char('□'),
    0x89: [0xFF, 0, 0xFF, 0, 0xFF, 0, 0xFF, 0],       # 横じま (ウィンドウのタイトル帯)
    0x8A: [0x20, 0x30, 0x38, 0x3C, 0x38, 0x30, 0x20, 0],  # ▶
    0x8F: glyph_of_char('〓'),
}
cus = []
for c in range(0x80, 0x90):
    cus += custom.get(c, [0] * 8)
db('res_custom', cus)

# 割り当て枠: 第0組 00-1F,7F,90-FF / 第1組 00-FF
pool = [(c, 0) for c in list(range(0x00, 0x20)) + [0x7F] + list(range(0x90, 0x100))]
pool += [(c, 8) for c in range(0x100)]
out.append('POOL    equ %d' % len(pool))
db('pool_code', [c for c, b in pool])
db('pool_blk', [b for c, b in pool])

def s(label, text):
    db(label, text.replace('\n', '\r').encode('shift_jis') + b'\0')

s('s_title', 'Wa-pro ver.1')
s('s_jishu', '字種')
s('s_guide', '《漢字変換は[Shift]を押して入力》')
s('s_pg', '頁 残')
s('s_gyo', '行 残約')
s('s_ji', '字')
s('s_hira', 'ひら')
s('s_kata', 'カナ')
s('s_eisu', '英数')
s('s_full', 'このページはいっぱいです')
s('s_nomore', 'これ以上ページを作れません')
s('s_nocand', '候補がありません')
s('s_nodic', '辞書の引き出しがありません')
s('s_fkeys', 'F1保存 F2呼出 F3終了 F4カナ F5前頁 F6次頁 F7印刷')
s('t_save', ' 保存 ')
s('t_print', ' 印刷 ')
s('t_load', ' 呼出 ')
s('t_quit', ' 終了 ')
s('g_save', '◎空いている引き出しを選んでください')
s('g_print', '◎印刷する空の引き出しを選んでください')
s('g_load', '◎呼び出す文書を選んでください')
s('g_name', '◎名前を英数字で（１２字まで）')
s('s_cab', 'キャビネット')
s('s_lr', '←→で切り替え')
s('s_empty', '（空き）')
s('s_wadoc', '文書')
s('s_name', '名前')
s('s_keys', 'Ｅｎｔｅｒ決定　Ｅｓｃやめる')
s('s_cant', 'この引き出しは選べません')
s('s_wrerr', '書き込めませんでした')
s('s_rderr', '読み込めませんでした')
s('s_big', '大きすぎて印刷できません')
s('s_saved', '保存しました')
s('s_printed', '印刷しました')
s('s_loaded', '呼び出しました')
s('s_nohdd', 'ＴＫｘ８６のディスクが見つかりません')
s('m_drw', '引き出し')
s('m_over2', 'に上書きします')
s('m_over_y', '上書きする')
s('m_no', 'やめる')
s('m_chg', '保存していない変更があります')
s('m_q_over', '上書き保存して終わる')
s('m_q_save', '保存して終わる')
s('m_q_nosave', '保存せずに終わる')
s('m_l_yes', '変更を捨てて呼び出す')

# ---------------------------------------------------------------- ローマ字表
V = 'aiueo'
R = {}
def row(cons, kana):
    for v, k in zip(V, kana.split()):
        if k != '-': R[cons + v] = k
row('', 'あ い う え お')
row('k', 'か き く け こ'); row('s', 'さ し す せ そ'); row('t', 'た ち つ て と')
row('n', 'な に ぬ ね の'); row('h', 'は ひ ふ へ ほ'); row('m', 'ま み む め も')
row('y', 'や い ゆ いぇ よ'); row('r', 'ら り る れ ろ'); row('w', 'わ うぃ う うぇ を')
row('g', 'が ぎ ぐ げ ご'); row('z', 'ざ じ ず ぜ ぞ'); row('d', 'だ ぢ づ で ど')
row('b', 'ば び ぶ べ ぼ'); row('p', 'ぱ ぴ ぷ ぺ ぽ')
row('f', 'ふぁ ふぃ ふ ふぇ ふぉ'); row('v', 'う゛ぁ う゛ぃ う゛ う゛ぇ う゛ぉ')
row('j', 'じゃ じ じゅ じぇ じょ'); row('c', 'か し く せ こ'); row('q', 'くぁ くぃ く くぇ くぉ')
row('x', 'ぁ ぃ ぅ ぇ ぉ'); row('l', 'ぁ ぃ ぅ ぇ ぉ')
for c, base in [('ky', 'き'), ('sy', 'し'), ('ty', 'ち'), ('cy', 'ち'), ('ny', 'に'), ('hy', 'ひ'),
                ('my', 'み'), ('ry', 'り'), ('gy', 'ぎ'), ('zy', 'じ'), ('jy', 'じ'), ('dy', 'ぢ'),
                ('by', 'び'), ('py', 'ぴ'), ('fy', 'ふ'), ('vy', 'う゛')]:
    row(c, ' '.join(base + x for x in 'ゃ ぃ ゅ ぇ ょ'.split()))
row('sh', 'しゃ し しゅ しぇ しょ'); row('ch', 'ちゃ ち ちゅ ちぇ ちょ')
row('th', 'てゃ てぃ てゅ てぇ てょ'); row('dh', 'でゃ でぃ でゅ でぇ でょ')
row('ts', 'つぁ つぃ つ つぇ つぉ'); row('wh', 'うぁ うぃ う うぇ うぉ')
row('xy', 'ゃ - ゅ - ょ'); row('ly', 'ゃ - ゅ - ょ')
R.update({'nn': 'ん', "n'": 'ん', 'xn': 'ん', 'xtu': 'っ', 'ltu': 'っ', 'xtsu': 'っ', 'ltsu': 'っ',
          'xwa': 'ゎ', 'lwa': 'ゎ', 'xka': 'ヵ', 'xke': 'ヶ', 'twu': 'とぅ', 'dwu': 'どぅ',
          '-': 'ー', ',': '、', '.': '。', '[': '「', ']': '」', '/': '・', '~': '〜',
          '!': '！', '?': '？', '(': '（', ')': '）', ':': '：', ';': '；', '"': '”', "'": '’',
          '&': '＆', '%': '％', '#': '＃', '$': '＄', '@': '＠', '*': '＊', '+': '＋', '=': '＝',
          '<': '＜', '>': '＞', '{': '｛', '}': '｝', '_': '＿', '^': '＾', '|': '｜', '\\': '￥'})
for d in range(10): R[str(d)] = chr(0xFF10 + d)
del R["'"]                                   # n' と重なるので ' は ’ にしない
keys = sorted(R)
for a in keys:
    for b in keys:
        assert not (a != b and b.startswith(a)), (a, b)
def kata(h):
    h = h.replace('う゛', 'ヴ')
    return ''.join(chr(ord(c) + 0x60) if 'ぁ' <= c <= 'ん' else c for c in h)
rec = []
for k in keys:
    hb = R[k].encode('shift_jis'); kb = kata(R[k]).encode('shift_jis')
    assert len(k) <= 4 and len(hb) <= 6 and len(kb) <= 6, k
    rec += list(k.encode().ljust(4, b'\0')) + list(hb.ljust(6, b'\0')) + list(kb.ljust(6, b'\0'))
out.append('NROMA   equ %d' % len(keys))
db('roma', rec)
vout = []
vout.append('v_ascii:')
for k in range(0, len(asc), 16):
    vout.append('        db ' + ','.join('%03Xh' % b for b in asc[k:k + 16]))
vout.append('v_geta: db ' + ','.join('%03Xh' % b for b in custom[0x8F]))
open(OUT + '/vdata.inc', 'w').write('\n'.join(vout) + '\n')
open(OUT + '/data.inc', 'w').write('\n'.join(out) + '\n')
print('data.inc ok, pool', len(pool), 'roma', len(keys))
