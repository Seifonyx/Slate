"""Makes Engine/Resources/words.bin, everything the autocorrect knows before it has met its owner.

  python -X utf8 tools/count_pairs.py      once: counts the sentences in downloads/
  python -X utf8 tools/build_lexicon.py

The layout is read by Engine/Sources/WordFile.swift: a table of sections, little endian, each on 8 bytes, so that the
keyboard can map the file and never has to load it. SECTIONS below has to match the reader's list.
"""
import collections, glob, math, os, pickle, re, struct, unicodedata
from array import array

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = lambda *p: os.path.join(HERE, *p)
NONE = 0xFFFFFFFF
TARGET, PROPER, RUDE = 1, 2, 4   # flags of a word
# the subtitles' list splits "don't" into "don" and "'t": these counts can't be trusted
SPLIT = "don t s ll re ve m d won can ain shan didn doesn isn wasn wouldn couldn aren shouldn weren hasn hadn mustn needn haven mon clock".split()
RUDE_WORDS = set("""fuck fucks fucked fucking fucker fuckers motherfucker shit shits shitty shitting bullshit bitch bitches cunt cunts
dick dicks cock cocks pussy pussies asshole assholes whore whores slut sluts nigger niggers nigga niggas faggot faggots fag fags
retard retards rape raped rapes rapist porn penis vagina tits titties boobs horny anal cum jizz dildo wank wanker twat""".split())
LETTERS = "abcdefghijklmnopqrstuvwxyz"
CHARS = "^" + LETTERS + "0123456789'"
IDX = {c: i for i, c in enumerate(CHARS)}
K = len(CHARS)


def words_of(path):
    for l in open(path, encoding="utf8"):
        if not l.startswith("#"):
            yield from l.split()


def scowl():
    """word -> (smallest size it is in, how it is written)"""
    out = {}
    for p in glob.glob(D("downloads/scowl/scowl-2020.12.07/final/*")):
        name, size = os.path.basename(p).rsplit(".", 1)
        region, _, kind = name.partition("-")
        size = int(size)
        if size > 70 or region not in ("english", "american", "british", "british_z") or kind == "abbreviations":
            continue
        for w in open(p, encoding="latin1"):
            w = w.strip()
            w = "".join(c for c in unicodedata.normalize("NFD", w) if not unicodedata.combining(c))  # café, fiancé
            low = w.lower()
            if not re.fullmatch(r"[a-z]+(?:'[a-z]+)*", low) or (low.endswith("'s") and low not in KEEP_S):
                continue
            old = out.get(low)
            lower = w == low
            if old is None:
                out[low] = (size, w)
            else:
                # written small anywhere: small
                out[low] = (min(size, old[0]), low if lower or old[1] == low else old[1])
    return out


KEEP_S = {"it's", "that's", "what's", "he's", "she's", "let's", "there's", "here's", "who's", "where's", "how's", "when's", "everyone's",
          "one's", "everything's", "nobody's", "someone's", "today's"}


def skeleton(w):
    """How a Franko word sounds: the same for keda, kda-like doublings and ked2a, 7aga and haga. Franko.swift has the same."""
    for a, b in (("3'", "8"), ("sh", "$"), ("ch", "$"), ("kh", "5"), ("gh", "8"), ("4", "$"), ("7", "h"), ("6", "t"), ("9", "s"), ("2", ""),
                 ("'", ""), ("e", "i"), ("y", "i"), ("u", "o")):
        w = w.replace(a, b)
    w = re.sub(r"(.)\1+", r"\1", w)
    if len(w) > 2 and w[-1] == "h" and w[-2] in "aio":
        w = w[:-1]
    return w


def fnv(s):
    h = 0xCBF29CE484222325
    for b in s.encode():
        h = ((h ^ b) * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    return h


def franko():
    """Every form and its tier: 1 to 3 as written in franko.txt, 4 for the forms made here."""
    tier, made = {}, set()
    rows = [l.split() for l in open(D("data/franko.txt"), encoding="utf8") if l.strip() and l[0] != "#"]
    for r in rows:
        if r[0] in "123":
            for w in r[1:]:
                tier.setdefault(w, int(r[0]))
    not_forms = lambda f: ["ma" + f + "sh", "m" + f + "sh"]
    for r in rows:
        for w in r[1:]:
            if r[0] == "verb":
                for p in ("ye", "yi", "y", "te", "t", "a", "ne", "n", "be", "bye", "by", "bte", "bet", "bt", "ba", "b", "bne", "bn", "ha",
                          "h", "hat", "hate", "ht", "hay", "haye", "hy", "han", "hane", "hn"):
                    f = p + w
                    made.add(f)
                    if p in ("ye", "te", "a", "ba", "ha", "hat", "bte", "ne"):
                        made.update(f + s for s in ("o", "y", "ha", "ak", "ek", "hom", "lak", "lo"))
                        made.update(not_forms(f))
            elif r[0] == "past":
                for s in ("", "t", "ty", "ti", "na", "to", "et", "o", "ha", "ak", "ek", "ny", "hom", "tha", "to", "tak", "lak", "ly", "lo"):
                    made.add(w + s)
                    if s in ("", "t", "na", "et", "o"):
                        made.update(not_forms(w + s))
            elif r[0] == "noun":
                for s in ("", "y", "i", "ak", "ek", "o", "ha", "na", "hom", "ko", "k", "ty", "tak", "tek", "to", "etha", "at"):
                    made.add(w + s)
                for p in ("el", "bel", "lel", "fel", "wel", "3al", "wl", "bl"):
                    made.add(p + w)
    for w in made:
        tier.setdefault(w, 4)
    return tier


def char_table(weights):
    """Three letters at a time: -ln p(c | a b) * 1000, mixed with two and one so that nothing is impossible."""
    c1, c2, c3 = collections.Counter(), collections.Counter(), collections.Counter()
    for w, n in weights.items():
        s = [0, 0] + [IDX[c] for c in w if c in IDX] + [0]
        for a, b, c in zip(s, s[1:], s[2:]):
            c1[c] += n; c2[b, c] += n; c3[a, b, c] += n
    t1 = sum(c1.values())
    s2, s3, k2, k3 = collections.Counter(), collections.Counter(), collections.Counter(), collections.Counter()
    for (b, c), n in c2.items():
        s2[b] += n; k2[b] += 1
    for (a, b, c), n in c3.items():
        s3[a, b] += n; k3[a, b] += 1
    unit = t1 / 40000  # how much a count of one weighs in the smoothing
    out = array("H")
    for a in range(K):
        for b in range(K):
            for c in range(K):
                p1 = 0.98 * c1[c] / t1 + 0.02 / K
                l2 = k2[b] * unit
                p2 = (c2[b, c] + l2 * p1) / (s2[b] + l2) if s2[b] else p1
                l3 = k3[a, b] * unit
                p3 = (c3[a, b, c] + l3 * p2) / (s3[a, b] + l3) if s3[a, b] else p2
                out.append(min(65535, round(-math.log(p3) * 1000)))
    return out


def main():
    counts = pickle.load(open(D("downloads/counts.pickle"), "rb"))
    uni, bi, tri = counts["uni"], counts["bi"], counts["tri"]
    freq = {}
    for l in open(D("downloads/frequency/en_50k.txt"), encoding="utf8"):
        w, n = l.split()
        freq[w] = int(n)
    book = scowl()
    total_f, total_t = sum(freq.values()), sum(uni.values())
    for w in SPLIT:
        freq[w] = min(freq.get(w, 0), int(uni.get(w, 0) / total_t * total_f))
    chat = {}
    for l in open(D("data/chat.txt"), encoding="utf8"):
        if l[0] != "#":
            w, n = l.split(); chat[w] = 1 / int(n)
    capitals = {w.lower(): w for w in words_of(D("data/capitals.txt"))}

    p, flags, shown = {}, {}, {}
    for w, (size, written) in book.items():
        if len(w) == 1 and w not in "ai":
            continue
        f, t = freq.get(w, 0), uni.get(w, 0)
        if size > 50 and not f and not t:
            continue
        q = t / total_t if "'" in w else 0.6 * f / total_f + 0.4 * t / total_t
        # an odd short word ("ot", "fo") is nearly always a slip
        if len(w) <= 3 and size > 40 and q < 3e-6:
            continue
        p[w] = max(q, 2e-9 if size <= 50 else 5e-10)
        proper = written != w
        # what a typo may turn into: words people really use, and names only when everybody knows them
        good = size <= 60 and (f + t >= (400 if proper else 25 if size <= 35 else 120))
        flags[w] = (TARGET if good and w not in RUDE_WORDS else 0) | (PROPER if proper else 0) | (RUDE if w in RUDE_WORDS else 0)
        shown[w] = w
    for w, q in chat.items():
        p[w] = max(q, p.get(w, 0)); flags[w] = flags.get(w, 0) & ~PROPER | (TARGET if len(w) > 3 else flags.get(w, 0) & TARGET); shown[w] = w
    for w, c in capitals.items():
        if w not in p:
            p[w] = max(1e-6, 0.6 * freq.get(w, 0) / total_f)
        shown[w] = c; flags[w] = flags.get(w, 0) | TARGET | PROPER
    for w in p:
        if w == "i" or w.startswith("i'"):
            shown[w] = "I" + w[1:]; flags[w] |= TARGET
    s = sum(p.values())
    order = sorted(p, key=lambda w: (-p[w], w))
    ids = {w: i for i, w in enumerate(order)}
    n = len(order)
    START = n  # the start of a sentence, as a word before

    # the tree of letters, level by level, the children of a node side by side and in order
    kids = [{}]; word_at = [NONE]
    for w in order:
        at = 0
        for c in w:
            nxt = kids[at].get(c)
            if nxt is None:
                nxt = len(kids); kids.append({}); word_at.append(NONE); kids[at][c] = nxt
            at = nxt
        word_at[at] = ids[w]
    best = [99.0] * len(kids)
    for i in range(len(kids) - 1, -1, -1):  # children come after their parent
        b = -math.log(p[order[word_at[i]]] / s) if word_at[i] != NONE else 99.0
        for k in kids[i].values():
            b = min(b, best[k])
        best[i] = b
    lab, first, cnt, wid, bst = bytearray([0]), array("I", [0]), bytearray([0]), array("I", [word_at[0]]), bytearray([0])
    level = collections.deque([(0, 0)])
    while level:
        old, new = level.popleft()
        first[new] = len(lab); cnt[new] = len(kids[old])
        for c in sorted(kids[old]):
            k = kids[old][c]
            level.append((k, len(lab)))
            lab.append(ord(c)); first.append(0); cnt.append(0); wid.append(word_at[k]); bst.append(min(255, int(best[k] * 8)))

    q16 = lambda x: min(65535, round(-math.log(x) * 1000))
    logp = array("H", (q16(p[w] / s) for w in order))
    blob, off = bytearray(), array("I", [0])
    for w in order:
        blob += shown[w].encode(); off.append(len(blob))

    # pairs: for each word before, the words after it in order of their number
    rows = [[] for _ in range(n + 1)]
    before = collections.Counter()
    for (a, b), c in bi.items():
        before[a] += c
    seen = collections.Counter()
    for (a, b), c in bi.items():
        i = START if a == "<s>" else ids.get(a); j = ids.get(b)
        if i is None or j is None or flags[b] & RUDE:
            continue
        rows[i].append((j, (c - 0.75) / before[a]))
    index, bw, bp = array("I", [0]), array("I"), array("H")
    for r in rows:
        for j, q in sorted(r):
            bw.append(j); bp.append(q16(q))
        index.append(len(bw))
    pair_total = collections.Counter()
    for (a, b, c), k in tri.items():
        pair_total[a, b] += k
    t3 = []
    for (a, b, c), k in tri.items():
        i, j, l = ids.get(a), ids.get(b), ids.get(c)
        if None in (i, j, l) or flags[c] & RUDE:
            continue
        t3.append(((i << 40) | (j << 20) | l, q16((k - 0.75) / max(pair_total[a, b], bi.get((a, b), 0)))))
    t3.sort()

    fr = franko()
    exact = sorted({fnv(w): t for w, t in fr.items()}.items())
    sounds = {}
    for w, t in fr.items():
        k = skeleton(w)
        if len(k) >= 3:
            h = fnv(k); sounds[h] = min(t, sounds.get(h, 9))
    sounds = sorted(sounds.items())
    weight = {1: 100, 2: 20, 3: 6, 4: 1}
    cf = char_table({w: weight[t] for w, t in fr.items()})
    ce = char_table({w: max(1, (p[w] / s) ** 0.5 * 3000) for w in order[:30000]})
    text = "\n".join(f"{t}{w}" for w, t in fr.items() if t <= 3).encode()

    sections = [bytes(lab), first.tobytes(), bytes(cnt), wid.tobytes(), bytes(bst), logp.tobytes(), bytes(flags[w] for w in order),
                off.tobytes(), bytes(blob), index.tobytes(), bw.tobytes(), bp.tobytes(),
                array("Q", (k for k, _ in t3)).tobytes(), array("H", (v for _, v in t3)).tobytes(),
                array("Q", (k for k, _ in exact)).tobytes(), bytes(t for _, t in exact),
                array("Q", (k for k, _ in sounds)).tobytes(), bytes(t for _, t in sounds), cf.tobytes(), ce.tobytes(), text]
    head = 8 + 8 * len(sections)
    body, table, at = bytearray(), bytearray(), (head + 7) // 8 * 8
    start = at
    for x in sections:
        table += struct.pack("<II", at, len(x))
        body += x + b"\0" * (-len(x) % 8)
        at = start + len(body)
    out = b"KBD1" + struct.pack("<I", len(sections)) + table
    out += b"\0" * (start - len(out)) + body
    os.makedirs(D("Engine/Resources"), exist_ok=True)
    open(D("Engine/Resources/words.bin"), "wb").write(out)
    with open(D("downloads/held.txt"), "w", encoding="utf8", newline="\n") as f:
        f.write("\n".join(counts["held"]))
    print(n, "words,", len(lab), "nodes,", len(bw), "pairs,", len(t3), "triples,", len(fr), "Franko forms,", len(sounds), "sounds,",
          round(len(out) / 1e6, 1), "MB")
    fmt = lambda ws: " ".join(f"{w}:{-logp[ids[w]] / 1000:.1f}{'*' if flags[w] & TARGET else ''}" if w in ids else f"{w}:-" for w in ws.split())
    print(fmt("the i don don't teh fo adn hte ot ana mesh el da bas wont ill were we're its it's cant well thru iphone cafe msh leh alot definately"))


if __name__ == "__main__":
    main()
